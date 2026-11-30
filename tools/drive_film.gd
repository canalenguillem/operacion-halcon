extends SceneTree
## Paseo en coche grabado: el coche (con su física y la cámara del juego) recorre una ruta por las
## calles pasando por varios puntos del mapa. Para enseñar el mapa en vídeo sin jugar.
## Uso: godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie /ruta/paseo.avi -s res://tools/drive_film.gd
## Opciones tras `--`: --via=plaza_mayor,museo,bocana (ids de puntos de interés) --hour=12 --max=240 (segundos)

## Velocidad máxima en recta y mínima en curva cerrada (m/s).
const FAST: float = 24.0
const SLOW: float = 8.0
## Metros que mira por delante para girar y para frenar antes de las curvas.
const LOOKAHEAD: float = 10.0
const BRAKE_AHEAD: float = 45.0
## Desplazamiento al carril derecho (m).
const LANE: float = 2.2

var main: Main
var map: CityMap
var car: Car
var path: PackedVector2Array
## Desplazamiento al carril derecho en cada tramo de la ruta.
var lanes: PackedFloat32Array
var seg: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate() as Main
	main.show_menu = false
	root.add_child(main)
	for i: int in 4:
		await physics_frame
	map = main.world.map
	var via: PackedStringArray = PackedStringArray(["plaza_mayor", "estacion", "museo", "puente_nuevo", "san_lazaro", "neones", "bocana"])
	var max_time: float = 240.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--via="):
			via = a.trim_prefix("--via=").split(",")
		elif a.begins_with("--hour="):
			main.day_night.hour = float(a.trim_prefix("--hour="))
		elif a.begins_with("--max="):
			max_time = float(a.trim_prefix("--max="))
	var router := RoadRouter.new(map)
	for k: int in via.size() - 1:
		var part: PackedVector2Array = router.route(map.poi(via[k]), map.poi(via[k + 1]))
		# sin el primer y último punto (los puntos de interés, fuera de la calle): de cruce a cruce
		for j: int in range(1, part.size() - 1):
			if path.is_empty() or path[path.size() - 1].distance_to(part[j]) > 1.0:
				path.append(part[j])
	for k: int in path.size() - 1:
		var near: Array = map.closest_road((path[k] + path[k + 1]) / 2.0, 10.0)
		var w: float = map.width(int(near[0])) if not near.is_empty() else 8.0
		lanes.append(LANE if w < 12.0 else w / 4.0)
	lanes.append(LANE)
	print("drive_film: ruta de %d cruces, %.0f m" % [path.size(), _length()])
	car = main.cars[0]
	var d: Vector2 = (path[1] - path[0]).normalized()
	var start: Vector2 = path[0] - d.orthogonal() * lanes[0]
	car.global_position = Vector3(start.x, main.world.terrain.surface(start) + 1.0, start.y)
	car.rotation = Vector3(0, atan2(-d.x, -d.y), 0)
	main.driving.enter(car)
	if main.camera.has_method("snap"):
		main.camera.call("snap")
	var t: float = 0.0
	var stuck: float = 0.0
	var reverse_t: float = 0.0
	while t < max_time:
		await physics_frame
		t += 1.0 / 60.0
		car.hp = car.data.max_hp
		var p3: Vector3 = car.global_position
		var p := Vector2(p3.x, p3.z)
		_advance(p)
		if fmod(t, 10.0) < 1.0 / 60.0:
			print("  t=%3.0f s  tramo %d/%d  (%.0f, %.0f)  %.1f m/s" % [t, seg, path.size() - 1, p.x, p.y, car.speed])
		if seg >= path.size() - 1:
			break
		var goal: Vector2 = _ahead(p, LOOKAHEAD)
		var fwd: Vector3 = -car.global_transform.basis.z
		var want := Vector3(goal.x - p.x, 0, goal.y - p.y)
		var ang: float = Vector3(fwd.x, 0, fwd.z).signed_angle_to(want, Vector3.UP)
		# velocidad: más despacio cuanto más se tuerce la ruta en los próximos metros
		var far: Vector2 = _ahead(p, BRAKE_AHEAD)
		var bend: float = absf((goal - p).angle_to(far - goal))
		var target: float = lerpf(FAST, SLOW, clampf(bend / 1.2, 0.0, 1.0))
		if reverse_t > 0.0:  # atascado contra algo: marcha atrás un momento
			reverse_t -= 1.0 / 60.0
			_axis("left", "right", -clampf(ang * 2.0, -1.0, 1.0))
			_axis("forward", "back", -1.0)
			continue
		_axis("left", "right", clampf(ang * 2.2, -1.0, 1.0))
		if car.speed > target + 2.0:
			_axis("forward", "back", -0.6)
		else:
			_axis("forward", "back", 1.0 if car.speed < target else 0.0)
		stuck = stuck + 1.0 / 60.0 if absf(car.speed) < 1.5 else 0.0
		if stuck > 1.5:
			for k: int in car.get_slide_collision_count():
				var c: KinematicCollision3D = car.get_slide_collision(k)
				var cn: Node = c.get_collider() as Node
				if absf(c.get_normal().y) < 0.5:
					print("  atasco en (%.0f, %.1f, %.0f) contra %s/%s n=%s" % [p3.x, p3.y, p3.z, cn.get_parent().name, cn.name, c.get_normal().snapped(Vector3.ONE * 0.01)])
			stuck = 0.0
			reverse_t = 1.2
	print("drive_film: %.0f s de paseo" % t)
	quit()


## Avanza el tramo actual cuando el coche ya ha pasado su final.
func _advance(p: Vector2) -> void:
	while seg < path.size() - 1:
		var a: Vector2 = path[seg]
		var b: Vector2 = path[seg + 1]
		var l: float = a.distance_to(b)
		if l < 0.5 or (p - a).dot((b - a) / l) > l - 2.0:
			seg += 1
		else:
			return


## Punto de la ruta (en el carril derecho) `dist` metros por delante de la proyección del coche.
func _ahead(p: Vector2, dist: float) -> Vector2:
	var k: int = seg
	var a: Vector2 = path[k]
	var b: Vector2 = path[mini(k + 1, path.size() - 1)]
	var along: float = clampf((p - a).dot((b - a).normalized()), 0.0, a.distance_to(b)) + dist
	while k < path.size() - 1:
		a = path[k]
		b = path[k + 1]
		var l: float = a.distance_to(b)
		if along <= l or k == path.size() - 2:
			var d: Vector2 = (b - a) / maxf(l, 0.01)
			return a + d * minf(along, l) - d.orthogonal() * lanes[k]
		along -= l
		k += 1
	return path[path.size() - 1]


func _length() -> float:
	var l: float = 0.0
	for k: int in path.size() - 1:
		l += path[k].distance_to(path[k + 1])
	return l


## Pulsa una de las dos acciones con la fuerza de `v` (positivo: `pos`; negativo: `neg`).
func _axis(pos: String, neg: String, v: float) -> void:
	Input.action_release(pos)
	Input.action_release(neg)
	if v > 0.01:
		Input.action_press(pos, v)
	elif v < -0.01:
		Input.action_press(neg, -v)
