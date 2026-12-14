class_name Countryside
extends RefCounted
## La vegetación del campo por zonas (`biome`): pinares en la sierra y en las laderas empinadas,
## olivares en filas en las lomas, viñas en la meseta, cañaverales junto al río y en las marismas,
## y prado con algún árbol suelto; muros de piedra seca junto a las carreteras del campo y rocas en
## la costa (más grandes y juntas en las calas), estos dos con colisión. Las parcelas (de `parcel` metros) deciden si una loma es olivar
## o prado y si la meseta es viña. Todo con `MultiMesh` en trozos con distancia de dibujo, y siempre
## igual (cada sitio tiene su número fijo). Los colores del suelo de cada zona (`ground_tint`) los
## pinta `Terrain`, para que de lejos, donde ya no se dibujan los árboles, el monte siga siendo pinar.
## Ajustes en `data/countryside.tres`.

const DATA: CountrysideData = preload("res://data/countryside.tres")
const TRUNK: Color = Color(0.4, 0.3, 0.2)
const PINE: Color = Color(0.17, 0.31, 0.15)
const OLIVE: Color = Color(0.42, 0.5, 0.34)
const MEADOW_TREE: Color = Color(0.24, 0.42, 0.14)
const REED: Color = Color(0.55, 0.6, 0.32)
const VINE: Color = Color(0.3, 0.46, 0.18)
const STONE: Color = Color(0.5, 0.45, 0.36)
const ROCK: Color = Color(0.5, 0.47, 0.42)
## Giros posibles de las filas de cada parcela (radianes).
const ROW_ANGLES: Array[float] = [0.0, 0.35, -0.3, 1.2, 0.8, -1.0]

var map: CityMap
var terrain: Terrain
var parent: Node3D
var data: CountrysideData = DATA
## Cuántas plantas de cada clase (pino, pino_cono, olivo, vina, cana, arbol) para los tests.
var counts: Dictionary = {}
## Dónde se ha plantado algo (pie de cada planta y centro de cada tramo de viña).
var planted: PackedVector2Array = PackedVector2Array()
var _parts: Dictionary = {}
var _mat: StandardMaterial3D
var _body: StaticBody3D


func _init(m: CityMap, t: Terrain, p: Node3D) -> void:
	map = m
	terrain = t
	parent = p


# ---------------------------------------------------------------- zonas (lógica pura)

## Zona del campo en un punto: "canaveral", "pinar", "vina", "olivar" o "prado".
## `h` es la altura del suelo, `ny` la componente vertical de su normal, `river_d` la distancia a
## la orilla del río y `parcel_roll` el número fijo (0-9999) de la parcela.
static func biome(d: CountrysideData, p: Vector2, h: float, ny: float, river_d: float, in_marsh: bool, parcel_roll: int) -> String:
	if in_marsh or (river_d < d.reed_reach and h < d.reed_height):
		return "canaveral"
	if h > d.pine_height or (ny < d.pine_slope and h > d.pine_slope_height):
		return "pinar"
	if p.distance_to(d.meseta_center) < d.meseta_radius and h > d.vine_height and parcel_roll % 100 < d.vine_share:
		return "vina"
	if h > d.olive_height and (parcel_roll / 100) % 100 < d.olive_share:
		return "olivar"
	return "prado"


## Número fijo (0-9999) de la parcela en la que cae `p`.
static func parcel_roll(d: CountrysideData, p: Vector2) -> int:
	var c := Vector2i(floori(p.x / d.parcel), floori(p.y / d.parcel))
	return hash_int(c.x * 92837111 ^ c.y * 689287499) % 10000


## Mezcla un entero en otro que parece aleatorio (siempre el mismo para la misma entrada).
static func hash_int(x: int) -> int:
	var h: int = x * 1274126177
	h = (h ^ (h >> 15)) * 2246822519
	h = h ^ (h >> 13)
	return absi(h) % 1000000007


## Color del suelo de cada zona (el prado no cambia: lo pone `Terrain` con su ruido).
static func ground_tint(d: CountrysideData, zone: String) -> Color:
	match zone:
		"pinar":
			return d.pine_ground
		"olivar":
			return d.olive_ground
		"vina":
			return d.vine_ground
		"canaveral":
			return d.reed_ground
	return Color(0, 0, 0, 0)


## Distancia de `p` a la orilla del río (negativa dentro del cauce).
static func river_distance(m: CityMap, p: Vector2) -> float:
	var best: float = INF
	for i: int in m.river_line.size() - 1:
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, m.river_line[i], m.river_line[i + 1])
		best = minf(best, p.distance_to(q))
	return best - m.river_width / 2.0


## La zona en un punto del mapa de verdad (con el terreno ya hecho).
func zone_at(p: Vector2) -> String:
	var h: float = terrain.surface(p)
	return biome(data, p, h, _slope(p, h), river_distance(map, p), _in_marsh(p), parcel_roll(data, p))


func _slope(p: Vector2, h: float) -> float:
	var gx: float = (terrain.surface(p + Vector2(3, 0)) - h) / 3.0
	var gz: float = (terrain.surface(p + Vector2(0, 3)) - h) / 3.0
	return 1.0 / sqrt(1.0 + gx * gx + gz * gz)


func _in_marsh(p: Vector2) -> bool:
	var marsh: PackedVector2Array = map.zones.get("marismas", PackedVector2Array()) as PackedVector2Array
	return Geometry2D.is_point_in_polygon(p, marsh)


# ---------------------------------------------------------------- plantar

func build() -> void:
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 1.0
	_body = StaticBody3D.new()
	_body.name = "CountrySolid"
	parent.add_child(_body)
	var area: Rect2 = map.island_bounds()
	for i: int in map.road_count():
		if map.road_type[i] == "carretera" and not map.road_bridge[i]:
			_walls(i)
	_coast_rocks()
	# pinos, árboles del prado y cañas: en una rejilla con un poco de desorden
	var step: float = data.grid
	for gz: int in int(area.size.y / step) + 1:
		for gx: int in int(area.size.x / step) + 1:
			var roll: int = hash_int(gx * 73856093 ^ gz * 19349663)
			var jitter := Vector2(float(roll % 1000) / 1000.0, float((roll / 1000) % 1000) / 1000.0)
			var p: Vector2 = area.position + (Vector2(gx, gz) + jitter * 0.8) * step
			var fill: int = (roll / 1000000) % 100
			if fill >= maxi(data.pine_fill, maxi(data.meadow_fill, data.reed_fill)):
				continue
			var zone: String = zone_at(p)
			var want: int = {"pinar": data.pine_fill, "prado": data.meadow_fill, "canaveral": data.reed_fill}.get(zone, -1)
			if fill >= want or not World.clear_spot(p.x, p.y):
				continue
			match zone:
				"pinar":
					_pine(p, roll)
				"prado":
					_meadow_tree(p, roll)
				"canaveral":
					_reeds(p, roll)
	# olivos y viñas: por parcelas, en filas
	var p0 := Vector2i(floori(area.position.x / data.parcel), floori(area.position.y / data.parcel))
	var p1 := Vector2i(floori(area.end.x / data.parcel), floori(area.end.y / data.parcel))
	for cz: int in range(p0.y, p1.y + 1):
		for cx: int in range(p0.x, p1.x + 1):
			_parcel(Vector2(cx, cz) * data.parcel)
	_flush()


## Las filas de una parcela (con un margen de camino alrededor): olivos o viñas donde la zona lo sea.
func _parcel(corner: Vector2) -> void:
	var center: Vector2 = corner + Vector2.ONE * data.parcel / 2.0
	var roll: int = parcel_roll(data, center)
	var angle: float = ROW_ANGLES[roll % ROW_ANGLES.size()]
	var along := Vector2(cos(angle), sin(angle))
	var across := Vector2(-along.y, along.x)
	var half: float = data.parcel / 2.0 - 6.0
	var olive: bool = (roll / 100) % 100 < data.olive_share
	var vine: bool = roll % 100 < data.vine_share and center.distance_to(data.meseta_center) < data.meseta_radius + data.parcel
	if not olive and not vine:
		return
	if vine:
		var u: float = -half
		while u <= half:
			var v: float = -half
			while v + data.vine_segment <= half:
				var a: Vector2 = center + across * u + along * v
				var b: Vector2 = a + along * data.vine_segment
				if _inside(a, corner) and _inside(b, corner) and zone_at((a + b) / 2.0) == "vina" \
						and World.clear_spot(a.x, a.y) and World.clear_spot(b.x, b.y) and World.clear_spot((a.x + b.x) / 2.0, (a.y + b.y) / 2.0):
					_vine(a, b)
				v += data.vine_segment + 0.6
			u += data.vine_row
		return
	var u2: float = -half
	while u2 <= half:
		var v2: float = -half
		while v2 <= half:
			var p: Vector2 = center + across * u2 + along * v2
			if _inside(p, corner) and zone_at(p) == "olivar" and World.clear_spot(p.x, p.y):
				_olive(p, hash_int(int(p.x * 7.0) ^ int(p.y * 13.0)))
			v2 += data.olive_step
		u2 += data.olive_step


## Muros de piedra seca a los dos lados de la carretera `i`, por tramos, donde es campo.
func _walls(i: int) -> void:
	var a: Vector2 = map.road_start(i)
	var b: Vector2 = map.road_end(i)
	var length: float = a.distance_to(b)
	if length < 2.0:
		return
	var d: Vector2 = (b - a) / length
	var n: Vector2 = d.orthogonal()
	var off: float = map.width(i) / 2.0 + data.wall_offset
	# la carretera está troceada en tramos cortos: el muro sigue de uno a otro y solo se corta en los
	# cruces de verdad (más de dos calles)
	var t0: float = 12.0 if map.edges_at(map.road_a[i]).size() > 2 else 0.0
	var t1: float = length - (12.0 if map.edges_at(map.road_b[i]).size() > 2 else 0.0)
	var pieces: int = maxi(1, roundi((t1 - t0) / data.wall_segment))
	var seg: float = (t1 - t0) / pieces
	if seg < 2.0:
		return
	for k: int in pieces:
		var t: float = t0 + k * seg
		for s: float in [1.0, -1.0]:
			var roll: int = hash_int(i * 7349 + k * 31 + (1 if s > 0.0 else 0))
			if roll % 100 >= data.wall_fill:
				continue
			var p: Vector2 = a + d * t + n * s * off
			var q: Vector2 = p + d * seg
			var mid: Vector2 = (p + q) / 2.0
			if not _wall_spot(p) or not _wall_spot(q) or not _wall_spot(mid):
				continue
			var p3 := Vector3(p.x, terrain.surface(p), p.y)
			var q3 := Vector3(q.x, terrain.surface(q), q.y)
			var dir: Vector3 = q3 - p3
			var basis: Basis = Basis.looking_at(dir.normalized(), Vector3.UP)
			var size := Vector3(data.wall_width, data.wall_height + 0.4 + float(roll % 7 - 3) * 0.06, dir.length())
			var center: Vector3 = (p3 + q3) / 2.0 + Vector3(0, size.y / 2.0 - 0.4, 0)
			_add_t("stone", Transform3D(basis * Basis.from_scale(size), center), STONE.lerp(Color(0.42, 0.38, 0.32), float(roll % 10) / 10.0), data.tree_range)
			_solid(Transform3D(basis, center), size)
			counts["muro"] = int(counts.get("muro", 0)) + 1
			planted.append(mid)


## Sitio para un tramo de muro: campo (fuera de barrios, recintos y la base), lejos de cualquier
## calzada y de la vía.
func _wall_spot(p: Vector2) -> bool:
	return map.on_land(p) and map.district_at(p) == "" and not map.in_zone(p) and not World.in_base(Vector3(p.x, 0, p.y)) \
		and map.road_clearance(p) > data.wall_offset - 1.0 and map.rail_clearance(p) > 3.0


## Rocas por la orilla de la isla, unas en tierra y otras asomando del agua; en las calas, más.
func _coast_rocks() -> void:
	var coves: Array[Vector2] = []
	for id: String in data.cove_ids:
		coves.append(map.poi(id))
	var coast: PackedVector2Array = map.island
	for e: int in coast.size():
		var a: Vector2 = coast[e]
		var b: Vector2 = coast[(e + 1) % coast.size()]
		var length: float = a.distance_to(b)
		if length < 0.1:
			continue
		var d: Vector2 = (b - a) / length
		var t: float = 0.0
		var k: int = 0
		while t < length:
			var p: Vector2 = a + d * t
			t += data.rock_step
			k += 1
			var cove: bool = false
			for c: Vector2 in coves:
				cove = cove or p.distance_to(c) < data.cove_radius
			var roll: int = hash_int(e * 92821 + k * 613)
			if roll % 100 >= (data.cove_fill if cove else data.rock_fill):
				continue
			# hacia dentro o hacia fuera de la orilla, según el número
			var n: Vector2 = d.orthogonal()
			if not map.on_land(p + n * 6.0):
				n = -n
			var into: float = float((roll / 100) % 140) / 10.0 - 5.0  # de 5 m en el agua a 9 m en tierra
			var q: Vector2 = p + n * into
			if map.district_at(q) != "" or map.road_clearance(q) < 6.0 or map.rail_clearance(q) < 4.0 or _in_beach(q):
				continue
			var size: float = (2.0 + float((roll / 14000) % 40) / 10.0) * (data.cove_scale if cove else 1.0)
			var ground: float = terrain.surface(q) if map.on_land(q) else -1.6
			var basis := Basis.from_euler(Vector3(float(roll % 7) * 0.2, float(roll % 13) * 0.5, float(roll % 5) * 0.2))
			var scale := Vector3(size * 1.3, size * 0.8, size)
			var center := Vector3(q.x, ground + size * 0.15, q.y)
			_add_t("rock", Transform3D(basis * Basis.from_scale(scale), center), ROCK.lerp(Color(0.42, 0.4, 0.37), float(roll % 10) / 10.0), data.tree_range)
			_solid(Transform3D(basis, center), scale * 0.8)
			counts["roca"] = int(counts.get("roca", 0)) + 1


func _in_beach(p: Vector2) -> bool:
	for b: PackedVector2Array in map.beaches:
		if Geometry2D.is_point_in_polygon(p, b):
			return true
	return false


func _solid(t: Transform3D, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = t
	_body.add_child(cs)


func _inside(p: Vector2, corner: Vector2) -> bool:
	var q: Vector2 = p - corner
	return q.x > 4.0 and q.y > 4.0 and q.x < data.parcel - 4.0 and q.y < data.parcel - 4.0


func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, terrain.surface(p) - 0.3, p.y)


func _pine(p: Vector2, roll: int) -> void:
	var at: Vector3 = _ground(p)
	var s: float = 0.8 + float(roll % 50) / 100.0
	var crown: Color = PINE.lerp(Color(0.24, 0.36, 0.17), float((roll / 7) % 10) / 10.0)
	if (roll / 13) % 100 < 65:  # pino piñonero: tronco alto y copa ancha y plana
		var h: float = 7.0 * s
		_add("trunk", at + Vector3(0, h / 2.0, 0), Vector3(0.5, h, 0.5) * Vector3(s, 1, s), TRUNK, data.tree_range)
		_add("ball", at + Vector3(0, h + 0.8, 0), Vector3(7.5 * s, 2.8 * s, 7.5 * s), crown, data.tree_range)
		counts["pino"] = int(counts.get("pino", 0)) + 1
	else:  # pino de copa en cono
		_add("trunk", at + Vector3(0, 1.5 * s, 0), Vector3(0.45 * s, 3.0 * s, 0.45 * s), TRUNK, data.tree_range)
		_add("cone", at + Vector3(0, 6.0 * s, 0), Vector3(4.6 * s, 8.0 * s, 4.6 * s), crown.darkened(0.15), data.tree_range)
		counts["pino_cono"] = int(counts.get("pino_cono", 0)) + 1
	planted.append(p)


func _meadow_tree(p: Vector2, roll: int) -> void:
	var at: Vector3 = _ground(p)
	var s: float = 0.8 + float(roll % 100) / 100.0
	_add("trunk", at + Vector3(0, 1.5 * s, 0), Vector3(0.6 * s, 3.0 * s, 0.6 * s), TRUNK, data.tree_range)
	_add("ball", at + Vector3(0, 4.6 * s, 0), Vector3(4.8, 4.2, 4.8) * s, MEADOW_TREE.lerp(Color(0.32, 0.46, 0.16), float((roll / 7) % 10) / 10.0), data.tree_range)
	counts["arbol"] = int(counts.get("arbol", 0)) + 1
	planted.append(p)


func _olive(p: Vector2, roll: int) -> void:
	var at: Vector3 = _ground(p)
	var s: float = 0.85 + float(roll % 30) / 100.0
	_add("trunk", at + Vector3(0, 0.9 * s, 0), Vector3(0.55, 1.8, 0.55) * s, Color(0.36, 0.32, 0.26), data.tree_range)
	_add("ball", at + Vector3(0, 2.7 * s, 0), Vector3(4.4, 2.6, 4.4) * s, OLIVE.lerp(Color(0.5, 0.55, 0.42), float((roll / 7) % 10) / 10.0), data.tree_range)
	counts["olivo"] = int(counts.get("olivo", 0)) + 1
	planted.append(p)


func _reeds(p: Vector2, roll: int) -> void:
	for k: int in 4:
		var r: int = hash_int(roll + k * 7919)
		var off := Vector2(float(r % 240) / 100.0 - 1.2, float((r / 240) % 240) / 100.0 - 1.2)
		var h: float = 2.4 + float((r / 57600) % 120) / 100.0
		var at: Vector3 = _ground(p + off)
		_add("reed", at + Vector3(0, h / 2.0, 0), Vector3(0.9, h, 0.9), REED.lerp(Color(0.45, 0.52, 0.28), float(k) / 3.0), data.low_range)
	counts["cana"] = int(counts.get("cana", 0)) + 1
	planted.append(p)


## Tramo de fila de viña de `a` a `b`, apoyado en el terreno en sus dos extremos.
func _vine(a: Vector2, b: Vector2) -> void:
	var a3 := Vector3(a.x, terrain.surface(a) + 0.45, a.y)
	var b3 := Vector3(b.x, terrain.surface(b) + 0.45, b.y)
	var dir: Vector3 = b3 - a3
	var basis: Basis = Basis.looking_at(dir.normalized(), Vector3.UP) * Basis.from_scale(Vector3(0.7, 1.0, dir.length()))
	_add_t("vine", Transform3D(basis, (a3 + b3) / 2.0), VINE, data.low_range)
	counts["vina"] = int(counts.get("vina", 0)) + 1
	planted.append((a + b) / 2.0)


func _add(shape: String, center: Vector3, size: Vector3, color: Color, range_end: float) -> void:
	_add_t(shape, Transform3D(Basis.from_scale(size), center), color, range_end)


func _add_t(shape: String, t: Transform3D, color: Color, range_end: float) -> void:
	var key: String = "%s|%d|%d" % [shape, floori(t.origin.x / data.chunk), floori(t.origin.z / data.chunk)]
	if not _parts.has(key):
		_parts[key] = {"shape": shape, "range": range_end, "t": [], "c": []}
	(_parts[key]["t"] as Array).append(t)
	(_parts[key]["c"] as Array).append(color)


func _flush() -> void:
	var meshes: Dictionary = {"trunk": _cyl(0.5, 0.5, 6), "ball": _ball(), "cone": _cyl(0.0, 0.5, 7), "reed": _cyl(0.03, 0.5, 5),
		"vine": BoxMesh.new(), "stone": BoxMesh.new(), "rock": _rock()}
	for key: String in _parts:
		var entry: Dictionary = _parts[key]
		var ts: Array = entry["t"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[entry["shape"]] as Mesh
		mm.instance_count = ts.size()
		for k: int in ts.size():
			mm.set_instance_transform(k, ts[k] as Transform3D)
			mm.set_instance_color(k, (entry["c"] as Array)[k] as Color)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Country_" + key.replace("|", "_")
		mmi.multimesh = mm
		mmi.material_override = _mat
		mmi.visibility_range_end = float(entry["range"])
		mmi.visibility_range_end_margin = 100.0
		if entry["shape"] in ["reed", "vine"]:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)


static func _cyl(top: float, bottom: float, segments: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = 1.0
	c.radial_segments = segments
	c.rings = 1
	return c


## Roca: una esfera de pocas caras (se ve facetada); cada una se deforma y se gira distinto.
static func _rock() -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 6
	s.rings = 3
	return s


static func _ball() -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 8
	s.rings = 4
	return s
