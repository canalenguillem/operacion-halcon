extends SceneTree
## Conduce el coche de verdad (con su física) por todas las calles, una a una, de un cruce al
## siguiente y unos metros más allá, por el carril derecho. Anota dónde choca contra algo,
## se atasca, salta o se sale de la calzada.
## Uso (rápido, sin esperar al reloj): godot --headless --fixed-fps 60 --path . -s res://tools/drive_tour.gd
## Opciones tras `--`: --from=N --to=N (rango de calles), --roads=3,7,9 (solo esas),
## --reverse (cada calle al revés), --out=ruta.json (guarda los fallos).

## Velocidad de crucero (m/s).
const CRUISE: float = 16.0
## Metros que mira por delante el piloto.
const LOOKAHEAD: float = 9.0
## Metros que sigue tras el cruce final como mucho (solo si la calle sigue recta al otro lado).
const OVERRUN: float = 10.0

var main: Main
var map: CityMap
var terrain: Terrain
var car: Car
var issues: Array[Dictionary] = []
## Conduce cada calle al revés (del cruce b al a).
var reverse: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate() as Main
	main.show_menu = false
	root.add_child(main)
	for i: int in 4:
		await physics_frame
	map = main.world.map
	terrain = main.world.terrain
	car = main.cars[0]
	for c: Car in main.cars:
		if c != car:
			c.global_position = Vector3(c.global_position.x, -500, c.global_position.z)
			c.process_mode = Node.PROCESS_MODE_DISABLED
	main.driving.enter(car)
	var from: int = 0
	var to: int = map.road_count()
	var out_path: String = ""
	var only: PackedInt32Array = PackedInt32Array()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--from="):
			from = int(a.trim_prefix("--from="))
		elif a.begins_with("--to="):
			to = mini(int(a.trim_prefix("--to=")), to)
		elif a == "--reverse":
			reverse = true
		elif a.begins_with("--roads="):
			for v: String in a.trim_prefix("--roads=").split(","):
				only.append(int(v))
		elif a.begins_with("--out="):
			out_path = a.trim_prefix("--out=")
	var todo: PackedInt32Array = only
	if todo.is_empty():
		for i: int in range(from, to):
			todo.append(i)
	for i: int in todo:
		await _drive(i)
		if i % 100 == 99:
			print("… calle %d, %d fallos" % [i, issues.size()])
	var seen: Dictionary = {}
	var kept: Array[Dictionary] = []
	for it: Dictionary in issues:
		var p: Vector2 = it["at"]
		var key: String = "%s|%d|%d" % [it["kind"], floori(p.x / 15.0), floori(p.y / 15.0)]
		if not seen.has(key):
			seen[key] = true
			kept.append(it)
			print("%-10s (%d, %d) calle %d %s «%s» %s" % [it["kind"], p.x, p.y, it["road"], it["type"], it["district"], it["what"]])
	print("drive_tour: %d calles, %d fallos" % [todo.size(), kept.size()])
	if out_path != "":
		var rows: Array = []
		for it: Dictionary in kept:
			var p: Vector2 = it["at"]
			rows.append({"kind": it["kind"], "x": p.x, "z": p.y, "road": it["road"], "type": it["type"], "district": it["district"], "what": it["what"]})
		var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(rows, "  "))
	quit()


func _note(kind: String, i: int, at: Vector2, what: String) -> void:
	issues.append({"kind": kind, "road": i, "type": map.road_type[i], "district": map.district_at(at), "at": at, "what": what})


func _drive(i: int) -> void:
	var a: Vector2 = map.road_start(i)
	var b: Vector2 = map.road_end(i)
	var end_node: int = map.road_b[i]
	if reverse:
		a = map.road_end(i)
		b = map.road_start(i)
		end_node = map.road_a[i]
	var length: float = a.distance_to(b)
	if length < 4.0:
		return
	var d: Vector2 = (b - a) / length
	var right: Vector2 = -d.orthogonal()
	var lane: float = 0.0 if map.width(i) < 9.0 else map.width(i) / 4.0
	var start: Vector2 = a + right * lane
	car.hp = car.data.max_hp
	car.dead = false
	main.game_over = false
	car.speed = 4.0
	car.velocity = Vector3.ZERO
	car.global_position = Vector3(start.x, terrain.surface(start) + 0.6, start.y)
	if map.road_bridge[i] and not map.on_land(start):
		car.global_position.y = 0.6
	car.rotation = Vector3(0, atan2(-d.x, -d.y), 0)
	var overrun: float = _overrun(i, end_node, d)
	var limit: float = (length + overrun) / 6.0 + 4.0
	var t: float = 0.0
	var best: float = 0.0
	var best_t: float = 0.0
	var air: float = 0.0
	while t < limit:
		await physics_frame
		t += 1.0 / 60.0
		var p3: Vector3 = car.global_position
		var p := Vector2(p3.x, p3.z)
		var along: float = (p - a).dot(d)
		if along > length + overrun:
			break
		# piloto: apunta a un punto del carril unos metros por delante
		var goal: Vector2 = a + d * (along + LOOKAHEAD) + right * lane
		var fwd: Vector3 = -car.global_transform.basis.z
		var want := Vector3(goal.x - p.x, 0, goal.y - p.y)
		var ang: float = Vector3(fwd.x, 0, fwd.z).signed_angle_to(want, Vector3.UP)
		_axis("left", "right", clampf(ang * 2.5, -1.0, 1.0))
		_axis("forward", "back", 1.0 if car.speed < CRUISE else 0.0)
		# detectores
		for k: int in car.get_slide_collision_count():
			var c: KinematicCollision3D = car.get_slide_collision(k)
			if absf(c.get_normal().y) < 0.5:
				var col: Object = c.get_collider()
				var what: String = str(col)
				if col is Node:
					var n: Node = col as Node
					what = "%s/%s" % [n.get_parent().name if n.get_parent() != null else "", n.name]
				_note("choque", i, Vector2(c.get_position().x, c.get_position().z), "%s n=%s v=%.1f" % [what, c.get_normal().snapped(Vector3.ONE * 0.01), car.speed])
		if along > best + 0.5:
			best = along
			best_t = t
		elif t - best_t > 1.2 and t > 1.5:
			_note("atasco", i, p, "speed=%.1f" % car.speed)
			break
		if not car.is_on_floor():
			air += 1.0 / 60.0
			if air > 0.35:
				_note("salto", i, p, "y=%.1f suelo=%.1f" % [p3.y, terrain.surface(p)])
				air = -10.0
		else:
			air = maxf(air, 0.0) if air >= 0.0 else air
		var off: float = absf((p - a).dot(right) - lane)
		if off > 3.5 and along < length:
			_note("se sale", i, p, "%.1f m del carril" % off)
			break
		if p3.y < terrain.surface(p) - 2.5 and map.on_land(p):
			_note("se hunde", i, p, "y=%.1f suelo=%.1f" % [p3.y, terrain.surface(p)])
			break
	_axis("left", "right", 0.0)
	_axis("forward", "back", 0.0)


## Cuánto seguir recto tras el cruce `n`: lo que mida el cruce, o más si otra calle sigue recta.
func _overrun(i: int, n: int, d: Vector2) -> float:
	var out: float = 0.0
	for j: int in map.edges_at(n):
		if j != i:
			out = maxf(out, map.width(j) / 2.0 - 2.5)
			if map.dir_from(n, j).dot(d) > 0.97:
				out = OVERRUN
	return out


## Pulsa una de las dos acciones con la fuerza de `v` (positivo: `pos`; negativo: `neg`).
func _axis(pos: String, neg: String, v: float) -> void:
	Input.action_release(pos)
	Input.action_release(neg)
	if v > 0.01:
		Input.action_press(pos, v)
	elif v < -0.01:
		Input.action_press(neg, -v)
