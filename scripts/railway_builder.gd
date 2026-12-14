class_name RailwayBuilder
extends RefCounted
## La vía del tren a partir de `CityMap` (`rail_*`, ver `tools/map/rail.py`): doble vía con balasto,
## traviesas y carriles; viaductos con pretiles y pilas (que no pisan ninguna calzada); túneles
## artificiales como los de las autovías (en su trinchera, con tierra encima); andenes con marquesina
## y rótulo; y las barreras de los pasos a nivel (`gates`, las mueve el tren).
## Todo va en trozos de unos 400 m con distancia de dibujo, como el resto de la ciudad.

## Cada vía a esta distancia del eje (4 m entre ejes) y ancho de vía.
const TRACK_OFFSET: float = 2.0
const GAUGE: float = 1.435
const RAIL_H: float = 0.16
const RAIL_W: float = 0.08
## Alturas respecto al carril: cara de arriba del balasto (y del tablero) y canto del tablero.
const BALLAST_TOP: float = -0.32
const BALLAST_HALF: float = 4.2
const BALLAST_TOE: float = 1.8  # talud del balasto a ras: hasta esto más allá y 1,3 m más abajo
const DECK_DEPTH: float = 1.8
const PARAPET: float = 1.1
const PARAPET_W: float = 0.3
const SLEEPER_STEP: float = 0.75
## Pilas del viaducto: cada tanto y cuánto se pueden correr para no caer en una calzada.
const PILLAR_STEP: float = 30.0
const PILLAR_SHIFTS: Array[float] = [0.0, 6.0, -6.0, 12.0, -12.0]
const TUNNEL_H: float = 7.5
## Andenes: altura sobre el carril y de qué distancia del eje a cuál.
const PLATFORM_H: float = 0.9
const PLATFORM_IN: float = 3.6
const PLATFORM_OUT: float = 7.6
const CANOPY_H: float = 4.2
## Puntos de vía por trozo (≈400 m) y distancias de dibujo.
const CHUNK: int = 40
const TRACK_RANGE: float = 2500.0
const DETAIL_RANGE: float = 450.0

const BALLAST: Color = Color(0.45, 0.42, 0.38)
const BALLAST_SIDE: Color = Color(0.38, 0.35, 0.31)
const SLEEPER: Color = Color(0.55, 0.54, 0.5)
const STEEL: Color = Color(0.5, 0.48, 0.46)
const CONCRETE: Color = Color(0.64, 0.62, 0.58)
const CONCRETE_DARK: Color = Color(0.5, 0.48, 0.45)
const GRASS: Color = Color(0.38, 0.52, 0.26)
const PLATFORM: Color = Color(0.72, 0.7, 0.64)
const PLATFORM_EDGE: Color = Color(0.95, 0.82, 0.2)
const CANOPY: Color = Color(0.25, 0.32, 0.4)

var map: CityMap
var terrain: Terrain
var parent: Node3D
## Pivote de cada barrera de los pasos a nivel (gira en X: 0 = bajada, cruzando la calzada) y el
## índice del paso a nivel (en `map.rail_crossings`) al que pertenece.
var gates: Array[Node3D] = []
var gate_crossing: PackedInt32Array = PackedInt32Array()
## Luces rojas de los pasos a nivel (parpadean con las barreras bajadas).
var gate_lights: Array[MeshInstance3D] = []

var _root: Node3D
## Dirección (x, z) y normal a la izquierda en cada punto de la vía.
var _dir: PackedVector2Array = PackedVector2Array()
var _left: PackedVector2Array = PackedVector2Array()
var _mat: StandardMaterial3D
## Caras con colisión del trozo que se está haciendo.
var _solid: PackedVector3Array = PackedVector3Array()


func _init(m: CityMap, t: Terrain, p: Node3D) -> void:
	map = m
	terrain = t
	parent = p


func build() -> void:
	var n: int = map.rail_pts.size()
	if n < 2:
		return
	_root = Node3D.new()
	_root.name = "Railway"
	parent.add_child(_root)
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 0.9
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k: int in n:
		var a: Vector3 = map.rail_pts[maxi(k - 1, 0)]
		var b: Vector3 = map.rail_pts[mini(k + 1, n - 1)]
		var d: Vector2 = Vector2(b.x - a.x, b.z - a.z).normalized()
		_dir.append(d)
		_left.append(Vector2(d.y, -d.x))
	for k0: int in range(0, n - 1, CHUNK):
		_build_chunk(k0, mini(k0 + CHUNK, n - 1))
	_build_pillars()
	_build_portals()
	for st: Dictionary in map.rail_stations:
		_build_station(st)
	for c: int in map.rail_crossings.size():
		_build_crossing(c)


## Clase del tramo entre el punto k y el siguiente: viaducto si lo es cualquiera de los dos.
func segment_kind(k: int) -> String:
	var a: String = map.rail_kind[k]
	var b: String = map.rail_kind[k + 1]
	if a == "viaducto" or b == "viaducto":
		return "viaducto"
	if a == "tunel" and b == "tunel":
		return "tunel"
	return "suelo"


## Punto a `off` metros a la izquierda del eje (negativo: a la derecha) y `dy` sobre el carril.
func at(k: int, off: float, dy: float) -> Vector3:
	var p: Vector3 = map.rail_pts[k]
	return Vector3(p.x + _left[k].x * off, p.y + dy, p.z + _left[k].y * off)


## Media anchura del tablero en el punto k (más ancho en las estaciones en viaducto, por los andenes).
func deck_half(k: int) -> float:
	return PLATFORM_OUT + 0.3 if _station_at(map.rail_s[k]) else map.rail_half_width


func _station_at(s: float) -> bool:
	for st: Dictionary in map.rail_stations:
		if s >= float(st["from"]) - 1.0 and s <= float(st["to"]) + 1.0:
			return true
	return false


# ---------------------------------------------------------------- vía, tableros y túneles

func _build_chunk(k0: int, k1: int) -> void:
	var st := SurfaceTool.new()  # balasto, tableros, túneles y andenes
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rails := SurfaceTool.new()  # carriles (de cerca)
	rails.begin(Mesh.PRIMITIVE_TRIANGLES)
	_solid = PackedVector3Array()  # caras con colisión (tableros, pretiles, túneles, andenes)
	for k: int in range(k0, k1):
		var kind: String = segment_kind(k)
		var mid: Vector3 = (map.rail_pts[k] + map.rail_pts[k + 1]) / 2.0
		var on_road: bool = kind == "suelo" and map.road_clearance(Vector2(mid.x, mid.z)) < 0.5
		if not on_road:  # en los pasos a nivel se ve la calzada, con los carriles encastrados
			_ribbon(st, k, -BALLAST_HALF, BALLAST_TOP, BALLAST_HALF, BALLAST_TOP, BALLAST, Vector3.UP, false)
		if kind == "suelo" and not on_road:
			for s: float in [-1.0, 1.0]:
				_ribbon(st, k, s * BALLAST_HALF, BALLAST_TOP, s * (BALLAST_HALF + BALLAST_TOE), BALLAST_TOP - 1.3, BALLAST_SIDE, Vector3.UP, false)
		elif kind == "viaducto":
			_deck(st, k)
		elif kind == "tunel":
			_tunnel(st, k)
		if _station_at((map.rail_s[k] + map.rail_s[k + 1]) / 2.0):
			_platforms(st, k, kind)
		for t: float in [-TRACK_OFFSET, TRACK_OFFSET]:
			for r: float in [-GAUGE / 2.0, GAUGE / 2.0]:
				var o: float = t + r
				_ribbon(rails, k, o - RAIL_W / 2.0, 0.0, o + RAIL_W / 2.0, 0.0, STEEL, Vector3.UP, false)
				_ribbon(rails, k, o - RAIL_W / 2.0, 0.0, o - RAIL_W / 2.0, -RAIL_H, STEEL.darkened(0.2), Vector3.ZERO, false)
				_ribbon(rails, k, o + RAIL_W / 2.0, 0.0, o + RAIL_W / 2.0, -RAIL_H, STEEL.darkened(0.2), Vector3.ZERO, false)
	_add_mesh(st, "RailTrack_%d" % k0, TRACK_RANGE, true)
	_add_mesh(rails, "RailRails_%d" % k0, DETAIL_RANGE, false)
	if not _solid.is_empty():
		var body := StaticBody3D.new()
		body.name = "RailSolid_%d" % k0
		body.collision_layer = Layers.WORLD
		body.collision_mask = 0
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(_solid)
		Build.collider(body, shape)
		_root.add_child(body)
	_sleepers(k0, k1)


func _add_mesh(st: SurfaceTool, node_name: String, range_end: float, shadows: bool) -> void:
	var mesh: ArrayMesh = st.commit()
	if mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = _mat
	mi.visibility_range_end = range_end
	mi.visibility_range_end_margin = 50.0
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mi)


## Una cinta del tramo k: de (off0, dy0) a (off1, dy1) en la sección, entre el punto k y el k+1.
## `hint` orienta la normal (cero: la de la propia cara); con `solid`, la cara va también a la colisión.
func _ribbon(st: SurfaceTool, k: int, off0: float, dy0: float, off1: float, dy1: float, color: Color, hint: Vector3, solid: bool) -> void:
	_quad(st, at(k, off0, dy0), at(k + 1, off0, dy0), at(k + 1, off1, dy1), at(k, off1, dy1), color, hint, true)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, hint: Vector3, solid: bool) -> void:
	var normal: Vector3 = (b - a).cross(d - a).normalized()
	if hint != Vector3.ZERO and normal.dot(hint) < 0.0:
		normal = -normal
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_color(color)
		st.set_normal(normal)
		st.add_vertex(v)
	if solid:
		_solid.append_array([a, b, c, a, c, d])


## Tablero del viaducto: cara de arriba, cantos, fondo y pretiles (con colisión arriba y en los pretiles).
func _deck(st: SurfaceTool, k: int) -> void:
	var h0: float = deck_half(k)
	var h1: float = deck_half(k + 1)
	var top: float = BALLAST_TOP - 0.02
	var bottom: float = BALLAST_TOP - DECK_DEPTH
	var dy: float = top
	# cara de arriba entera (la colisión) y la de abajo
	_quad(st, at(k, -h0, dy), at(k + 1, -h1, dy), at(k + 1, h1, dy), at(k, h0, dy), CONCRETE, Vector3.UP, true)
	_quad(st, at(k, -h0 + 1.0, bottom), at(k + 1, -h1 + 1.0, bottom), at(k + 1, h1 - 1.0, bottom), at(k, h0 - 1.0, bottom), CONCRETE_DARK, Vector3.DOWN, false)
	for s: float in [-1.0, 1.0]:
		var out: Vector3 = Vector3(_left[k].x, 0.0, _left[k].y) * s
		# canto (del fondo, algo más estrecho, hasta lo alto del pretil por fuera)
		_quad(st, at(k, s * (h0 - 1.0), bottom), at(k + 1, s * (h1 - 1.0), bottom), at(k + 1, s * h1, top), at(k, s * h0, top), CONCRETE_DARK, out, false)
		_quad(st, at(k, s * h0, top), at(k + 1, s * h1, top), at(k + 1, s * h1, PARAPET), at(k, s * h0, PARAPET), CONCRETE, out, true)
		# pretil: cara de dentro y de arriba
		var hi0: float = h0 - PARAPET_W
		var hi1: float = h1 - PARAPET_W
		_quad(st, at(k, s * hi0, top), at(k + 1, s * hi1, top), at(k + 1, s * hi1, PARAPET), at(k, s * hi0, PARAPET), CONCRETE, -out, true)
		_quad(st, at(k, s * hi0, PARAPET), at(k + 1, s * hi1, PARAPET), at(k + 1, s * h1, PARAPET), at(k, s * h0, PARAPET), CONCRETE, Vector3.UP, false)


## Túnel artificial: muros a los lados, techo y tierra con hierba encima (como los de las autovías).
func _tunnel(st: SurfaceTool, k: int) -> void:
	var w: float = map.rail_half_width + 0.3
	var base: float = BALLAST_TOP - 1.3
	for s: float in [-1.0, 1.0]:
		var out: Vector3 = Vector3(_left[k].x, 0.0, _left[k].y) * s
		_ribbon(st, k, s * w, base, s * w, TUNNEL_H, CONCRETE, -out, true)
		_ribbon(st, k, s * (w + 1.0), base, s * (w + 1.0), TUNNEL_H + 1.0, CONCRETE_DARK, out, false)
	_ribbon(st, k, -w, TUNNEL_H, w, TUNNEL_H, CONCRETE_DARK, Vector3.DOWN, true)
	_ribbon(st, k, -(w + 1.0), TUNNEL_H + 1.05, w + 1.0, TUNNEL_H + 1.05, GRASS, Vector3.UP, true)


## Andenes a los dos lados de la doble vía: cara de arriba (con colisión), borde amarillo y canto.
func _platforms(st: SurfaceTool, k: int, kind: String) -> void:
	var down: float = BALLAST_TOP - (0.0 if kind == "viaducto" else 1.4)
	for s: float in [-1.0, 1.0]:
		var out: Vector3 = Vector3(_left[k].x, 0.0, _left[k].y) * s
		_ribbon(st, k, s * (PLATFORM_IN + 0.5), PLATFORM_H, s * PLATFORM_OUT, PLATFORM_H, PLATFORM, Vector3.UP, true)
		_ribbon(st, k, s * PLATFORM_IN, PLATFORM_H, s * (PLATFORM_IN + 0.5), PLATFORM_H, PLATFORM_EDGE, Vector3.UP, true)
		_ribbon(st, k, s * PLATFORM_IN, BALLAST_TOP, s * PLATFORM_IN, PLATFORM_H, CONCRETE_DARK, -out, true)
		_ribbon(st, k, s * PLATFORM_OUT, down, s * PLATFORM_OUT, PLATFORM_H, CONCRETE_DARK, out, true)
		# marquesina
		_ribbon(st, k, s * (PLATFORM_IN + 0.4), CANOPY_H, s * (PLATFORM_OUT + 0.4), CANOPY_H + 0.5, CANOPY, Vector3.DOWN, false)


## Traviesas: una malla de instancias por trozo, solo de cerca.
func _sleepers(k0: int, k1: int) -> void:
	var s0: float = map.rail_s[k0]
	var s1: float = map.rail_s[k1]
	var ts: Array[Transform3D] = []
	var s: float = ceilf(s0 / SLEEPER_STEP) * SLEEPER_STEP
	while s < s1:
		var k: int = map.rail_segment(s)
		var p: Vector3 = map.rail_point(s)
		var mid := Vector2((map.rail_pts[k].x + map.rail_pts[k + 1].x) / 2.0, (map.rail_pts[k].z + map.rail_pts[k + 1].z) / 2.0)
		if not (segment_kind(k) == "suelo" and map.road_clearance(mid) < 0.5):
			var d: Vector2 = _dir[k]
			var basis := Basis(Vector3.UP, atan2(d.x, d.y))
			for t: float in [-TRACK_OFFSET, TRACK_OFFSET]:
				var o: Vector3 = p + Vector3(_left[k].x, 0.0, _left[k].y) * t
				ts.append(Transform3D(basis.scaled(Vector3(2.6, 0.16, 0.24)), o + Vector3(0.0, -RAIL_H - 0.08, 0.0)))
		s += SLEEPER_STEP
	if ts.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = ts.size()
	for i: int in ts.size():
		mm.set_instance_transform(i, ts[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "RailSleepers_%d" % k0
	mmi.multimesh = mm
	mmi.material_override = Build.mat(SLEEPER)
	mmi.visibility_range_end = DETAIL_RANGE
	mmi.visibility_range_end_margin = 50.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mmi)


# ---------------------------------------------------------------- pilas y bocas

## Pilas del viaducto cada PILLAR_STEP metros (corridas si caen en una calzada), con su cabezal.
func _build_pillars() -> void:
	var s: float = 0.0
	var length: float = map.rail_length()
	while s < length:
		s += PILLAR_STEP
		for shift: float in PILLAR_SHIFTS:
			var q: float = s + shift
			if q <= 0.0 or q >= length:
				continue
			var k: int = map.rail_segment(q)
			if segment_kind(k) != "viaducto":
				continue
			var p: Vector3 = map.rail_point(q)
			var xz := Vector2(p.x, p.z)
			if map.road_clearance(xz) < 1.5:
				continue
			var ground: float = terrain.surface(xz) if map.on_land(xz) else CityBuilder.FLOOR_Y
			var top: float = p.y + BALLAST_TOP - DECK_DEPTH
			var h: float = top - ground + 1.0
			if h < 1.5:
				break
			var yaw: float = atan2(_dir[k].x, _dir[k].y)
			Build.box(_root, Vector3(2.4, h, 2.4), Vector3(p.x, ground - 1.0 + h / 2.0, p.z), CONCRETE, true, Vector3(0, yaw, 0))
			Build.box(_root, Vector3(deck_half(k) * 2.0 - 2.0, 1.0, 2.6), Vector3(p.x, top - 0.5, p.z), CONCRETE_DARK, false, Vector3(0, yaw, 0))
			break


## Bocas de los túneles: un frontal de hormigón encima de la entrada.
func _build_portals() -> void:
	var n: int = map.rail_pts.size()
	for k: int in range(0, n - 1):
		var here: bool = segment_kind(k) == "tunel"
		var before: bool = k > 0 and segment_kind(k - 1) == "tunel"
		var after: bool = k + 1 < n - 1 and segment_kind(k + 1) == "tunel"
		if here and (not before or not after):
			var e: int = k if not before else k + 1
			var p: Vector3 = map.rail_pts[e]
			var yaw: float = atan2(_dir[e].x, _dir[e].y)
			var w: float = map.rail_half_width * 2.0 + 8.0
			Build.box(_root, Vector3(w, 4.0, 1.5), Vector3(p.x, p.y + TUNNEL_H + 2.0, p.z), CONCRETE, true, Vector3(0, yaw, 0))


# ---------------------------------------------------------------- estaciones

func _build_station(st: Dictionary) -> void:
	var title: String = str(st["name"])
	var s0: float = float(st["from"])
	var s1: float = float(st["to"])
	# postes de las marquesinas
	var s: float = s0 + 4.0
	while s < s1 - 2.0:
		var k: int = map.rail_segment(s)
		var p: Vector3 = map.rail_point(s)
		for side: float in [-1.0, 1.0]:
			var o: Vector3 = p + Vector3(_left[k].x, 0.0, _left[k].y) * side * (PLATFORM_OUT - 0.6)
			Build.cyl(_root, 0.12, CANOPY_H - PLATFORM_H, o + Vector3(0, (CANOPY_H + PLATFORM_H) / 2.0, 0), CANOPY)
		s += 12.0
	# rótulos con el nombre, en los dos andenes, mirando a la vía
	for f: float in [0.3, 0.7]:
		var sq: float = lerpf(s0, s1, f)
		var k: int = map.rail_segment(sq)
		var p: Vector3 = map.rail_point(sq)
		for side: float in [-1.0, 1.0]:
			var o: Vector3 = p + Vector3(_left[k].x, 0.0, _left[k].y) * side * (PLATFORM_OUT - 1.2)
			var board := Node3D.new()
			board.position = o + Vector3(0, 2.6, 0)
			board.rotation.y = atan2(_left[k].x * side, _left[k].y * side)  # mira hacia la vía
			_root.add_child(board)
			Build.box(board, Vector3(4.6, 0.8, 0.1), Vector3.ZERO, Color(0.1, 0.25, 0.55))
			var l := Label3D.new()
			l.text = title
			l.position = Vector3(0, 0, 0.07)
			l.rotation.y = PI
			l.pixel_size = 0.5 / 64.0
			l.font_size = 64
			l.outline_size = 6
			l.modulate = Color(1, 1, 1)
			l.shaded = false
			l.width = 4.4 / l.pixel_size
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			board.add_child(l)
	# en las elevadas, una torre de escaleras hasta el suelo en un extremo
	if str(st["kind"]) == "viaducto":
		var k: int = map.rail_segment(s0 + 6.0)
		var p: Vector3 = map.rail_point(s0 + 6.0)
		var side: float = -1.0
		var o: Vector3 = p + Vector3(_left[k].x, 0.0, _left[k].y) * side * (PLATFORM_OUT + 3.0)
		var xz := Vector2(o.x, o.z)
		var ground: float = terrain.surface(xz)
		var top: float = p.y + PLATFORM_H + 3.5
		if map.road_clearance(xz) > 3.0 and top - ground > 2.0:
			Build.box(_root, Vector3(5.0, top - ground + 1.0, 5.0), Vector3(o.x, (top + ground) / 2.0 - 0.5, o.z), Color(0.78, 0.74, 0.66), true, Vector3(0, atan2(_dir[k].x, _dir[k].y), 0))


# ---------------------------------------------------------------- pasos a nivel

## Barreras del paso a nivel `c`: en cada lado de la vía, un poste a la derecha de la calzada (según
## se llega) con su barrera, sus dos luces rojas y la cruz de San Andrés.
func _build_crossing(c: int) -> void:
	var cd: Dictionary = map.rail_crossings[c]
	var road: int = int(cd["road"])
	var at_p: Vector2 = cd["pos"]
	var rd: Vector2 = (map.road_end(road) - map.road_start(road)).normalized()
	var half: float = map.width(road) / 2.0
	for side: float in [-1.0, 1.0]:
		var toward: Vector2 = rd * side  # hacia la vía, viniendo por este lado
		var right := Vector2(-toward.y, toward.x)
		var base2: Vector2 = at_p - toward * (map.rail_half_width + 2.0) + right * (half + 0.8)
		var y: float = terrain.surface(base2)
		var post := Node3D.new()
		post.name = "LevelCrossing_%d" % c
		post.position = Vector3(base2.x, y, base2.y)
		post.rotation.y = atan2(right.y, -right.x)  # el eje X local va hacia el centro de la calzada (-right)
		_root.add_child(post)
		Build.cyl(post, 0.1, 2.8, Vector3(0, 1.4, 0), Color(0.9, 0.9, 0.9))
		Build.box(post, Vector3(0.3, 1.2, 0.3), Vector3(0, 0.6, 0), Color(0.3, 0.3, 0.32))
		# cruz de San Andrés
		for a: float in [0.6, -0.6]:
			Build.box(post, Vector3(1.2, 0.18, 0.04), Vector3(0, 2.55, -0.08), Color(0.95, 0.95, 0.95), false, Vector3(0, 0, a))
		for i: int in 2:
			var lamp: MeshInstance3D = Build.sphere(post, 0.13, Vector3(0.18 * (i * 2 - 1), 2.05, -0.12), Color(0.35, 0.05, 0.05))
			gate_lights.append(lamp)
		var pivot := Node3D.new()
		pivot.position = Vector3(0, 1.0, 0)
		pivot.rotation.z = deg_to_rad(80.0)  # empieza subida
		post.add_child(pivot)
		var arm: float = half + 0.6
		for j: int in 4:  # franjas rojas y blancas
			Build.box(pivot, Vector3(arm / 4.0, 0.12, 0.08), Vector3(arm / 8.0 + j * arm / 4.0, 0, 0), Color(0.85, 0.1, 0.1) if j % 2 == 0 else Color(0.95, 0.95, 0.95))
		gates.append(pivot)
		gate_crossing.append(c)
