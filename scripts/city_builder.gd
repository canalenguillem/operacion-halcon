class_name CityBuilder
extends RefCounted
## Construye en 3D la isla descrita por `CityMap`: relieve (`Terrain`), islotes, mar, calles con
## aceras, cruces, pasos de cebra y marcas, puentes, suelo de cada barrio y aeropuerto.
## Todo lo plano va en una malla con colores por vértice y se apoya en el relieve.

## Altura del agua y del fondo (el mar y el río).
const WATER_Y: float = -1.0
const GROUND_LAYER: Shader = preload("res://shaders/ground_layer.gdshader")
const FLOOR_Y: float = -2.2
## Alturas de cada capa plana (de abajo arriba) para que no se peleen en pantalla.
const Y_SIDEWALK: float = 0.05
const Y_ROAD: float = 0.08
const Y_MARK: float = 0.10
## Metros que el tablero del puente se alarga sobre cada orilla: más de una celda del terreno, para
## que empiece donde el suelo ya está a la altura de la calzada (si no, su canto hace de pared).
const BRIDGE_PAD: float = 14.0

const ASPHALT: Color = Color(0.11, 0.11, 0.12)
const SIDEWALK_COLOR: Color = Color(0.47, 0.46, 0.44)
const MARK: Color = Color(0.92, 0.92, 0.88)
## Mediana de las autovías, isletas de las rotondas y suelo de las plazas.
const MEDIAN: Color = Color(0.55, 0.54, 0.5)
const ISLAND_GRASS: Color = Color(0.3, 0.5, 0.22)
const PLAZA_STONE: Color = Color(0.72, 0.66, 0.56)
## Media calzada de una calle y de una avenida (las rotondas son avenidas; las plazas, calles).
const ROAD_HALF_CALLE: float = 5.5
const ROAD_HALF_AVENIDA: float = 9.0
const DISTRICT_GROUND: Dictionary = {
	"casco_antiguo": Color(0.6, 0.53, 0.45),
	"bloques": Color(0.52, 0.52, 0.5),
	"ensanche": Color(0.55, 0.53, 0.5),
	"rascacielos": Color(0.5, 0.52, 0.56),
	"ocio": Color(0.56, 0.52, 0.53),
	"zona_roja": Color(0.5, 0.45, 0.45),
	"chabolas": Color(0.44, 0.39, 0.33),
	"naves": Color(0.45, 0.45, 0.43),
	"muelles": Color(0.42, 0.43, 0.45),
}
const ZONE_GROUND: Dictionary = {
	"parque": Color(0.26, 0.48, 0.2),
	"golf": Color(0.3, 0.56, 0.22),
	"estadio": Color(0.28, 0.5, 0.22),
	"cementerio": Color(0.36, 0.42, 0.3),
}

var map: CityMap
var parent: Node3D
var terrain: Terrain
var _flat: SurfaceTool
## Las capas que se dibujan son de la calle `_road`: en sus tableros y túneles van a la altura de
## su calzada; en el resto, apoyadas en el relieve.
var _on_road: bool = false
## Tramos de cada calle que van sobre un tablero (puentes y pasos elevados): ahí las capas van a la
## altura de su calzada. Calle → [[desde, hasta, margen], ...].
var _decks: Dictionary = {}
## Calle que se está dibujando (para la altura del tablero de los puentes).
var _road: int = -1
var _river: PackedVector2Array
## Extremos de los tableros (puentes y pasos elevados): [punto, cara de arriba (y), hacia fuera, ancho].
var _deck_ends: Array = []
## Caras con colisión de la calzada que se dibuja por encima del relieve (ver `_solid`).
var _road_faces := PackedVector3Array()


func _init(m: CityMap, t: Terrain, p: Node3D) -> void:
	map = m
	terrain = t
	parent = p


func build(ground_material: Material) -> void:
	_river = map.river_polygon()
	parent.add_child(terrain.make_node())
	_build_land(ground_material)
	_build_water()
	_flat = SurfaceTool.new()
	_flat.begin(Mesh.PRIMITIVE_TRIANGLES)
	_collect_decks()
	_build_roads()
	_build_roundabouts()
	_build_airport()
	var mat: ShaderMaterial = Build.ground_mat(GROUND_LAYER)  # pegadas al suelo sin que el relieve asome entre sus puntos
	var mi := MeshInstance3D.new()
	mi.name = "CityFlat"
	mi.mesh = _flat.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	_build_bridges()
	_build_overpasses()
	_build_deck_ramps()
	_build_tunnels()
	_build_road_body()


# ---------------------------------------------------------------- suelo y agua

## Trozos de tierra que no cubre `Terrain`: los islotes (llanos, con su borde y colisión).
func land_pieces() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for i: Dictionary in map.islets:
		out.append(circle(i["center"] as Vector2, float(i["radius"]), 40))
	return out


static func circle(c: Vector2, r: float, segments: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in segments:
		var a: float = TAU * i / segments
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out


func _build_land(ground_material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var cliff := SurfaceTool.new()
	cliff.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece: PackedVector2Array in land_pieces():
		var tris: PackedInt32Array = Geometry2D.triangulate_polygon(piece)
		for idx: int in tris:
			var p: Vector2 = piece[idx]
			var v := Vector3(p.x, 0.0, p.y)
			st.set_normal(Vector3.UP)
			st.set_uv(p / 200.0)
			st.add_vertex(v)
			faces.append(v)
		# borde: acantilado bajo hasta el fondo
		for i: int in piece.size():
			var a: Vector2 = piece[i]
			var b: Vector2 = piece[(i + 1) % piece.size()]
			var quad: Array[Vector3] = [Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(b.x, FLOOR_Y, b.y), Vector3(a.x, FLOOR_Y, a.y)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				cliff.set_color(Color(0.55, 0.5, 0.4))
				cliff.add_vertex(quad[k])
				faces.append(quad[k])
	cliff.generate_normals()
	var top := MeshInstance3D.new()
	top.name = "Land"
	top.mesh = st.commit()
	top.material_override = ground_material
	parent.add_child(top)
	var cm := StandardMaterial3D.new()
	cm.vertex_color_use_as_albedo = true
	cm.vertex_color_is_srgb = true
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var sides := MeshInstance3D.new()
	sides.name = "Shore"
	sides.mesh = cliff.commit()
	sides.material_override = cm
	parent.add_child(sides)
	var body := StaticBody3D.new()
	body.name = "LandBody"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	Build.collider(body, shape)
	parent.add_child(body)
	# fondo del mar (también bajo el relieve)
	var floor_body := StaticBody3D.new()
	floor_body.position.y = FLOOR_Y
	Build.collider(floor_body, WorldBoundaryShape3D.new())
	parent.add_child(floor_body)


func _build_water() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.13, 0.33, 0.45)
	m.roughness = 0.08
	m.metallic = 0.25
	var pm := PlaneMesh.new()
	pm.size = Vector2(60000, 60000)
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = pm
	mi.material_override = m
	mi.position.y = WATER_Y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	for lake: Dictionary in map.lakes:
		_build_lake(lake, m)


## Embalse: lámina de agua a su nivel y la presa de hormigón sobre el cañón del río.
func _build_lake(lake: Dictionary, water: Material) -> void:
	var poly: PackedVector2Array = lake["poly"] as PackedVector2Array
	var level: float = float(lake["level"])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for idx: int in Geometry2D.triangulate_polygon(poly):
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(poly[idx].x, level, poly[idx].y))
	var mi := MeshInstance3D.new()
	mi.name = "Lake_" + str(lake["id"])
	mi.mesh = st.commit()
	mi.material_override = water
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var dam: PackedVector2Array = lake["dam"] as PackedVector2Array
	if dam.size() < 2:
		return
	var d: Vector2 = dam[1] - dam[0]
	var mid: Vector2 = (dam[0] + dam[1]) / 2.0
	var top: float = level + 3.0
	var concrete := Color(0.68, 0.67, 0.63)
	Build.box(parent, Vector3(14.0, top - FLOOR_Y, d.length()), Vector3(mid.x, (top + FLOOR_Y) / 2.0, mid.y), concrete, true, Vector3(0, atan2(d.x, d.y), 0))
	Build.box(parent, Vector3(15.0, 1.2, d.length() + 2.0), Vector3(mid.x, top + 0.6, mid.y), concrete.darkened(0.15), false, Vector3(0, atan2(d.x, d.y), 0))


# ---------------------------------------------------------------- capas planas

func _poly(poly: PackedVector2Array, y: float, color: Color) -> void:
	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(poly)
	for idx: int in tris:
		var p: Vector2 = poly[idx]
		_flat.set_color(color)
		_flat.set_normal(Vector3.UP)
		_flat.add_vertex(Vector3(p.x, _y(p, y), p.y))


## Rellena el polígono solo donde hay tierra de la isla (fuera del río y del mar).
func _poly_on_land(poly: PackedVector2Array, y: float, color: Color) -> void:
	for a: PackedVector2Array in Geometry2D.intersect_polygons(poly, map.island):
		for b: PackedVector2Array in Geometry2D.clip_polygons(a, _river):
			_poly(b, y, color)


## Altura de una capa plana en `p`: apoyada en el relieve más su desplazamiento. Las calles van
## pegadas al suelo (el terreno ya está explanado a su altura, ver `Terrain.build`), así que
## lo que se ve es lo que se pisa: la colisión es la del relieve. Solo los tableros (puentes y pasos
## elevados) y los túneles van a la altura de su calzada.
func _y(p: Vector2, offset: float) -> float:
	if _on_road and (map.road_tunnel[_road] != 0 or _on_deck(p)):
		return map.road_y(_road, p) + offset
	return terrain.surface(p) + offset


## ¿Cae `p` sobre el tablero de un puente o paso elevado de la calle que se está dibujando? El margen
## se cuenta a lo largo de la calle; de lado vale todo el ancho con la acera (si no, el borde de una
## autovía ancha caía al suelo rebajado de debajo y hacía una cortina sin colisión: una pared falsa).
func _on_deck(p: Vector2) -> bool:
	var side: float = map.width(_road) / 2.0 + map.sidewalk + 1.0
	for w: Array in (_decks.get(_road, []) as Array):
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		var len: float = a.distance_to(b)
		if len < 0.01:
			continue
		var dir: Vector2 = (b - a) / len
		var t: float = (p - a).dot(dir)
		var along: float = maxf(0.0, maxf(-t, t - len))
		if along < float(w[2]) and absf((p - a).cross(dir)) < side:
			return true
	return false


## Los tramos sobre tablero: los puentes (con 16 m de más por cada lado, donde el terreno aún no ha
## subido a la altura de la calzada) y las ventanas de los pasos elevados (`_overpass_half_span`).
func _collect_decks() -> void:
	_decks.clear()
	for i: int in map.road_count():
		if map.road_bridge[i]:
			for span: PackedVector2Array in bridge_spans(map, map.road_start(i), map.road_end(i), BRIDGE_PAD):
				_add_deck(i, span[0], span[1], 16.0)
	for o: Dictionary in map.overpasses:
		for piece: Array in _road_window(int(o["upper"]), o["at"] as Vector2, _overpass_half_span(o)):
			# y la rampa de entrada (`DECK_RAMP`) y un trozo más (`DRAPE`): ahí el suelo aún baja
			_add_deck(int(piece[0]), piece[1] as Vector2, piece[2] as Vector2, DECK_RAMP + DRAPE)


func _add_deck(i: int, a: Vector2, b: Vector2, margin: float) -> void:
	if not _decks.has(i):
		_decks[i] = []
	(_decks[i] as Array).append([a, b, margin])


## Lado máximo de los trozos en que se parten las capas para seguir el relieve (sus triángulos
## miden 10 m: con trozos de 4 m la capa no se despega ni se mete bajo el suelo).
const DRAPE: float = 4.0


## Si es una calle, `_band` no dibuja los trozos que entran en la calzada de otra calle de sus
## cruces (aceras y marcas: si no, asoman en medio del cruce o cruzan la otra calzada).
var _clip: int = -1


## Calles que pueden pisar a `_clip` en sus cruces: las de sus dos cruces y las de los cruces
## vecinos (en los cruces complejos hay varios nudos a pocos metros).
var _clip_near: PackedInt32Array = PackedInt32Array()


## Media anchura de la calzada más ancha de cada cruce: el radio de su disco de asfalto.
var _node_half: PackedFloat32Array = PackedFloat32Array()


func _set_clip(i: int) -> void:
	_clip = i
	_clip_near.clear()
	if i < 0:
		return
	for node: int in [map.road_a[i], map.road_b[i]]:
		for k: int in _roads_near_node(node):
			if k != i and not _clip_near.has(k):
				_clip_near.append(k)


## Calles de un cruce y de los cruces que están a un tramo.
func _roads_near_node(node: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for j: int in map.edges_at(node):
		for other: int in [map.road_a[j], map.road_b[j]]:
			for k: int in map.edges_at(other):
				if not out.has(k):
					out.append(k)
	return out


## ¿Entra `p` en la calzada de otra calle de los cruces de `_clip` o en el disco de asfalto de uno
## de sus dos cruces? (Solo cerca de sus cruces.)
func _in_other_road(p: Vector2) -> bool:
	if p.distance_to(map.road_start(_clip)) > 60.0 and p.distance_to(map.road_end(_clip)) > 60.0:
		return false
	for node: int in [map.road_a[_clip], map.road_b[_clip]]:
		if p.distance_to(map.nodes[node]) < _node_half[node]:
			return true
	return _in_asphalt(p, _clip_near)


## ¿Cae `p` en la calzada de alguna de las calles `roads`?
func _in_asphalt(p: Vector2, roads: PackedInt32Array) -> bool:
	for j: int in roads:
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, map.road_start(j), map.road_end(j))
		if p.distance_to(q) < map.width(j) / 2.0 - 0.2:
			return true
	return false


## Capa de cada desplazamiento (en el alfa del color): el shader adelanta más las de arriba, así
## el asfalto tapa la acera que pasa por debajo y las marcas tapan el asfalto.
static func _layer(color: Color, y: float) -> Color:
	return Color(color.r, color.g, color.b, clampf(y * 4.0, 0.0, 1.0))


## Triángulo de una capa plana, con la normal de su cara (hacia arriba).
func _tri(p0: Vector3, p1: Vector3, p2: Vector3, color: Color) -> void:
	var nrm: Vector3 = (p1 - p0).cross(p2 - p0)
	nrm = Vector3.UP if nrm.length_squared() < 1e-8 else nrm.normalized()
	if nrm.y < 0.0:
		nrm = -nrm
	if _on_road:
		_solid(p0, p1, p2, nrm, color.a)
	for v: Vector3 in [p0, p1, p2]:
		_flat.set_color(color)
		_flat.set_normal(nrm)
		_flat.add_vertex(v)


## Lo que se ve es lo que se pisa: junto a los tableros la calzada va a su altura y el relieve puede
## quedar hasta 2 m por debajo; sin esto el coche se hunde en el asfalto. Se guardan las caras de
## calzada (y las de acera casi llanas: las empinadas harían de pared) que no tocan el relieve.
func _solid(p0: Vector3, p1: Vector3, p2: Vector3, nrm: Vector3, layer: float) -> void:
	var lift: float = layer / 4.0  # el desplazamiento de la capa (ver `_layer`)
	if lift > Y_ROAD + 0.005 or nrm.y < (SOLID_ROAD if lift > Y_SIDEWALK + 0.005 else SOLID_SIDEWALK):
		return
	var gap: float = 0.0
	for v: Vector3 in [p0, p1, p2]:
		gap = maxf(gap, v.y - lift - terrain.surface(Vector2(v.x, v.z)))
	if gap < 0.03:
		return
	var down := Vector3(0, -lift, 0)
	var flip: bool = (p1 - p0).cross(p2 - p0).y > 0.0  # la cara que choca es la de arriba
	_road_faces.append_array([p0 + down, (p2 if flip else p1) + down, (p1 if flip else p2) + down])


## Inclinación máxima (componente vertical de la normal) de las caras que chocan.
const SOLID_ROAD: float = 0.85
const SOLID_SIDEWALK: float = 0.96


func _build_road_body() -> void:
	if _road_faces.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "RoadBody"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(_road_faces)
	Build.collider(body, shape)
	parent.add_child(body)


## Franja de `a` a `b` entre los desplazamientos laterales `off0` y `off1` (a la derecha de a→b),
## troceada en los dos sentidos para ir apoyada en el relieve.
func _band(a: Vector2, b: Vector2, off0: float, off1: float, y: float, color: Color) -> void:
	var length: float = a.distance_to(b)
	if length < 0.01:
		return
	var n: Vector2 = (b - a).normalized().orthogonal()
	var along: int = maxi(1, ceili(length / DRAPE))
	var across: int = maxi(1, ceili((off1 - off0) / DRAPE))
	color = _layer(color, y)
	var prev: Array[Vector3] = []
	var prev_in: bool = false
	for s: int in along + 1:
		var c: Vector2 = a.lerp(b, float(s) / along)
		var row: Array[Vector3] = []
		for t: int in across + 1:
			var q: Vector2 = c + n * lerpf(off0, off1, float(t) / across)
			row.append(Vector3(q.x, _y(q, y), q.y))
		var inside: bool = _clip >= 0 and _in_other_road(c + n * (off0 + off1) / 2.0)
		if s > 0 and not (inside or prev_in):
			for t: int in across:
				_tri(prev[t], prev[t + 1], row[t + 1], color)
				_tri(prev[t], row[t + 1], row[t], color)
		prev = row
		prev_in = inside


## Banda de `a` a `b` de media anchura `half`, apoyada en el relieve.
func _quad(a: Vector2, b: Vector2, half: float, y: float, color: Color) -> void:
	_band(a, b, -half, half, y, color)


## Disco (o anillo, si `r0` > 0) apoyado en el relieve: anillos cada `DRAPE` metros como mucho.
## Si se dan `skip_roads`, no se dibujan los trozos que caen en la calzada de esas calles.
func _disc(c: Vector2, r: float, y: float, color: Color, r0: float = 0.0, skip_roads: PackedInt32Array = PackedInt32Array()) -> void:
	var seg: int = 24
	var rings: int = maxi(1, ceili((r - r0) / DRAPE))
	color = _layer(color, y)
	var center := Vector3(c.x, _y(c, y), c.y)
	var prev: Array[Vector3] = []
	for k: int in seg:
		if r0 <= 0.0:
			prev.append(center)
		else:
			var q0: Vector2 = c + Vector2.from_angle(TAU * k / seg) * r0
			prev.append(Vector3(q0.x, _y(q0, y), q0.y))
	for ring: int in range(1, rings + 1):
		var rr: float = lerpf(r0, r, float(ring) / rings)
		var row: Array[Vector3] = []
		for k: int in seg:
			var q: Vector2 = c + Vector2.from_angle(TAU * k / seg) * rr
			row.append(Vector3(q.x, _y(q, y), q.y))
		for k: int in seg:
			var k2: int = (k + 1) % seg
			if not skip_roads.is_empty():
				var mid: Vector3 = (prev[k] + prev[k2] + row[k] + row[k2]) / 4.0
				if _in_asphalt(Vector2(mid.x, mid.z), skip_roads):
					continue
			if ring == 1 and r0 <= 0.0:
				_tri(center, row[k], row[k2], color)
			else:
				_tri(prev[k], row[k], row[k2], color)
				_tri(prev[k], row[k2], prev[k2], color)
		prev = row


func _build_roads() -> void:
	var degree: PackedInt32Array = PackedInt32Array()
	degree.resize(map.nodes.size())
	var node_half: PackedFloat32Array = PackedFloat32Array()
	node_half.resize(map.nodes.size())
	for i: int in map.road_count():
		for n: int in [map.road_a[i], map.road_b[i]]:
			degree[n] += 1
			node_half[n] = maxf(node_half[n], map.width(i) / 2.0)
	_node_half = node_half
	_on_road = true
	for i: int in map.road_count():
		var a: Vector2 = map.road_start(i)
		var b: Vector2 = map.road_end(i)
		var half: float = map.width(i) / 2.0
		_road = i
		# las aceras, a los lados (bajo la calzada no hacen falta)
		_set_clip(i)
		_band(a, b, half - 0.2, half + map.sidewalk, Y_SIDEWALK, SIDEWALK_COLOR)
		_band(a, b, -half - map.sidewalk, -half + 0.2, Y_SIDEWALK, SIDEWALK_COLOR)
		_clip = -1
		_quad(a, b, half, Y_ROAD, ASPHALT)
		_clip = i
		_markings(i, a, b, half, node_half[map.road_a[i]], node_half[map.road_b[i]], degree[map.road_a[i]], degree[map.road_b[i]])
		_set_clip(-1)
	for n: int in map.nodes.size():
		# también donde la calle solo se quiebra: tapa la cuña que dejan las dos bandas por fuera
		if degree[n] > 0:
			# el cruce, apoyado en el suelo (o en el túnel): un disco de asfalto y, alrededor, la acera
			# de las esquinas (sin los trozos que caen en la calzada de las calles que llegan)
			_road = map.edges_at(n)[0]
			# junto a un tablero (puente o paso elevado), a la altura del tablero
			for e: int in map.edges_at(n):
				_road = e
				if _on_deck(map.nodes[n]):
					break
				_road = map.edges_at(n)[0]
			_disc(map.nodes[n], node_half[n], Y_ROAD, ASPHALT)
			_disc(map.nodes[n], node_half[n] + map.sidewalk, Y_SIDEWALK, SIDEWALK_COLOR, node_half[n], _roads_near_node(n))
	_on_road = false


## Barrios con pasos de cebra.
const CROSSWALK_DISTRICTS: Array[String] = ["casco", "ensanche", "ribera", "sanroque", "levante", "puerto", "farol", "sanlazaro", "fundicion", "villalba", "morena", "santamarta"]
## Largo de un paso de cebra (a lo largo de la calle) y hueco hasta la esquina de la acera.
const CROSSWALK_LENGTH: float = 3.0
const CROSSWALK_GAP: float = 1.0
## Más lejos del cruce que esto (cruces en ángulo muy cerrado) el paso no se entendería: no se pinta.
const CROSSWALK_MAX_SETBACK: float = 22.0


## ¿Lleva paso de cebra la calle `i` a la salida del cruce `node`? Todos los brazos de calle o
## avenida de un cruce de tres o más calles (sin contar callejones) lo llevan, salvo que no quepa
## (`setback`: dónde empieza; `room`: metros libres entre los dos cruces de la calle).
func has_crosswalk(i: int, node: int, setback: float, room: float) -> bool:
	if not map.road_type[i] in ["calle", "avenida"]:
		return false
	if not map.district_at(map.nodes[node]) in CROSSWALK_DISTRICTS:
		return false
	var city_arms: int = 0  # los callejones no cuentan: un callejón que asoma no hace un cruce
	for j: int in map.edges_at(node):
		if map.road_type[j] in ["calle", "avenida", "autovia"]:
			city_arms += 1
	if city_arms < 3:
		return false
	return setback <= CROSSWALK_MAX_SETBACK and room >= 2.0 * (CROSSWALK_GAP + CROSSWALK_LENGTH)


## Línea central discontinua y pasos de cebra a la salida de los cruces. Todo empieza donde la
## calzada deja de pisar las otras calles del cruce (`CityMap.junction_setback`).
func _markings(i: int, a: Vector2, b: Vector2, half: float, _ra: float, _rb: float, _da: int, _db: int) -> void:
	var kind: String = map.road_type[i]
	var length: float = a.distance_to(b)
	var d: Vector2 = (b - a) / length
	var sa: float = map.junction_setback(map.road_a[i], i)
	var sb: float = map.junction_setback(map.road_b[i], i)
	var room: float = length - sa - sb
	var cw_a: bool = has_crosswalk(i, map.road_a[i], sa, room)
	var cw_b: bool = has_crosswalk(i, map.road_b[i], sb, room)
	# la línea central empieza tras el paso de cebra (o a 2 m del cruce si no hay)
	var start: float = sa + (CROSSWALK_GAP + CROSSWALK_LENGTH + 1.0 if cw_a else 2.0)
	var end: float = length - sb - (CROSSWALK_GAP + CROSSWALK_LENGTH + 1.0 if cw_b else 2.0)
	# carriles según el tipo de vía: calle, un carril por sentido (línea discontinua); avenida, dos por
	# sentido con línea continua doble en el centro; autovía, dos por sentido con mediana y arcenes
	var across: Vector2 = d.orthogonal()
	if kind == "calle" and end - start >= 6.0:
		_dashes(a, d, start, end, Vector2.ZERO, 3.0)
	elif kind in ["avenida", "carretera"] and end - start >= 6.0:
		if kind == "carretera":
			_dashes(a, d, start, end, Vector2.ZERO, 4.5)
		else:
			for s: float in [-1.0, 1.0]:
				_quad(a + d * start + across * s * 0.25, a + d * end + across * s * 0.25, 0.1, Y_MARK, MARK)
				_dashes(a, d, start, end, across * s * half / 2.0, 4.5)
	elif kind == "autovia" and end - start >= 6.0:
		_quad(a + d * start, a + d * end, 0.7, Y_MARK, MEDIAN)
		for s: float in [-1.0, 1.0]:
			_dashes(a, d, start, end, across * s * half / 2.0, 4.5)
			_quad(a + d * start + across * s * (half - 0.6), a + d * end + across * s * (half - 0.6), 0.1, Y_MARK, MARK)
			_quad(a + d * start + across * s * 1.0, a + d * end + across * s * 1.0, 0.1, Y_MARK, MARK)
	var nrm: Vector2 = d.orthogonal()
	for side: int in [0, 1]:
		if not (cw_a if side == 0 else cw_b):
			continue
		var base: float = (sa + CROSSWALK_GAP) if side == 0 else (length - sb - CROSSWALK_GAP - CROSSWALK_LENGTH)
		var stripe: float = -half + 0.8
		while stripe < half - 0.8:
			var c: Vector2 = a + d * base + nrm * stripe
			_quad(c, c + d * CROSSWALK_LENGTH, 0.3, Y_MARK, MARK)
			stripe += 1.4


## Línea discontinua a lo largo de la calle, desplazada `off` del eje.
func _dashes(a: Vector2, d: Vector2, start: float, end: float, off: Vector2, dash: float) -> void:
	var t: float = start
	while t + dash < end:
		_quad(a + d * t + off, a + d * (t + dash) + off, 0.12, Y_MARK, MARK)
		t += dash * 2.5


## Isletas de las rotondas (césped con bordillo) y plazas de los pueblos (empedrado con fuente).
func _build_roundabouts() -> void:
	for rb: Dictionary in map.roundabouts:
		var c: Vector2 = rb["center"]
		var plaza: bool = rb["plaza"]
		var inner: float = float(rb["radius"]) - (ROAD_HALF_CALLE if plaza else ROAD_HALF_AVENIDA) - 0.6
		if inner < 3.0:
			continue
		var y: float = map.roundabout_y(rb)
		if is_nan(y):
			continue
		_disc(c, inner, Y_SIDEWALK + 0.12, SIDEWALK_COLOR)
		_disc(c, inner - 1.0, Y_SIDEWALK + 0.14, PLAZA_STONE if plaza else ISLAND_GRASS)
		y = terrain.surface(c)
		if plaza:
			Build.cyl(parent, 3.2, 0.7, Vector3(c.x, y + 0.35, c.y), Color(0.75, 0.73, 0.68))
			Build.cyl(parent, 2.7, 0.2, Vector3(c.x, y + 0.72, c.y), Color(0.3, 0.55, 0.7))
			Build.cyl(parent, 0.35, 2.4, Vector3(c.x, y + 1.6, c.y), Color(0.75, 0.73, 0.68))
		else:
			Build.cyl(parent, 1.2, 3.0, Vector3(c.x, y + 1.5, c.y), Color(0.62, 0.6, 0.56))


# ---------------------------------------------------------------- puentes

## Tablero y barandillas solo sobre el agua (más `BRIDGE_PAD` por cada orilla): si cubrieran
## el tramo entero, las barandillas cortarían las calles que llegan al puente.
func _build_bridges() -> void:
	for i: int in map.road_count():
		if not map.road_bridge[i]:
			continue
		var a: Vector2 = map.road_start(i)
		var b: Vector2 = map.road_end(i)
		var w: float = map.width(i) + map.sidewalk * 2.0
		for span: PackedVector2Array in bridge_spans(map, a, b, BRIDGE_PAD):
			_deck(i, span[0], span[1], w)
		for span: PackedVector2Array in bridge_spans(map, a, b, 0.0):
			_railings(i, span[0], span[1], w)
	_build_bridge_styles()


## Estilo de cada puente de la ría (por la calle que lo cruza): el Puente Nuevo es atirantado, el de
## Hierro de celosía, el Viejo de piedra con pilas y el de la Bocana colgante.
const BRIDGE_STYLES: Dictionary = {"a7": "atirantado", "puente_hierro": "hierro", "puente_viejo": "piedra", "ap0": "colgante"}
const STEEL: Color = Color(0.42, 0.45, 0.48)
const BRIDGE_RED: Color = Color(0.68, 0.2, 0.15)
const STONE: Color = Color(0.66, 0.6, 0.5)


func _build_bridge_styles() -> void:
	var groups: Dictionary = {}  # estilo → [[calle, desde, hasta], ...] de los tramos sobre la ría
	for i: int in map.road_count():
		if not map.road_bridge[i] or not BRIDGE_STYLES.has(map.road_district[i]):
			continue
		for span: PackedVector2Array in bridge_spans(map, map.road_start(i), map.road_end(i), 0.0):
			if span[0].distance_to(span[1]) < 1.0:
				continue
			var style: String = BRIDGE_STYLES[map.road_district[i]]
			if not groups.has(style):
				groups[style] = []
			(groups[style] as Array).append([i, span[0], span[1]])
	for style: String in groups:
		var pieces: Array = groups[style]
		# los dos extremos del puente: los puntos más alejados entre sí
		var pts: Array[Vector2] = []
		for pc: Array in pieces:
			pts.append(pc[1] as Vector2)
			pts.append(pc[2] as Vector2)
		var a: Vector2 = pts[0]
		var b: Vector2 = pts[0]
		for q: Vector2 in pts:
			if q.distance_to(pts[0]) > b.distance_to(pts[0]):
				b = q
		for q: Vector2 in pts:
			if q.distance_to(b) > a.distance_to(b):
				a = q
		var road: int = int((pieces[0] as Array)[0])
		var w: float = map.width(road) + map.sidewalk * 2.0
		match style:
			"atirantado":
				_cable_stayed(road, a, b, w)
			"colgante":
				_suspension(road, a, b, w)
			"hierro":
				_truss(road, a, b, w)
			"piedra":
				_stone(road, a, b, w)


## Altura de la calzada del puente en `p` (el tramo de puente más cercano).
func _bridge_y(p: Vector2) -> float:
	var near: Array = map.closest_road(p, 40.0)
	return map.road_y(int(near[0]), near[1] as Vector2) if not near.is_empty() else 2.0


## Viga de `p` a `q` (en 3D) de grosor `t`.
func _beam(p: Vector3, q: Vector3, t: float, color: Color) -> void:
	var d: Vector3 = q - p
	var l: float = d.length()
	if l < 0.1:
		return
	var rot := Vector3(-asin(clampf(d.y / l, -1.0, 1.0)), atan2(d.x, d.z), 0)
	Build.box(parent, Vector3(t, t, l), (p + q) / 2.0, color, false, rot)


func _cable_stayed(_road: int, a: Vector2, b: Vector2, w: float) -> void:
	# pilono en H: una pata a cada lado, por fuera del tablero (en la mediana no cabe), unidas arriba
	var mid: Vector2 = (a + b) / 2.0
	var dir: Vector2 = (b - a).normalized()
	var nrm: Vector2 = dir.orthogonal()
	var y: float = _bridge_y(mid)
	var yaw: float = atan2(dir.x, dir.y)
	var white := Color(0.85, 0.85, 0.82)
	var half: float = a.distance_to(b) / 2.0
	for side: float in [-1.0, 1.0]:
		var leg: Vector2 = mid + nrm * side * (w / 2.0 + 1.6)
		Build.box(parent, Vector3(2.2, 56.0, 3.5), Vector3(leg.x, y + 20.0, leg.y), white, true, Vector3(0, yaw, 0))
		var top := Vector3(leg.x, y + 46.0, leg.y)
		for k: int in range(1, 6):
			for sgn: float in [-1.0, 1.0]:
				var at: Vector2 = mid + dir * sgn * half * 0.9 * k / 5.0
				var foot: Vector2 = at + nrm * side * (w / 2.0 - 0.2)
				_beam(top - Vector3(0, 6.0 - k, 0), Vector3(foot.x, _bridge_y(at) + 0.8, foot.y), 0.18, Color(0.92, 0.92, 0.9))
	var l: Vector2 = mid + nrm * (w / 2.0 + 1.6)
	var r: Vector2 = mid - nrm * (w / 2.0 + 1.6)
	_beam(Vector3(l.x, y + 47.0, l.y), Vector3(r.x, y + 47.0, r.y), 2.0, white)


func _suspension(_road: int, a: Vector2, b: Vector2, w: float) -> void:
	var dir: Vector2 = (b - a).normalized()
	var nrm: Vector2 = dir.orthogonal()
	var l: float = a.distance_to(b)
	var towers: Array[Vector2] = [a + dir * l * 0.18, b - dir * l * 0.18]
	var h: float = 42.0
	for t: Vector2 in towers:
		var y: float = _bridge_y(t)
		for side: float in [-1.0, 1.0]:
			var leg: Vector2 = t + nrm * side * (w / 2.0 + 1.2)
			Build.box(parent, Vector3(2.2, h + 8.0, 2.2), Vector3(leg.x, y + h / 2.0 - 4.0, leg.y), BRIDGE_RED, true)
		_beam(Vector3(t.x, y + h - 2.0, t.y) + Vector3(nrm.x, 0, nrm.y) * (w / 2.0 + 1.2), Vector3(t.x, y + h - 2.0, t.y) - Vector3(nrm.x, 0, nrm.y) * (w / 2.0 + 1.2), 1.6, BRIDGE_RED)
		_beam(Vector3(t.x, y + 10.0, t.y) + Vector3(nrm.x, 0, nrm.y) * (w / 2.0 + 1.2), Vector3(t.x, y + 10.0, t.y) - Vector3(nrm.x, 0, nrm.y) * (w / 2.0 + 1.2), 1.2, BRIDGE_RED)
	# cables principales: de anclaje a torre, colgando entre las torres, y péndolas
	for side: float in [-1.0, 1.0]:
		var off := Vector3(nrm.x, 0, nrm.y) * side * (w / 2.0 + 1.2)
		var prev: Vector3 = Vector3(a.x, _bridge_y(a) + 1.0, a.y) + off
		var n: int = 16
		for k: int in range(1, n + 1):
			var t: float = float(k) / n
			var p: Vector2 = a.lerp(b, t)
			var y: float = _bridge_y(p)
			var cable: float
			if t <= 0.18:
				cable = lerpf(1.0, h - 1.0, t / 0.18)
			elif t >= 0.82:
				cable = lerpf(h - 1.0, 1.0, (t - 0.82) / 0.18)
			else:
				var u: float = (t - 0.5) / 0.32
				cable = 4.0 + (h - 5.0) * u * u
			var cur: Vector3 = Vector3(p.x, y + cable, p.y) + off
			_beam(prev, cur, 0.5, BRIDGE_RED)
			if t > 0.2 and t < 0.8:
				_beam(Vector3(p.x, y + 0.8, p.y) + off, cur, 0.12, BRIDGE_RED)
			prev = cur


func _truss(_road: int, a: Vector2, b: Vector2, w: float) -> void:
	var dir: Vector2 = (b - a).normalized()
	var nrm: Vector2 = dir.orthogonal()
	var l: float = a.distance_to(b)
	var bays: int = maxi(2, int(l / 12.0))
	for side: float in [-1.0, 1.0]:
		var off := Vector3(nrm.x, 0, nrm.y) * side * (w / 2.0 + 0.3)
		for k: int in bays:
			var p0: Vector2 = a.lerp(b, float(k) / bays)
			var p1: Vector2 = a.lerp(b, float(k + 1) / bays)
			var lo0 := Vector3(p0.x, _bridge_y(p0) + 0.5, p0.y) + off
			var lo1 := Vector3(p1.x, _bridge_y(p1) + 0.5, p1.y) + off
			var hi0: Vector3 = lo0 + Vector3(0, 8.0, 0)
			var hi1: Vector3 = lo1 + Vector3(0, 8.0, 0)
			_beam(hi0, hi1, 0.6, STEEL)  # cordón de arriba
			_beam(lo0, hi0, 0.45, STEEL)  # montante
			_beam(lo0 if k % 2 == 0 else hi0, hi1 if k % 2 == 0 else lo1, 0.4, STEEL)  # diagonal
		var end: Vector2 = b
		_beam(Vector3(end.x, _bridge_y(end) + 0.5, end.y) + off, Vector3(end.x, _bridge_y(end) + 8.5, end.y) + off, 0.45, STEEL)
	# arriostramiento por arriba, cada dos tramos
	for k: int in range(0, bays + 1, 2):
		var p: Vector2 = a.lerp(b, float(k) / bays)
		var y: float = _bridge_y(p) + 8.5
		_beam(Vector3(p.x, y, p.y) + Vector3(nrm.x, 0, nrm.y) * (w / 2.0 + 0.3), Vector3(p.x, y, p.y) - Vector3(nrm.x, 0, nrm.y) * (w / 2.0 + 0.3), 0.35, STEEL)


func _stone(_road: int, a: Vector2, b: Vector2, w: float) -> void:
	var dir: Vector2 = (b - a).normalized()
	var l: float = a.distance_to(b)
	var piers: int = maxi(1, int(l / 28.0))
	for k: int in range(1, piers + 1):
		var p: Vector2 = a.lerp(b, float(k) / (piers + 1))
		var y: float = _bridge_y(p)
		Build.box(parent, Vector3(w + 1.0, y - FLOOR_Y, 4.0), Vector3(p.x, (y + FLOOR_Y) / 2.0 - 1.0, p.y), STONE, true, Vector3(0, atan2(dir.x, dir.y), 0))
	for side: float in [-1.0, 1.0]:  # pretiles de piedra
		var off: Vector2 = dir.orthogonal() * side * (w / 2.0 - 0.1)
		var y0: float = _bridge_y(a)
		var y1: float = _bridge_y(b)
		_beam(Vector3(a.x + off.x, y0 + 0.6, a.y + off.y), Vector3(b.x + off.x, y1 + 0.6, b.y + off.y), 0.9, STONE)


## Pasos elevados: tablero (con colisión, para que el coche no caiga al hueco del terreno), muros a
## los dos lados de la calle de abajo y pilas.
const OVERPASS_MARGIN: float = 12.0
const ABUTMENT: Color = Color(0.62, 0.6, 0.56)


## Media longitud del tablero de un paso elevado: cubre todo el suelo que
## `Terrain._dig_underpasses` rebaja (hasta una celda y pico más allá de la acera de abajo) y una
## celda más, porque la malla ya baja desde el vértice anterior: si no, el coche se hunde antes del
## tablero y choca con su canto.
func _overpass_half_span(o: Dictionary) -> float:
	var up: int = o["upper"]
	var lo: int = o["lower"]
	var ud: Vector2 = (map.road_end(up) - map.road_start(up)).normalized()
	var ld: Vector2 = (map.road_end(lo) - map.road_start(lo)).normalized()
	var sin_a: float = maxf(0.5, absf(ud.cross(ld)))  # cruces en ángulo: el hueco es más largo
	var dig_sin: float = maxf(0.3, absf(ud.cross(ld)))
	var lower_w: float = map.width(lo) + map.sidewalk * 2.0
	return maxf(lower_w / sin_a / 2.0 + OVERPASS_MARGIN, (lower_w / 2.0 + Terrain.CELL * 1.2) / dig_sin + Terrain.CELL + 2.0)


func _build_overpasses() -> void:
	for o: Dictionary in map.overpasses:
		var x: Vector2 = o["at"]
		var up: int = o["upper"]
		var lo: int = o["lower"]
		var ud: Vector2 = (map.road_end(up) - map.road_start(up)).normalized()
		var ld: Vector2 = (map.road_end(lo) - map.road_start(lo)).normalized()
		var sin_a: float = maxf(0.5, absf(ud.cross(ld)))  # cruces en ángulo: el hueco es más largo
		var lower_w: float = map.width(lo) + map.sidewalk * 2.0
		var upper_w: float = map.width(up) + map.sidewalk * 2.0
		for piece: Array in _road_window(up, x, _overpass_half_span(o)):
			_deck(int(piece[0]), piece[1] as Vector2, piece[2] as Vector2, upper_w)
		var y_up: float = map.road_y(up, x)
		var y_lo: float = map.road_y(lo, x)
		var wall_len: float = upper_w / sin_a + 4.0
		# el muro queda bajo el tablero en todo su largo: en cruces oblicuos se alarga mucho por
		# debajo de la vía de arriba, que puede ir bajando (y el muro asomaría por la calzada)
		var y_top: float = y_up
		for piece: Array in _road_window(up, x, wall_len / 2.0 + 2.0):
			y_top = minf(y_top, minf(map.road_y(int(piece[0]), piece[1] as Vector2), map.road_y(int(piece[0]), piece[2] as Vector2)))
		var h: float = y_top - y_lo - 1.3
		if h < 0.5:
			continue
		for s: float in [-1.0, 1.0]:
			var c: Vector2 = x + ld.orthogonal() * s * (lower_w / 2.0 + 0.6)
			Build.box(parent, Vector3(0.8, h, wall_len), Vector3(c.x, y_lo + h / 2.0, c.y), ABUTMENT, true, Vector3(0, atan2(ld.x, ld.y), 0))


## Túneles artificiales: muros a los dos lados y techo sobre cada tramo en túnel; en las bocas
## (donde el tramo siguiente ya no va en túnel), un frontal de hormigón.
const TUNNEL_HEIGHT: float = 7.5
const TUNNEL_CONCRETE: Color = Color(0.6, 0.58, 0.54)


func _build_tunnels() -> void:
	for i: int in map.road_count():
		if map.road_tunnel[i] == 0:
			continue
		var a: Vector2 = map.road_start(i)
		var b: Vector2 = map.road_end(i)
		var d: Vector2 = b - a
		var run: float = d.length()
		if run < 0.5:
			continue
		var ya: float = map.road_y(i, a)
		var yb: float = map.road_y(i, b)
		var pitch: float = -atan2(yb - ya, run)
		var yaw: float = atan2(d.x, d.y)
		var length: float = Vector2(run, yb - ya).length() + 0.6  # un poco de solape entre tramos
		var w: float = map.width(i) + map.sidewalk * 2.0
		var mid: Vector2 = (a + b) / 2.0
		var ym: float = (ya + yb) / 2.0
		for s: float in [-1.0, 1.0]:
			var c: Vector2 = mid + (d / run).orthogonal() * s * (w / 2.0 + 0.5)
			Build.box(parent, Vector3(1.0, TUNNEL_HEIGHT, length), Vector3(c.x, ym + TUNNEL_HEIGHT / 2.0, c.y), TUNNEL_CONCRETE, true, Vector3(pitch, yaw, 0))
		Build.box(parent, Vector3(w + 2.0, 1.0, length), Vector3(mid.x, ym + TUNNEL_HEIGHT + 0.5, mid.y), TUNNEL_CONCRETE.darkened(0.15), true, Vector3(pitch, yaw, 0))
		# encima, tierra con hierba: desde arriba se ve como la ladera que tapa el túnel
		Build.box(parent, Vector3(w + 1.0, 0.3, length), Vector3(mid.x, ym + TUNNEL_HEIGHT + 1.15, mid.y), Color(0.3, 0.42, 0.2), false, Vector3(pitch, yaw, 0))
		for end: int in [map.road_a[i], map.road_b[i]]:  # boca del túnel
			var open: bool = true
			for j: int in map.edges_at(end):
				if j != i and map.road_tunnel[j] == 1:
					open = false
			if open:
				var p: Vector2 = map.nodes[end]
				Build.box(parent, Vector3(w + 6.0, 4.0, 1.5), Vector3(p.x, map.road_y(i, p) + TUNNEL_HEIGHT + 2.0, p.y), TUNNEL_CONCRETE, true, Vector3(0, yaw, 0))


## Trozos de calle a menos de `half` metros (a lo largo de ella) del punto `x` de la calle `i`,
## siguiendo los tramos que la continúan: [[calle, desde, hasta], ...]. Un tablero recto más largo
## que un tramo se saldría de la calzada en las curvas.
func _road_window(i: int, x: Vector2, half: float) -> Array:
	var out: Array = []
	var a: Vector2 = map.road_start(i)
	var b: Vector2 = map.road_end(i)
	var t: float = a.distance_to(x)
	var len_i: float = a.distance_to(b)
	out.append([i, a.lerp(b, maxf(0.0, t - half) / len_i), a.lerp(b, minf(len_i, t + half) / len_i)])
	for side: int in [0, 1]:
		var left: float = half - (t if side == 0 else len_i - t)
		var node: int = map.road_a[i] if side == 0 else map.road_b[i]
		var cur: int = i
		while left > 0.5:
			var nxt: int = -1
			for j: int in map.edges_at(node):
				if j != cur and map.road_type[j] == map.road_type[i]:
					nxt = j
					break
			if nxt < 0:
				break
			var far: int = map.road_b[nxt] if map.road_a[nxt] == node else map.road_a[nxt]
			var p0: Vector2 = map.nodes[node]
			var p1: Vector2 = map.nodes[far]
			var l: float = p0.distance_to(p1)
			out.append([nxt, p0, p0.lerp(p1, minf(1.0, left / l))])
			left -= l
			cur = nxt
			node = far
	return out


## Tramos de la recta a-b que van sobre el agua (fuera de la isla o sobre el río), alargados
## `pad` metros por cada lado.
static func bridge_spans(m: CityMap, a: Vector2, b: Vector2, pad: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var dir: Vector2 = (b - a).normalized()
	var seg := PackedVector2Array([a, b])
	var parts: Array[PackedVector2Array] = Geometry2D.clip_polyline_with_polygon(seg, m.island)
	parts.append_array(Geometry2D.intersect_polyline_with_polygon(seg, m.river_polygon()))
	for part: PackedVector2Array in parts:
		var p: Vector2 = part[0]
		var q: Vector2 = part[part.size() - 1]
		if (q - p).dot(dir) < 0.0:
			var t: Vector2 = p
			p = q
			q = t
		p = p - dir * minf(pad, p.distance_to(a))
		q = q + dir * minf(pad, q.distance_to(b))
		out.append(PackedVector2Array([p, q]))
	return out


## Altura de la cara de arriba del tablero respecto a la calzada: un poco por debajo, para que
## no quede canto (aunque fuera de 4 cm, el coche chocaría al subir al puente).
const DECK_TOP: float = -0.03


## Tablero del puente, inclinado con la pendiente de la calle (se mete un poco bajo cada orilla).
func _deck(i: int, a: Vector2, b: Vector2, w: float) -> void:
	var d: Vector2 = b - a
	var mid: Vector2 = (a + b) / 2.0
	var ya: float = map.road_y(i, a)
	var yb: float = map.road_y(i, b)
	var rot := Vector3(-atan2(yb - ya, d.length()), atan2(d.x, d.y), 0)
	var top := Vector3(mid.x, (ya + yb) / 2.0 + DECK_TOP, mid.y)
	var center: Vector3 = top + Basis.from_euler(rot) * Vector3(0, -0.6, 0)
	Build.box(parent, Vector3(w, 1.2, Vector2(d.length(), yb - ya).length()), center, Color(0.6, 0.58, 0.54), true, rot)
	var dir: Vector2 = d.normalized()
	_deck_ends.append([a, ya + DECK_TOP, -dir, w])
	_deck_ends.append([b, yb + DECK_TOP, dir, w])


## Rampas de entrada a los tableros: el terreno (rejilla de 10 m) puede quedar unos centímetros por
## debajo de la calzada en los estribos y el canto del tablero haría de bordillo. Cada rampa baja
## desde el tablero hasta DECK_RAMP_DROP por debajo, así el coche sube desde cualquier altura
## intermedia. Solo en los extremos libres: donde se junta con otra pieza de tablero sobresaldría.
func _build_deck_ramps() -> void:
	for e: Array in _deck_ends:
		var p: Vector2 = e[0]
		var joined: bool = false
		for o: Array in _deck_ends:
			if o != e and (o[0] as Vector2).distance_to(p) < 1.5:
				joined = true
				break
		if joined:
			continue
		var out: Vector2 = p + (e[2] as Vector2) * DECK_RAMP
		_slab(Vector3(p.x, float(e[1]), p.y), Vector3(out.x, float(e[1]) - DECK_RAMP_DROP, out.y), float(e[3]))


## Largo de las rampas de entrada a los tableros y cuánto bajan.
const DECK_RAMP: float = 7.0
const DECK_RAMP_DROP: float = 0.6


## Losa de 0,6 m de grosor con colisión cuya cara de arriba va de `p` a `q` (de `w` de ancho).
func _slab(p: Vector3, q: Vector3, w: float) -> void:
	var d := Vector2(q.x - p.x, q.z - p.z)
	var rot := Vector3(-atan2(q.y - p.y, d.length()), atan2(d.x, d.y), 0)
	var center: Vector3 = (p + q) / 2.0 + Basis.from_euler(rot) * Vector3(0, -0.3, 0)
	Build.box(parent, Vector3(w, 0.6, (q - p).length()), center, Color(0.6, 0.58, 0.54), true, rot)


## Barandillas, solo sobre el agua: así no cortan las calles que llegan a la orilla.
func _railings(i: int, a: Vector2, b: Vector2, w: float) -> void:
	var d: Vector2 = b - a
	var run: float = d.length()
	var yaw: float = atan2(d.x, d.y)
	var mid: Vector2 = (a + b) / 2.0
	var ya: float = map.road_y(i, a)
	var yb: float = map.road_y(i, b)
	var pitch: float = -atan2(yb - ya, run)
	var length: float = Vector2(run, yb - ya).length()
	var side: Vector2 = (d / run).orthogonal() * (w / 2.0 - 0.2)
	for s: float in [-1.0, 1.0]:
		var p: Vector2 = mid + side * s
		Build.box(parent, Vector3(0.35, 1.0, length), Vector3(p.x, (ya + yb) / 2.0 + 0.55, p.y), Color(0.5, 0.48, 0.45), true, Vector3(pitch, yaw, 0))


# ---------------------------------------------------------------- aeropuerto

func _build_airport() -> void:
	var ap: Dictionary = map.airport
	_poly_on_land(ap["apron"] as PackedVector2Array, Y_SIDEWALK, Color(0.5, 0.5, 0.49))
	_poly_on_land(ap["parking"] as PackedVector2Array, Y_SIDEWALK, Color(0.3, 0.3, 0.32))
	_poly_on_land(ap["taxiway"] as PackedVector2Array, Y_ROAD, Color(0.24, 0.24, 0.26))
	var rw: PackedVector2Array = ap["runway"] as PackedVector2Array
	_poly_on_land(rw, Y_ROAD, Color(0.2, 0.2, 0.22))
	var z: float = (rw[0].y + rw[2].y) / 2.0
	var x: float = rw[0].x + 40.0
	while x < rw[1].x - 60.0:
		_quad(Vector2(x, z), Vector2(x + 30.0, z), 0.5, Y_MARK, MARK)
		x += 60.0
	for s: float in [-1.0, 1.0]:
		_quad(Vector2(rw[0].x + 10.0, z + s * 22.0), Vector2(rw[1].x - 10.0, z + s * 22.0), 0.4, Y_MARK, MARK)
	# terminal: edificio bajo y acristalado con torre de control
	var t: PackedVector2Array = ap["terminal"] as PackedVector2Array
	var size := Vector2(t[1].x - t[0].x, t[2].y - t[1].y)
	var c := Vector2(t[0].x + size.x / 2.0, t[0].y + size.y / 2.0)
	Build.box(parent, Vector3(size.x, 12.0, size.y), Vector3(c.x, 6.0, c.y), Color(0.75, 0.77, 0.8), true)
	Build.box(parent, Vector3(size.x + 0.2, 5.0, size.y + 0.2), Vector3(c.x, 7.0, c.y), Color(0.2, 0.32, 0.42))
	Build.box(parent, Vector3(size.x + 6.0, 0.8, size.y + 6.0), Vector3(c.x, 12.4, c.y), Color(0.85, 0.85, 0.85))
	var tower := Vector2(t[1].x + 40.0, t[1].y + 10.0)
	Build.cyl(parent, 3.0, 34.0, Vector3(tower.x, 17.0, tower.y), Color(0.8, 0.8, 0.78))
	Build.box(parent, Vector3(10, 5, 10), Vector3(tower.x, 36.5, tower.y), Color(0.2, 0.32, 0.42))
	Build.box(parent, Vector3(11, 0.6, 11), Vector3(tower.x, 39.3, tower.y), Color(0.85, 0.85, 0.85))
