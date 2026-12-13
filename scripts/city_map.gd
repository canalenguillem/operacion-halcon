class_name CityMap
extends RefCounted
## La isla y su ciudad tal como las describe `data/map/city.json` (lo genera `tools/map/layout.py`).
## Solo datos y consultas (sin nodos), con tests en `tests/test_city_map.gd`.
## Coordenadas 2D: `Vector2(x, z)` del mundo, en metros (el norte es -z).

const PATH: String = "res://data/map/city.json"
## Tamaño de las celdas del índice espacial de calles.
const CELL: float = 100.0

var nodes: PackedVector2Array = PackedVector2Array()
## Altura de la calzada en cada cruce (las calles suben y bajan con el relieve, con pendiente limitada).
var node_y: PackedFloat32Array = PackedFloat32Array()
var road_a: PackedInt32Array = PackedInt32Array()
var road_b: PackedInt32Array = PackedInt32Array()
var road_type: PackedStringArray = PackedStringArray()
## Calle o vía a la que pertenece cada tramo (barrio, o el nombre de la vía: a7, ap0, paseo_ria…).
var road_district: PackedStringArray = PackedStringArray()
## Tramos en túnel (artificial: la vía va en su trinchera con muros y techo).
var road_tunnel: PackedByteArray = PackedByteArray()
var road_bridge: Array[bool] = []
var road_widths: Dictionary = {}
var sidewalk: float = 3.0
var player_start: Vector2 = Vector2.ZERO
var island: PackedVector2Array = PackedVector2Array()
## Islotes: {id, center: Vector2, radius}.
var islets: Array[Dictionary] = []
var river_line: PackedVector2Array = PackedVector2Array()
var river_width: float = 40.0
var beaches: Array[PackedVector2Array] = []
var piers: Array[PackedVector2Array] = []
## Colinas: {id, center: Vector2, radius, height}.
var hills: Array[Dictionary] = []
## Embalses: {id, poly: PackedVector2Array, level (altura del agua), dam: PackedVector2Array (eje de la presa)}.
var lakes: Array[Dictionary] = []
## Relieve natural (sin calles) en una rejilla: esquina, lado de la celda y tamaño.
var relief_origin: Vector2 = Vector2.ZERO
var relief_cell: float = 20.0
var relief_cols: int = 0
var relief_rows: int = 0
var relief: PackedFloat32Array = PackedFloat32Array()
## Misión: centro de la base aérea, aeródromo de destino, baterías de la ruta y coches del aeropuerto.
var base_center: Vector2 = Vector2(0, -1000)
var dest: Vector2 = Vector2(6000, 5000)
var route_sams: PackedVector2Array = PackedVector2Array()
var car_spots: PackedVector2Array = PackedVector2Array()
## Ferrocarril (una línea de doble vía, ver `tools/map/rail.py`): eje con su altura (carril) cada
## ~10 m, clase de cada punto («suelo», «viaducto», «tunel»), distancia recorrida hasta cada punto,
## media anchura de la plataforma, estaciones {name, s, from, to, pos: Vector2, y, kind, yaw} y pasos a
## nivel {pos: Vector2, s, road, y}.
var rail_pts: PackedVector3Array = PackedVector3Array()
var rail_kind: PackedStringArray = PackedStringArray()
var rail_s: PackedFloat32Array = PackedFloat32Array()
var rail_half_width: float = 6.0
var rail_stations: Array[Dictionary] = []
var rail_crossings: Array[Dictionary] = []
## Barrios: {id, name, style, poly: PackedVector2Array}.
var districts: Array[Dictionary] = []
## Zonas sin calles (parque, golf, estadio…): id → polígono.
var zones: Dictionary = {}
## Aeropuerto civil: runway, taxiway, apron, terminal, parking → polígono.
var airport: Dictionary = {}
## Lugares de interés: {id, name, pos: Vector2}.
var pois: Array[Dictionary] = []

## Edificios (en paralelo): centro, giro (yaw de Godot: el eje X local va a lo largo de la calle
## y la fachada, -Z local, mira a la calle), tamaño (ancho, alto, fondo), tipo y variante (0-99).
var b_pos: PackedVector2Array = PackedVector2Array()
var b_yaw: PackedFloat32Array = PackedFloat32Array()
var b_size: PackedVector3Array = PackedVector3Array()
var b_kind: PackedStringArray = PackedStringArray()
var b_var: PackedInt32Array = PackedInt32Array()
## Pilas de contenedores del puerto: posición, giro (yaw de Godot), pisos y variante (color).
var c_pos: PackedVector2Array = PackedVector2Array()
var c_yaw: PackedFloat32Array = PackedFloat32Array()
var c_levels: PackedInt32Array = PackedInt32Array()
var c_var: PackedInt32Array = PackedInt32Array()
## Edificios singulares: {id, kind, pos: Vector2, yaw, w, d}.
var landmarks: Array[Dictionary] = []
## Pasos elevados: {at: Vector2, upper: int, lower: int} (índices de calle; la de arriba es una autovía).
var overpasses: Array[Dictionary] = []
## Rotondas y plazas redondas de los pueblos: {center: Vector2, radius: float, plaza: bool}.
var roundabouts: Array[Dictionary] = []

var _cells: Dictionary = {}
## Tramos de vía de tren por celda (como `_cells` con las calles).
var _rail_cells: Dictionary = {}
## Calles que salen de cada cruce.
var _adj: Array[PackedInt32Array] = []
var _river_poly: PackedVector2Array = PackedVector2Array()

static var _default: CityMap = null


## El mapa del juego (se carga una vez).
static func get_default() -> CityMap:
	if _default == null:
		_default = CityMap.load_file(PATH)
	return _default


static func load_file(path: String) -> CityMap:
	var text: String = FileAccess.get_file_as_string(path)
	var data: Dictionary = JSON.parse_string(text) as Dictionary
	var m := CityMap.new()
	m._read(data)
	return m


static func _vec(v: Variant) -> Vector2:
	var a: Array = v as Array
	return Vector2(float(a[0]), float(a[1]))


static func _poly(v: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Variant in (v as Array):
		out.append(_vec(p))
	return out


func _read_railway(v: Variant) -> void:
	if not v is Dictionary:  # mapas viejos: lista vacía
		return
	var rd: Dictionary = v as Dictionary
	rail_half_width = float(rd.get("half_width", 6.0))
	for p: Variant in (rd.get("pts", []) as Array):
		var a: Array = p as Array
		rail_pts.append(Vector3(float(a[0]), float(a[2]), float(a[1])))
		rail_s.append(0.0 if rail_s.is_empty() else rail_s[-1] + Vector2(rail_pts[-2].x, rail_pts[-2].z).distance_to(Vector2(float(a[0]), float(a[1]))))
	for k: Variant in (rd.get("kind", []) as Array):
		rail_kind.append(str(k))
	for s: Variant in (rd.get("stations", []) as Array):
		var sd: Dictionary = s as Dictionary
		rail_stations.append({"name": str(sd["name"]), "s": float(sd["s"]), "from": float(sd["from"]), "to": float(sd["to"]),
			"pos": _vec(sd["pos"]), "y": float(sd["y"]), "kind": str(sd["kind"]), "yaw": float(sd["yaw"])})
	for k: int in rail_pts.size() - 1:
		var a2 := Vector2(rail_pts[k].x, rail_pts[k].z)
		var b2 := Vector2(rail_pts[k + 1].x, rail_pts[k + 1].z)
		for p2: Vector2 in [a2, b2]:
			var key := Vector2i(floori(p2.x / CELL), floori(p2.y / CELL))
			if not _rail_cells.has(key):
				_rail_cells[key] = PackedInt32Array()
			if not (_rail_cells[key] as PackedInt32Array).has(k):
				var cell: PackedInt32Array = _rail_cells[key]
				cell.append(k)
				_rail_cells[key] = cell
	for c: Variant in (rd.get("crossings", []) as Array):
		var cd: Dictionary = c as Dictionary
		rail_crossings.append({"pos": _vec(cd["pos"]), "s": float(cd["s"]), "road": int(cd["road"]), "y": float(cd["y"])})


## Distancia de `p` al borde de la plataforma de la vía del tren (negativa: encima); INF si no hay
## vía cerca.
func rail_clearance(p: Vector2) -> float:
	var best: float = INF
	var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			for k: int in (_rail_cells.get(key + Vector2i(dx, dz), PackedInt32Array()) as PackedInt32Array):
				var a := Vector2(rail_pts[k].x, rail_pts[k].z)
				var b := Vector2(rail_pts[k + 1].x, rail_pts[k + 1].z)
				best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) - rail_half_width)
	return best


## Longitud de la línea de tren.
func rail_length() -> float:
	return 0.0 if rail_s.is_empty() else rail_s[-1]


## Índice del tramo de vía que contiene la distancia `s` (desde el primer punto).
func rail_segment(s: float) -> int:
	var lo: int = 0
	var hi: int = rail_s.size() - 1
	while hi - lo > 1:
		var mid: int = (lo + hi) / 2
		if rail_s[mid] <= s:
			lo = mid
		else:
			hi = mid
	return lo


## Punto del eje de la vía (a la altura del carril) a `s` metros del principio.
func rail_point(s: float) -> Vector3:
	var k: int = rail_segment(clampf(s, 0.0, rail_length()))
	var len_k: float = rail_s[k + 1] - rail_s[k]
	var t: float = 0.0 if len_k < 0.001 else clampf((s - rail_s[k]) / len_k, 0.0, 1.0)
	return rail_pts[k].lerp(rail_pts[k + 1], t)


func _read(d: Dictionary) -> void:
	for p: Variant in (d["nodes"] as Array):
		nodes.append(_vec(p))
	for r: Variant in (d["roads"] as Array):
		var rd: Dictionary = r as Dictionary
		road_a.append(int(rd["a"]))
		road_b.append(int(rd["b"]))
		road_type.append(str(rd["type"]))
		road_district.append(str(rd.get("district", "")))
		road_tunnel.append(1 if bool(rd.get("tunnel", false)) else 0)
		road_bridge.append(bool(rd["bridge"]))
	for y: Variant in (d.get("node_y", []) as Array):
		node_y.append(float(y))
	node_y.resize(nodes.size())  # los mapas sin alturas quedan a 0
	road_widths = d["road_width"] as Dictionary
	sidewalk = float(d["sidewalk"])
	player_start = _vec(d["player_start"])
	island = _poly(d["island"])
	for i: Variant in (d["islets"] as Array):
		var idict: Dictionary = i as Dictionary
		islets.append({"id": str(idict["id"]), "center": _vec(idict["center"]), "radius": float(idict["radius"])})
	var river: Dictionary = d["river"] as Dictionary
	river_line = _poly(river["line"])
	river_width = float(river["width"])
	_river_poly = river_polygon()
	for b: Variant in (d.get("beaches", []) as Array):
		beaches.append(_poly(b))
	for p: Variant in (d["piers"] as Array):
		piers.append(_poly(p))
	for h: Variant in (d["hills"] as Array):
		var hd: Dictionary = h as Dictionary
		hills.append({"id": str(hd["id"]), "center": _vec(hd["center"]), "radius": float(hd["radius"]), "height": float(hd["height"])})
	_read_railway(d.get("railway", {}))
	for l: Variant in (d.get("lakes", []) as Array):
		var ld: Dictionary = l as Dictionary
		lakes.append({"id": str(ld["id"]), "poly": _poly(ld["poly"]), "level": float(ld["level"]), "dam": _poly(ld["dam"])})
	for o: Variant in (d.get("overpasses", []) as Array):
		var od: Dictionary = o as Dictionary
		overpasses.append({"at": _vec(od["at"]), "upper": int(od["upper"]), "lower": int(od["lower"])})
	for r: Variant in (d.get("roundabouts", []) as Array):
		var rd: Dictionary = r as Dictionary
		roundabouts.append({"center": _vec(rd["center"]), "radius": float(rd["radius"]), "plaza": bool(rd.get("plaza", false))})
	if d.has("relief"):
		var rd: Dictionary = d["relief"] as Dictionary
		relief_origin = _vec(rd["origin"])
		relief_cell = float(rd["cell"])
		relief_cols = int(rd["cols"])
		relief_rows = int(rd["rows"])
		var raw: PackedByteArray = Marshalls.base64_to_raw(str(rd["data"]))
		var scale: float = float(rd["scale"])
		relief.resize(relief_cols * relief_rows)
		for k: int in relief.size():
			relief[k] = raw.decode_s16(k * 2) * scale
	if d.has("mission"):
		var md: Dictionary = d["mission"] as Dictionary
		base_center = _vec(md["base_center"])
		dest = _vec(md["dest"])
		route_sams = _poly(md["route_sams"])
		car_spots = _poly(md["car_spots"])
	for dist: Variant in (d["districts"] as Array):
		var dd: Dictionary = dist as Dictionary
		districts.append({"id": str(dd["id"]), "name": str(dd["name"]), "style": str(dd["style"]), "poly": _poly(dd["poly"])})
	var zd: Dictionary = d["zones"] as Dictionary
	for k: Variant in zd:
		zones[str(k)] = _poly(zd[k])
	var ad: Dictionary = d["airport"] as Dictionary
	for k: Variant in ad:
		airport[str(k)] = _poly(ad[k])
	for p: Variant in (d["pois"] as Array):
		var pd: Dictionary = p as Dictionary
		pois.append({"id": str(pd["id"]), "name": str(pd["name"]), "pos": _vec(pd["pos"])})
	for b: Variant in (d.get("buildings", []) as Array):
		var ba: Array = b as Array
		b_pos.append(Vector2(float(ba[0]), float(ba[1])))
		b_yaw.append(float(ba[2]))
		b_size.append(Vector3(float(ba[3]), float(ba[5]), float(ba[4])))
		b_kind.append(str(ba[6]))
		b_var.append(int(ba[7]))
	for c: Variant in (d.get("containers", []) as Array):
		var ca: Array = c as Array
		c_pos.append(Vector2(float(ca[0]), float(ca[1])))
		c_yaw.append(float(ca[2]))
		c_levels.append(int(ca[3]))
		c_var.append(int(ca[4]))
	for l: Variant in (d.get("landmarks", []) as Array):
		var ld: Dictionary = l as Dictionary
		landmarks.append({"id": str(ld["id"]), "kind": str(ld["kind"]), "pos": Vector2(float(ld["x"]), float(ld["z"])),
			"yaw": float(ld["yaw"]), "w": float(ld["w"]), "d": float(ld["d"])})
	_index_roads()


func road_count() -> int:
	return road_a.size()


## Anchura de la calzada de la calle `i` (sin aceras).
func width(i: int) -> float:
	return float(road_widths[road_type[i]])


func road_start(i: int) -> Vector2:
	return nodes[road_a[i]]


func road_end(i: int) -> Vector2:
	return nodes[road_b[i]]


## Altura natural del terreno (sin calles), interpolada en la rejilla del relieve. 0 si no hay relieve.
func relief_at(p: Vector2) -> float:
	if relief.is_empty():
		return 0.0
	var fx: float = (p.x - relief_origin.x) / relief_cell
	var fz: float = (p.y - relief_origin.y) / relief_cell
	var c: int = clampi(floori(fx), 0, relief_cols - 2)
	var r: int = clampi(floori(fz), 0, relief_rows - 2)
	var u: float = clampf(fx - c, 0.0, 1.0)
	var v: float = clampf(fz - r, 0.0, 1.0)
	var k: int = r * relief_cols + c
	var top: float = lerpf(relief[k], relief[k + 1], u)
	var bottom: float = lerpf(relief[k + relief_cols], relief[k + relief_cols + 1], u)
	return lerpf(top, bottom, v)


## Altura de la calzada de la calle `i` en el punto `p` de su eje (entre las de sus dos cruces).
func road_y(i: int, p: Vector2) -> float:
	var a: Vector2 = road_start(i)
	var b: Vector2 = road_end(i)
	var len2: float = a.distance_squared_to(b)
	var t: float = 0.0 if len2 < 0.001 else clampf((p - a).dot(b - a) / len2, 0.0, 1.0)
	return lerpf(node_y[road_a[i]], node_y[road_b[i]], t)


## Rectángulo que contiene la isla.
func island_bounds() -> Rect2:
	var r := Rect2(island[0], Vector2.ZERO)
	for p: Vector2 in island:
		r = r.expand(p)
	return r


## Polígono del río (la línea engordada a su anchura), para recortarlo del suelo.
func river_polygon() -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var half: float = river_width / 2.0
	for i: int in river_line.size():
		var prev: Vector2 = river_line[maxi(i - 1, 0)]
		var next: Vector2 = river_line[mini(i + 1, river_line.size() - 1)]
		var n: Vector2 = (next - prev).normalized().orthogonal()
		left.append(river_line[i] + n * half)
		right.append(river_line[i] - n * half)
	right.reverse()
	left.append_array(right)
	return left


## ¿Es tierra firme? (isla o islote, fuera del río y de los embalses).
func on_land(p: Vector2) -> bool:
	if Geometry2D.is_point_in_polygon(p, _river_poly):
		return false
	for l: Dictionary in lakes:
		if Geometry2D.is_point_in_polygon(p, l["poly"] as PackedVector2Array):
			return false
	# `is_point_in_polygon` falla en algún punto suelto (el rayo que lanza roza un vértice: pasó en
	# (998.5, -212.6), a 380 m de la costa); con una segunda prueba 2 cm al lado no se cuela ninguno
	if Geometry2D.is_point_in_polygon(p, island) or Geometry2D.is_point_in_polygon(p + Vector2(0.013, 0.017), island):
		return true
	for p2: PackedVector2Array in piers:
		if Geometry2D.is_point_in_polygon(p, p2):
			return true
	for i: Dictionary in islets:
		if p.distance_to(i["center"] as Vector2) < float(i["radius"]):
			return true
	return false


## Id del barrio en el que está el punto ("" si es campo).
func district_at(p: Vector2) -> String:
	for d: Dictionary in districts:
		if Geometry2D.is_point_in_polygon(p, d["poly"] as PackedVector2Array):
			return str(d["id"])
	return ""


func in_zone(p: Vector2) -> bool:
	for k: String in zones:
		if Geometry2D.is_point_in_polygon(p, zones[k] as PackedVector2Array):
			return true
	return false


## Posición de un lugar de interés por su id.
func poi(id: String) -> Vector2:
	for p: Dictionary in pois:
		if p["id"] == id:
			return p["pos"] as Vector2
	return Vector2.ZERO


## Distancia del punto al borde de la calzada más cercana (negativa si está sobre una calzada).
func road_clearance(p: Vector2) -> float:
	var best: float = 1e9
	var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			for i: int in (_cells.get(key + Vector2i(dx, dz), []) as Array):
				var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, road_start(i), road_end(i))
				best = minf(best, p.distance_to(q) - width(i) / 2.0)
	return best


## La calle más cercana a menos de `max_dist` metros (de su eje): [índice, punto del eje], o [] si no hay.
func closest_road(p: Vector2, max_dist: float) -> Array:
	var best: float = max_dist
	var out: Array = []
	var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			for i: int in (_cells.get(key + Vector2i(dx, dz), []) as Array):
				var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, road_start(i), road_end(i))
				var dd: float = p.distance_to(q)
				if dd < best:
					best = dd
					out = [i, q]
	return out


## Altura más baja de las calzadas (con su acera y `pad` metros más) que pisan el punto; INF si
## ninguna. El terreno bajo las calles va a esta altura: así no asoma por encima de ninguna, ni
## en los cruces, donde se juntan calles con distinta pendiente.
func paved_height(p: Vector2, pad: float) -> float:
	var best: float = INF
	var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			for i: int in (_cells.get(key + Vector2i(dx, dz), []) as Array):
				var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, road_start(i), road_end(i))
				if p.distance_to(q) < width(i) / 2.0 + sidewalk + pad:
					best = minf(best, road_y(i, q))
	return best


## Altura de la calzada de una rotonda (la media de su anillo) o NAN si no hay calles en él.
func roundabout_y(rb: Dictionary) -> float:
	var c: Vector2 = rb["center"]
	var r: float = rb["radius"]
	var sum: float = 0.0
	var n: int = 0
	for k: int in 12:
		var h: float = paved_height(c + Vector2.from_angle(TAU * k / 12.0) * r, 0.0)
		if h < INF:
			sum += h
			n += 1
	return sum / n if n > 0 else NAN


func building_count() -> int:
	return b_pos.size()


## Esquinas de un rectángulo girado `yaw` (convención de Godot) de `w` × `d` metros.
static func rect_corners(c: Vector2, yaw: float, w: float, d: float) -> PackedVector2Array:
	var u := Vector2(cos(yaw), -sin(yaw)) * (w / 2.0)
	var v := Vector2(sin(yaw), cos(yaw)) * (d / 2.0)
	return PackedVector2Array([c - u - v, c + u - v, c + u + v, c - u + v])


## Mapa hecho a mano (tests): cruces, calles (pares de cruces) y sus tipos.
static func from_graph(points: PackedVector2Array, a: PackedInt32Array, b: PackedInt32Array, types: PackedStringArray) -> CityMap:
	var m := CityMap.new()
	m.nodes = points
	m.road_a = a
	m.road_b = b
	m.road_type = types
	for i: int in a.size():
		m.road_bridge.append(false)
	m.node_y.resize(points.size())
	m.road_widths = {"autovia": 18.0, "avenida": 18.0, "calle": 11.0, "carretera": 8.0, "muelle": 10.0, "callejon": 7.0}
	m._index_roads()
	return m


## Calles que salen del cruce `n`.
func edges_at(n: int) -> PackedInt32Array:
	return _adj[n]


## Dirección (unitaria) de la calle `i` saliendo del cruce `n`.
func dir_from(n: int, i: int) -> Vector2:
	var other: int = road_b[i] if road_a[i] == n else road_a[i]
	return (nodes[other] - nodes[n]).normalized()


## Distancia desde el cruce `n`, a lo largo de la calle `i`, a partir de la cual la calzada de `i`
## ya no pisa ninguna otra calle del cruce (ni su acera). Tiene en cuenta el ángulo: en los cruces
## en ángulo agudo hay que alejarse mucho más. 0 si el cruce solo une dos tramos de la misma calle.
func junction_setback(n: int, i: int) -> float:
	var edges: PackedInt32Array = _adj[n]
	if edges.size() <= 2:
		return 0.0
	var di: Vector2 = dir_from(n, i)
	var hi: float = width(i) / 2.0
	var best: float = 0.0
	for j: int in edges:
		if j == i:
			continue
		var dj: Vector2 = dir_from(n, j)
		var s: float = absf(di.cross(dj))
		var c: float = di.dot(dj)
		if s < 0.17 and c < 0.0:
			continue  # la misma calle que sigue recta al otro lado
		var hj: float = width(j) / 2.0 + sidewalk
		if c <= 0.0:
			# en ángulo abierto (más de 90°) las calzadas solo se tocan en el propio cruce:
			# basta con salir de la otra calle y su acera (si no, una calle que sigue casi recta
			# con un leve quiebro pedía 40 m)
			best = maxf(best, hj)
		else:
			best = maxf(best, 40.0 if s < 0.17 else (hj + hi * c) / s)
	return minf(best, 40.0)


func _index_roads() -> void:
	_adj.resize(nodes.size())
	for i: int in road_count():
		_adj[road_a[i]].append(i)
		_adj[road_b[i]].append(i)
	for i: int in road_count():
		var a: Vector2 = road_start(i)
		var b: Vector2 = road_end(i)
		var steps: int = maxi(1, ceili(a.distance_to(b) / (CELL * 0.5)))
		var seen: Dictionary = {}
		for s: int in steps + 1:
			var p: Vector2 = a.lerp(b, float(s) / steps)
			var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
			if not seen.has(key):
				seen[key] = true
				if not _cells.has(key):
					_cells[key] = []
				(_cells[key] as Array).append(i)
