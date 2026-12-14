class_name StreetFurniture
extends RefCounted
## Farolas, semáforos y mobiliario urbano (árboles en las avenidas, bancos, papeleras,
## contenedores y paradas de autobús) a partir de la red de calles de `CityMap`, todo con
## `MultiMesh`, y el ambiente de la zona de droga (Las Cañas): coches quemados, bidones con fuego, colchones,
## neumáticos, basura y vallas en las aceras.
## (Farolas y semáforos solo son visuales por ahora; los coches quemados y los bidones chocan.)

## Distancia entre farolas a lo largo de una calle.
const LAMP_STEP: float = 32.0
## Barrios con semáforos (en el casco viejo, Los Bajos y la colina no hay).
const LIGHTS_IN: Array[String] = ["ensanche", "ribera", "sanroque", "levante", "puerto", "fundicion"]
## Distancia mínima entre dos cruces con semáforos.
const LIGHTS_SPACING: float = 150.0
## Holgura mínima entre un poste y cualquier calzada.
const CLEARANCE: float = 0.6
## Holgura mínima entre un poste y el borde de la plataforma de la vía del tren (que está a 6 m del
## eje): 4 m más dejan el poste a unos 7 m del carril de fuera y, aunque el brazo de la farola apunte
## a la vía, la lámpara queda a más de 4 m del costado del tren. Vale también bajo los viaductos.
const RAIL_CLEARANCE: float = 4.0
## Lado de los trozos en que se reparten las mallas. La distancia de visibilidad se mide desde el
## centro de cada malla: con una sola malla para toda la isla, las farolas solo aparecían al
## acercarse al centro de la ciudad.
const CHUNK: float = 400.0
## Distancia a partir de la cual no se dibujan.
const VISIBLE_RANGE: float = 900.0
## Barrios con el ambiente de la zona de droga, cada cuánto se prueba a dejar algo en la acera y
## cuántos de cada 100 huecos se llenan (el resto queda libre).
const SLUM_DISTRICTS: Array[String] = ["canas"]
const SLUM_STEP: float = 7.0
const SLUM_FILL: int = 55
## Mobiliario urbano: barrios donde se pone, separación de los árboles de las avenidas, de los
## bancos y papeleras, de los contenedores, y distancia entre paradas de autobús (por avenida).
const FURNITURE_DISTRICTS: Array[String] = ["centro", "ensanche", "ribera", "sanroque", "levante", "puerto",
	"farol", "sanlazaro", "villalba", "morena", "santamarta"]
const TREES_IN: Array[String] = ["centro", "ensanche", "ribera", "sanroque", "levante"]
const TREE_STEP: float = 12.0
const BENCH_STEP: float = 45.0
const BIN_STEP: float = 70.0
const BUS_STOP_STEP: float = 320.0
## Nada del mobiliario a menos de esto de un poste (farola o semáforo).
const POLE_GAP: float = 2.5
## Uno de cada tantos bidones lleva una luz de verdad (de noche se ven las hogueras).
const FIRE_LIGHT_EVERY: int = 3
const FIRE: Color = Color(1.0, 0.45, 0.1)

var map: CityMap
var terrain: Terrain
var parent: Node3D
var _parts: Dictionary = {}
## Posición de la cabeza de cada farola.
var lamp_heads: PackedVector3Array = PackedVector3Array()
## Posición de cada poste (farolas y semáforos), para comprobar que no pisan calzadas.
var poles: PackedVector2Array = PackedVector2Array()
## Calles que salen de cada cruce.
var _adj: Array[PackedInt32Array] = []
## Cuántas cosas de cada clase hay en la zona de droga y del mobiliario urbano (para los tests).
var slum_counts: Dictionary = {}
var furniture_counts: Dictionary = {}
## Postes por celda de 4 m (celda → PackedVector2Array), para no poner nada encima.
var _pole_cells: Dictionary = {}
var _body: StaticBody3D
var _fires: int = 0


func _init(m: CityMap, t: Terrain, p: Node3D) -> void:
	map = m
	terrain = t
	parent = p


func build() -> void:
	var node_half: PackedFloat32Array = PackedFloat32Array()
	node_half.resize(map.nodes.size())
	_adj.resize(map.nodes.size())
	for i: int in map.road_count():
		for n: int in [map.road_a[i], map.road_b[i]]:
			_adj[n].append(i)
			node_half[n] = maxf(node_half[n], map.width(i) / 2.0)
	for i: int in map.road_count():
		if map.road_type[i] in ["avenida", "calle", "autovia"] and not map.road_bridge[i]:
			_lamps(i, node_half)
	var lit: PackedVector2Array = PackedVector2Array()
	for n: int in map.nodes.size():
		if _wants_lights(n) and map.district_at(map.nodes[n]) in LIGHTS_IN:
			var near: bool = false
			for p: Vector2 in lit:
				near = near or p.distance_to(map.nodes[n]) < LIGHTS_SPACING
			if not near:
				lit.append(map.nodes[n])
				_traffic_lights(n, node_half[n])
	for p: Vector2 in poles:
		var cell := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
		if not _pole_cells.has(cell):
			_pole_cells[cell] = PackedVector2Array()
		(_pole_cells[cell] as PackedVector2Array).append(p)
	for i: int in map.road_count():
		if map.road_type[i] in ["calle", "avenida"] and not map.road_bridge[i]:
			_furniture(i, node_half)
	_body = StaticBody3D.new()
	_body.name = "StreetProps"
	parent.add_child(_body)
	for i: int in map.road_count():
		if map.road_type[i] in ["calle", "callejon", "avenida"] and not map.road_bridge[i]:
			_slum_props(i, node_half)
	_flush()


# ---------------------------------------------------------------- mobiliario urbano

## Árboles, bancos, papeleras, contenedores y paradas de autobús a lo largo de la calle `i`.
func _furniture(i: int, node_half: PackedFloat32Array) -> void:
	var a: Vector2 = map.road_start(i)
	var b: Vector2 = map.road_end(i)
	var district: String = map.district_at((a + b) / 2.0)
	if not district in FURNITURE_DISTRICTS:
		return
	var length: float = a.distance_to(b)
	var d: Vector2 = (b - a) / length
	var n: Vector2 = d.orthogonal()
	var half: float = map.width(i) / 2.0
	var start: float = maxf(node_half[map.road_a[i]], map.junction_setback(map.road_a[i], i)) + 4.0
	var end: float = length - maxf(node_half[map.road_b[i]], map.junction_setback(map.road_b[i], i)) - 4.0
	if end <= start:
		return
	var avenue: bool = map.road_type[i] == "avenida"
	var curb: float = half + 0.7  # junto al bordillo
	var back: float = half + map.sidewalk - 0.5  # junto a las fachadas
	if avenue and district in TREES_IN:
		var t: float = start + 3.0
		while t < end:
			for s: float in [1.0, -1.0]:
				_place("arbol", a + d * t + n * s * (curb + 0.3), d, -n * s, i)
			t += TREE_STEP
	var k: int = 0
	var t2: float = start + fmod(float(i) * 11.0, BENCH_STEP * 0.5)
	while t2 < end:
		var s: float = 1.0 if k % 2 == 0 else -1.0
		_place("banco", a + d * t2 + n * s * back, d, -n * s, i)
		_place("papelera", a + d * (t2 + 2.2) + n * s * curb, d, -n * s, i)
		t2 += BENCH_STEP
		k += 1
	if not avenue:
		var t3: float = start + fmod(float(i) * 17.0, BIN_STEP * 0.5)
		while t3 < end:
			var s: float = 1.0 if int(t3) % 2 == 0 else -1.0
			_place("contenedor", a + d * t3 + n * s * curb, d, -n * s, i)
			t3 += BIN_STEP
	elif length > 80.0 and (i % 3 == 0 or length > BUS_STOP_STEP):
		var t4: float = start + 20.0
		while t4 < end - 10.0:
			_place("parada", a + d * t4 + n * (half + map.sidewalk - 1.0), d, -n, i)
			t4 += BUS_STOP_STEP


## Pone un objeto del mobiliario en `p` si el sitio está libre: `along` va a lo largo de la calle
## y `face` hacia la calzada.
func _place(kind: String, p: Vector2, along: Vector2, face: Vector2, road: int) -> void:
	if not _free(p) or _near_pole(p) or map.road_clearance(p) < 0.3:
		return
	var at := Vector3(p.x, terrain.surface(p), p.y)
	var basis := Basis(Vector3.UP, atan2(face.x, face.y))  # el +Z local mira a la calzada
	match kind:
		"arbol":
			_add("prop", _box(), Transform3D(Basis.from_scale(Vector3(1.4, 0.06, 1.4)), at + Vector3(0, 0.03, 0)), Color(0.28, 0.22, 0.16))
			_add("prop", _cyl(), Transform3D(Basis.from_scale(Vector3(0.28, 3.2, 0.28)), at + Vector3(0, 1.6, 0)), Color(0.36, 0.27, 0.18))
			var green: Color = [Color(0.25, 0.45, 0.2), Color(0.3, 0.5, 0.22), Color(0.22, 0.4, 0.24)][road % 3]
			_add("crown", _sphere(), Transform3D(Basis.from_scale(Vector3(3.4, 3.0, 3.4)), at + Vector3(0, 4.6, 0)), green)
		"banco":
			_add("prop", _box(), Transform3D(basis * Basis.from_scale(Vector3(1.8, 0.08, 0.45)), at + Vector3(0, 0.45, 0)), Color(0.5, 0.33, 0.2))
			_add("prop", _box(), Transform3D(basis * Basis.from_scale(Vector3(1.8, 0.45, 0.06)), at + basis * Vector3(0, 0.72, -0.22)), Color(0.5, 0.33, 0.2))
			for x: float in [-0.75, 0.75]:
				_add("prop", _box(), Transform3D(basis * Basis.from_scale(Vector3(0.08, 0.45, 0.45)), at + basis * Vector3(x, 0.22, 0)), Color(0.2, 0.2, 0.22))
		"papelera":
			_add("prop", _cyl(), Transform3D(Basis.from_scale(Vector3(0.45, 0.85, 0.45)), at + Vector3(0, 0.43, 0)), Color(0.2, 0.42, 0.3))
		"contenedor":
			var col: Color = [Color(0.2, 0.45, 0.25), Color(0.25, 0.4, 0.65), Color(0.85, 0.7, 0.15), Color(0.45, 0.45, 0.47)][road % 4]
			_add("prop", _box(), Transform3D(basis * Basis.from_scale(Vector3(1.8, 1.3, 1.1)), at + Vector3(0, 0.65, 0)), col)
			_add("prop", _box(), Transform3D(basis * Basis(Vector3.RIGHT, 0.12) * Basis.from_scale(Vector3(1.85, 0.08, 1.2)), at + Vector3(0, 1.35, 0)), col.darkened(0.3))
		"parada":
			var steel := Color(0.4, 0.42, 0.45)
			_add("prop", _box(), Transform3D(basis * Basis.from_scale(Vector3(4.0, 0.12, 1.6)), at + Vector3(0, 2.5, 0)), Color(0.2, 0.4, 0.6))
			_add("prop", _box(), Transform3D(basis * Basis.from_scale(Vector3(4.0, 2.2, 0.05)), at + basis * Vector3(0, 1.3, -0.75)), Color(0.55, 0.65, 0.7))
			for x: float in [-1.9, 1.9]:
				_add("prop", _box(), Transform3D(basis * Basis.from_scale(Vector3(0.08, 2.5, 0.08)), at + basis * Vector3(x, 1.25, -0.75)), steel)
			_add("prop", _box(), Transform3D(basis * Basis.from_scale(Vector3(2.4, 0.08, 0.4)), at + basis * Vector3(0, 0.5, -0.5)), steel)
			_add("prop", _cyl(), Transform3D(Basis.from_scale(Vector3(0.08, 2.8, 0.08)), at + basis * Vector3(2.4, 1.4, 0.6)), steel)
			_add("light", _box(), Transform3D(basis * Basis.from_scale(Vector3(0.6, 0.6, 0.05)), at + basis * Vector3(2.4, 2.9, 0.6)), Color(0.95, 0.75, 0.1))
	furniture_counts[kind] = int(furniture_counts.get(kind, 0)) + 1


func _near_pole(p: Vector2) -> bool:
	var c := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			for q: Vector2 in (_pole_cells.get(c + Vector2i(dx, dz), PackedVector2Array()) as PackedVector2Array):
				if q.distance_to(p) < POLE_GAP:
					return true
	return false


# ---------------------------------------------------------------- zona de droga

## A lo largo de la calle `i`, si es de un barrio de SLUM_DISTRICTS, cosas tiradas en las dos aceras.
func _slum_props(i: int, node_half: PackedFloat32Array) -> void:
	var a: Vector2 = map.road_start(i)
	var b: Vector2 = map.road_end(i)
	if not map.district_at((a + b) / 2.0) in SLUM_DISTRICTS:
		return
	var length: float = a.distance_to(b)
	var d: Vector2 = (b - a) / length
	var n: Vector2 = d.orthogonal()
	var half: float = map.width(i) / 2.0
	var start: float = maxf(node_half[map.road_a[i]], map.junction_setback(map.road_a[i], i)) + 3.0
	var end: float = length - maxf(node_half[map.road_b[i]], map.junction_setback(map.road_b[i], i)) - 3.0
	var t: float = start
	var k: int = 0
	while t < end:
		for s: float in [1.0, -1.0]:
			var h: int = _hash(i, k, s)
			if h % 100 >= SLUM_FILL:
				continue
			var p: Vector2 = a + d * t + n * s * (half + map.sidewalk * 0.55)
			if not _free(p) or map.district_at(p) not in SLUM_DISTRICTS:
				continue
			var at := Vector3(p.x, terrain.surface(p), p.y)
			var yaw: float = atan2(d.x, d.y) + float(h % 7 - 3) * 0.08
			var kind: String = ["coche", "bidon", "colchon", "neumaticos", "basura", "basura", "valla", "bidon", "colchon", "neumaticos"][(h / 100) % 10]
			if kind == "coche":  # el coche, medio subido al bordillo
				var q: Vector2 = p - n * s * 1.0
				at = Vector3(q.x, terrain.surface(q), q.y)
			_prop(kind, at, yaw, h)
			slum_counts[kind] = int(slum_counts.get(kind, 0)) + 1
		t += SLUM_STEP
		k += 1


## Número pseudoaleatorio fijo para cada hueco (la ciudad sale igual cada vez).
static func _hash(i: int, k: int, s: float) -> int:
	var h: int = (i * 73856093) ^ (k * 19349663) ^ (83492791 if s > 0.0 else 0)
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16)) % 100000


func _prop(kind: String, at: Vector3, yaw: float, h: int) -> void:
	var basis := Basis(Vector3.UP, yaw)
	match kind:
		"coche":
			var burnt: Color = [Color(0.12, 0.1, 0.09), Color(0.2, 0.13, 0.08), Color(0.16, 0.15, 0.15)][h % 3]
			_add("prop", _box(), Transform3D(basis * Basis.from_scale(Vector3(1.8, 0.75, 4.2)), at + Vector3(0, 0.62, 0)), burnt)
			_add("prop", _box(), Transform3D(basis * Basis.from_scale(Vector3(1.6, 0.6, 2.0)), at + basis * Vector3(0, 1.3, 0.2)), burnt.darkened(0.3))
			var wheel: int = 0
			for wx: float in [-0.8, 0.8]:
				for wz: float in [-1.35, 1.35]:
					wheel += 1
					if (h + wheel) % 4 == 0:
						continue  # le falta alguna rueda
					_add("prop", _cyl(), Transform3D(basis * Basis(Vector3.FORWARD, PI / 2.0) * Basis.from_scale(Vector3(0.6, 0.25, 0.6)), at + basis * Vector3(wx, 0.3, wz)), Color(0.06, 0.06, 0.06))
			_solid(at + Vector3(0, 0.8, 0), basis, Vector3(1.8, 1.6, 4.2))
		"bidon":
			_add("prop", _cyl(), Transform3D(Basis.from_scale(Vector3(0.6, 0.9, 0.6)), at + Vector3(0, 0.45, 0)), Color(0.42, 0.22, 0.12))
			_add("fire", _box(), Transform3D(basis * Basis.from_scale(Vector3(0.45, 0.35, 0.45)), at + Vector3(0, 1.0, 0)), FIRE)
			_add("fire", _box(), Transform3D(basis * Basis(Vector3.UP, 0.7) * Basis.from_scale(Vector3(0.25, 0.4, 0.25)), at + Vector3(0, 1.25, 0)), Color(1.0, 0.8, 0.25))
			_solid(at + Vector3(0, 0.45, 0), basis, Vector3(0.6, 0.9, 0.6))
			_fires += 1
			if _fires % FIRE_LIGHT_EVERY == 0:
				var light := OmniLight3D.new()
				light.light_color = FIRE
				light.light_energy = 1.6
				light.omni_range = 7.0
				light.shadow_enabled = false
				light.distance_fade_enabled = true
				light.distance_fade_begin = 120.0
				light.distance_fade_length = 30.0
				light.position = at + Vector3(0, 1.6, 0)
				parent.add_child(light)
		"colchon":
			var tilt := Basis(Vector3.RIGHT, 0.25 if h % 2 == 0 else 0.0)
			_add("prop", _box(), Transform3D(basis * tilt * Basis.from_scale(Vector3(1.4, 0.22, 1.9)), at + Vector3(0, 0.2, 0)), [Color(0.62, 0.58, 0.45), Color(0.5, 0.45, 0.5), Color(0.55, 0.5, 0.4)][h % 3])
		"neumaticos":
			for k: int in 2 + h % 3:
				_add("prop", _cyl(), Transform3D(Basis.from_scale(Vector3(0.75, 0.24, 0.75)), at + Vector3(0.05 * float(k % 2), 0.13 + k * 0.25, 0)), Color(0.07, 0.07, 0.07))
		"basura":
			for k: int in 3 + h % 3:
				var off := Vector3(float((h >> k) % 5 - 2) * 0.3, 0.3, float((h >> (k + 2)) % 5 - 2) * 0.3)
				_add("prop", _box(), Transform3D(basis * Basis(Vector3.UP, k) * Basis.from_scale(Vector3(0.6, 0.55, 0.6)), at + off), [Color(0.08, 0.08, 0.09), Color(0.15, 0.25, 0.15), Color(0.35, 0.3, 0.2)][(h + k) % 3])
		"valla":
			for k: int in 3:
				_add("prop", _cyl(), Transform3D(Basis.from_scale(Vector3(0.08, 2.0, 0.08)), at + basis * Vector3(0, 1.0, (k - 1) * 1.8)), Color(0.45, 0.45, 0.47))
			for y: float in [0.3, 1.0, 1.9]:
				_add("prop", _box(), Transform3D(basis * Basis.from_scale(Vector3(0.04, 0.06, 3.6)), at + Vector3(0, y, 0)), Color(0.5, 0.5, 0.52))
			_add("prop", _box(), Transform3D(basis * Basis.from_scale(Vector3(0.02, 1.6, 3.6)), at + Vector3(0, 1.1, 0)), Color(0.3, 0.32, 0.33))


func _solid(center: Vector3, basis: Basis, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = Transform3D(basis, center)
	_body.add_child(cs)


func _lamps(i: int, node_half: PackedFloat32Array) -> void:
	var a: Vector2 = map.road_start(i)
	var b: Vector2 = map.road_end(i)
	var length: float = a.distance_to(b)
	var d: Vector2 = (b - a) / length
	var n: Vector2 = d.orthogonal()
	var half: float = map.width(i) / 2.0
	var start: float = maxf(node_half[map.road_a[i]], map.junction_setback(map.road_a[i], i)) + 6.0
	var end: float = length - maxf(node_half[map.road_b[i]], map.junction_setback(map.road_b[i], i)) - 6.0
	var both: bool = map.road_type[i] == "avenida"
	var t: float = start + fmod(float(i) * 7.0, LAMP_STEP * 0.5)
	var side: float = 1.0
	while t < end:
		for s: float in ([1.0, -1.0] if both else [side]):
			var p: Vector2 = a + d * t + n * s * (half + map.sidewalk - 0.6)
			if _free(p):
				_lamp(Vector3(p.x, terrain.surface(p), p.y), -n * s)
		side = -side
		t += LAMP_STEP


## Farola en `at` con el brazo hacia `toward` (hacia la calzada).
func _lamp(at: Vector3, toward: Vector2) -> void:
	var yaw: float = atan2(toward.x, toward.y)
	var basis := Basis(Vector3.UP, yaw)
	_add("pole", _cyl(), Transform3D(Basis.from_scale(Vector3(0.24, 7.5, 0.24)), at + Vector3(0, 3.75, 0)), Color(0.22, 0.23, 0.25))
	_add("arm", _box(), Transform3D(basis * Basis.from_scale(Vector3(0.12, 0.12, 2.4)), at + Vector3(toward.x, 0, toward.y) * 1.1 + Vector3(0, 7.4, 0)), Color(0.22, 0.23, 0.25))
	poles.append(Vector2(at.x, at.z))
	var head: Vector3 = at + Vector3(toward.x, 0, toward.y) * 2.2 + Vector3(0, 7.3, 0)
	_add("lamp", _box(), Transform3D(basis * Basis.from_scale(Vector3(0.4, 0.18, 0.9)), head), Color(1.0, 0.92, 0.7))
	lamp_heads.append(head)


func _traffic_lights(node: int, half: float) -> void:
	var c: Vector2 = map.nodes[node]
	for i: int in _adj[node]:
		var other: int = map.road_b[i] if map.road_a[i] == node else map.road_a[i]
		var d: Vector2 = (map.nodes[other] - c).normalized()
		var n: Vector2 = d.orthogonal()
		var back: float = maxf(half, map.junction_setback(node, i)) + 1.5
		var p: Vector2 = c + d * back - n * (map.width(i) / 2.0 + map.sidewalk - 0.8)
		if not _free(p):
			continue
		var at := Vector3(p.x, terrain.surface(p), p.y)
		poles.append(p)
		var yaw: float = atan2(-d.x, -d.y)  # el semáforo mira a los coches que llegan
		var basis := Basis(Vector3.UP, yaw)
		_add("pole", _cyl(), Transform3D(Basis.from_scale(Vector3(0.2, 4.2, 0.2)), at + Vector3(0, 2.1, 0)), Color(0.18, 0.19, 0.2))
		_add("housing", _box(), Transform3D(basis * Basis.from_scale(Vector3(0.45, 1.3, 0.4)), at + Vector3(0, 4.6, 0)), Color(0.12, 0.12, 0.13))
		var face: Vector3 = basis * Vector3(0, 0, -0.21)
		for k: int in 3:
			var colr: Color = [Color(0.9, 0.1, 0.08), Color(0.35, 0.25, 0.05), Color(0.15, 0.35, 0.15)][k]
			_add("light", _box(), Transform3D(basis * Basis.from_scale(Vector3(0.28, 0.28, 0.05)), at + face + Vector3(0, 5.0 - k * 0.38, 0)), colr)


## ¿Se puede plantar un poste aquí? En tierra, sin tocar ninguna calzada y lejos de la vía del tren.
func _free(p: Vector2) -> bool:
	return map.on_land(p) and map.road_clearance(p) > CLEARANCE and map.rail_clearance(p) > RAIL_CLEARANCE


## Solo los cruces importantes llevan semáforos: donde se cruzan dos avenidas, o una avenida
## con dos calles (un cruce en X).
func _wants_lights(n: int) -> bool:
	var edges: PackedInt32Array = map.edges_at(n)
	if edges.size() < 3:
		return false
	var avenues: int = 0
	var streets: int = 0
	for i: int in edges:
		if map.road_type[i] == "avenida":
			avenues += 1
		elif map.road_type[i] == "calle":
			streets += 1
	return avenues >= 3 or (avenues >= 2 and streets >= 2)


func _add(part: String, mesh: Mesh, t: Transform3D, color: Color) -> void:
	var key: String = "%s|%d|%d" % [part, floori(t.origin.x / CHUNK), floori(t.origin.z / CHUNK)]
	if not _parts.has(key):
		_parts[key] = {"part": part, "mesh": mesh, "t": [], "c": []}
	(_parts[key]["t"] as Array).append(t)
	(_parts[key]["c"] as Array).append(color)


func _flush() -> void:
	for key: String in _parts:
		var entry: Dictionary = _parts[key]
		var part: String = entry["part"]
		var ts: Array = entry["t"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = entry["mesh"] as Mesh
		mm.instance_count = ts.size()
		for k: int in ts.size():
			mm.set_instance_transform(k, ts[k] as Transform3D)
			mm.set_instance_color(k, (entry["c"] as Array)[k] as Color)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Street_" + key.replace("|", "_")
		mmi.multimesh = mm
		mmi.material_override = Build.glow_mat() if part in ["lamp", "light", "fire"] else Build.facade_mat("plain")
		mmi.visibility_range_end = VISIBLE_RANGE  # de lejos no se ven y ahorran dibujo
		if part == "prop":  # lo pequeño (bancos, papeleras, basura…), solo de cerca
			mmi.visibility_range_end = 450.0
		mmi.visibility_range_end_margin = 50.0
		if part in ["lamp", "light", "fire"]:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)


static var _box_mesh: BoxMesh
static var _cyl_mesh: CylinderMesh


static func _box() -> BoxMesh:
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
	return _box_mesh


static var _sphere_mesh: SphereMesh


static func _sphere() -> SphereMesh:
	if _sphere_mesh == null:
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radius = 0.5
		_sphere_mesh.height = 1.0
		_sphere_mesh.radial_segments = 10
		_sphere_mesh.rings = 6
	return _sphere_mesh


static func _cyl() -> CylinderMesh:
	if _cyl_mesh == null:
		_cyl_mesh = CylinderMesh.new()
		_cyl_mesh.top_radius = 0.5
		_cyl_mesh.bottom_radius = 0.5
		_cyl_mesh.height = 1.0
		_cyl_mesh.radial_segments = 8
		_cyl_mesh.rings = 1
	return _cyl_mesh
