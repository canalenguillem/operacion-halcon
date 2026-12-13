class_name BuildingsBuilder
extends RefCounted
## Edificios de la ciudad (datos de `CityMap`) con `MultiMesh`: una llamada de dibujo por pieza
## (cuerpo, tejado, extras) aunque haya miles. Cada edificio lleva una caja de colisión.
## Los edificios singulares (catedral, casino…) se montan aparte con piezas sueltas.

## Paletas por tipo de edificio (la variante 0-99 elige el color).
const PALETTES: Dictionary = {
	"casa": [Color(0.86, 0.74, 0.55), Color(0.82, 0.62, 0.45), Color(0.9, 0.85, 0.72), Color(0.75, 0.5, 0.38), Color(0.88, 0.8, 0.6), Color(0.7, 0.62, 0.5)],
	"bloque": [Color(0.78, 0.74, 0.66), Color(0.68, 0.64, 0.6), Color(0.85, 0.82, 0.75), Color(0.62, 0.58, 0.52), Color(0.74, 0.7, 0.72)],
	"torre": [Color(0.72, 0.82, 0.95), Color(0.6, 0.72, 0.78), Color(0.82, 0.78, 0.7), Color(0.55, 0.62, 0.72), Color(0.75, 0.88, 0.85)],
	"hotel": [Color(0.95, 0.9, 0.85), Color(0.9, 0.75, 0.8), Color(0.8, 0.88, 0.95), Color(0.95, 0.85, 0.65)],
	"chabola": [Color(0.55, 0.45, 0.35), Color(0.62, 0.55, 0.42), Color(0.45, 0.5, 0.52), Color(0.68, 0.42, 0.3), Color(0.5, 0.55, 0.4), Color(0.72, 0.68, 0.6)],
	"bloque_pobre": [Color(0.6, 0.56, 0.5), Color(0.55, 0.52, 0.5), Color(0.66, 0.6, 0.52)],
	"nave": [Color(0.7, 0.72, 0.74), Color(0.55, 0.62, 0.68), Color(0.75, 0.7, 0.6), Color(0.62, 0.64, 0.6)],
	"almacen": [Color(0.72, 0.55, 0.42), Color(0.5, 0.58, 0.5), Color(0.6, 0.6, 0.65)],
	"adosado": [Color(0.97, 0.96, 0.92), Color(0.95, 0.9, 0.8), Color(0.98, 0.93, 0.86), Color(0.9, 0.93, 0.95), Color(0.96, 0.88, 0.85)],
	"mansion": [Color(0.96, 0.95, 0.92), Color(0.92, 0.88, 0.8), Color(0.95, 0.9, 0.85), Color(0.85, 0.82, 0.78)],
	"casa_campo": [Color(0.95, 0.93, 0.86), Color(0.88, 0.78, 0.6), Color(0.8, 0.7, 0.55)],
	"farol": [Color(0.78, 0.55, 0.5), Color(0.85, 0.75, 0.55), Color(0.6, 0.62, 0.66), Color(0.72, 0.45, 0.42), Color(0.88, 0.82, 0.72), Color(0.55, 0.5, 0.58)],
}
## Colores de los contenedores.
const CONTAINER_COLORS: Array[Color] = [Color(0.75, 0.2, 0.15), Color(0.15, 0.35, 0.65), Color(0.2, 0.5, 0.3),
	Color(0.85, 0.6, 0.15), Color(0.55, 0.55, 0.58), Color(0.45, 0.25, 0.5), Color(0.85, 0.85, 0.82)]
## Medidas de un contenedor de 40 pies (m).
const CONTAINER: Vector3 = Vector3(12.2, 2.6, 2.45)
const FACADE: Dictionary = {
	"casa": "windows", "bloque": "windows", "bloque_pobre": "windows", "hotel": "windows", "mansion": "windows",
	"torre": "glass", "chabola": "plain", "nave": "plain", "almacen": "plain", "casa_campo": "windows", "adosado": "windows", "farol": "windows",
}
## Tipos que en la mitad de los edificios llevan la fachada de pilares.
const PILLARS: Array[String] = ["torre", "bloque", "hotel"]
## Tipos con locales en los bajos, medidas de cada local (m) y hasta qué distancia de la calzada se ponen.
const SHOPS: Array[String] = ["torre", "bloque", "hotel"]
const SHOP_WIDTH: float = 5.5
const SHOP_HEIGHT: float = 4.1
const SHOP_BURIED: float = 1.2
const SHOP_DEPTH: float = 0.4
const SHOP_ROAD: float = 14.0
const AWNINGS: Array[Color] = [Color(0.6, 0.12, 0.1), Color(0.1, 0.3, 0.22), Color(0.12, 0.2, 0.42), Color(0.75, 0.5, 0.12), Color(0.35, 0.12, 0.2)]
const NEON: Array[Color] = [Color(1.0, 0.2, 0.6), Color(0.2, 0.9, 1.0), Color(1.0, 0.75, 0.2), Color(0.6, 0.3, 1.0)]
## Rótulos de los bares y clubs de la zona roja (Barrio del Farol): uno de cada tres edificios.
const CLUB_NAMES: Array[String] = ["CLUB VENUS", "BAR LUNA", "LA PERLA", "CABARET", "SALÓN ROJO", "TERCIOPELO",
	"BAR FAROL", "NEÓN 24 H", "PARAÍSO", "LA GATA", "CLUB ORQUÍDEA", "EL ANCLA"]
const LANTERN: Color = Color(1.0, 0.12, 0.08)

var map: CityMap
var terrain: Terrain
var parent: Node3D
## Instancias por pieza: nombre → {mesh, material, transforms, colors}.
var _parts: Dictionary = {}
var _body: StaticBody3D


func _init(m: CityMap, t: Terrain, p: Node3D) -> void:
	map = m
	terrain = t
	parent = p


func build() -> void:
	_body = StaticBody3D.new()
	_body.name = "BuildingsBody"
	parent.add_child(_body)
	for i: int in map.building_count():
		_building(i)
	for i: int in map.c_pos.size():
		_containers(i)
	for lm: Dictionary in map.landmarks:
		_landmark(lm)
	for child: Node in parent.get_children():
		if child.name.begins_with("Landmark_"):
			_limit_details(child)
	_flush()


func _containers(i: int) -> void:
	var c: Vector2 = map.c_pos[i]
	var yaw: float = map.c_yaw[i]
	var levels: int = map.c_levels[i]
	var base := Vector3(c.x, _base_y(c, yaw, CONTAINER.x, CONTAINER.z), c.y)
	var box: Mesh = _unit_box()
	var mat: Material = Build.facade_mat("plain")
	for k: int in levels:
		var col: Color = CONTAINER_COLORS[(map.c_var[i] + k * 3) % CONTAINER_COLORS.size()]
		var off: Vector3 = _local(yaw, (float((map.c_var[i] + k) % 3) - 1.0) * 0.15, 0.0)
		_add("container", box, mat, _box_t(base + off + Vector3(0, k * CONTAINER.y, 0), yaw, CONTAINER), col)
	_collide(base, yaw, Vector3(CONTAINER.x, CONTAINER.y * levels, CONTAINER.z))


## Altura del suelo bajo un rectángulo (la esquina más baja: en pendiente, el resto queda enterrado).
func _base_y(c: Vector2, yaw: float, w: float, d: float) -> float:
	var y: float = 1e9
	for p: Vector2 in CityMap.rect_corners(c, yaw, w, d):
		y = minf(y, terrain.surface(p))
	return y


func _add(part: String, mesh: Mesh, mat: Material, t: Transform3D, color: Color) -> void:
	if not _parts.has(part):
		_parts[part] = {"mesh": mesh, "mat": mat, "t": [], "c": []}
	var entry: Dictionary = _parts[part]
	(entry["t"] as Array).append(t)
	(entry["c"] as Array).append(color)


## Caja de `size` con la base en `base` (centro de la base), girada `yaw`.
static func _box_t(base: Vector3, yaw: float, size: Vector3) -> Transform3D:
	var b := Basis(Vector3.UP, yaw) * Basis.from_scale(size)
	return Transform3D(b, base + Vector3(0, size.y / 2.0, 0))


## Desplazamiento en el plano girado `yaw`: `x` a lo largo de la fachada, `z` hacia el fondo.
static func _local(yaw: float, x: float, z: float) -> Vector3:
	return Basis(Vector3.UP, yaw) * Vector3(x, 0, z)


func _collide(base: Vector3, yaw: float, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, size.y / 2.0, 0))
	_body.add_child(cs)


func _building(i: int) -> void:
	var c: Vector2 = map.b_pos[i]
	var yaw: float = map.b_yaw[i]
	var size: Vector3 = map.b_size[i]
	var kind: String = map.b_kind[i]
	var v: int = map.b_var[i]
	var y: float = _base_y(c, yaw, size.x, size.z)
	var base := Vector3(c.x, y, c.y)
	var pal: Array = PALETTES.get(kind, PALETTES["bloque"]) as Array
	var col: Color = pal[v % pal.size()] as Color
	var box: Mesh = _unit_box()
	var facade: String = str(FACADE.get(kind, "windows"))
	if PILLARS.has(kind) and v % 2 == 1:
		facade = "pillars"
	_add("body_" + facade, box, Build.facade_mat(facade), _box_t(base, yaw, size), col)
	_collide(base, yaw, size)
	if SHOPS.has(kind):
		_shops(base, yaw, size, v, col)
	var top: Vector3 = base + Vector3(0, size.y, 0)
	var plain: Material = Build.facade_mat("plain")
	match kind:
		"casa", "casa_campo", "adosado":
			var roof_col: Color = [Color(0.62, 0.3, 0.2), Color(0.55, 0.27, 0.18), Color(0.68, 0.38, 0.25)][v % 3]
			var t := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(size.x + 0.6, 2.4, size.z + 0.8)), top)
			_add("roof_gable", _prism(), plain, t, roof_col)
		"chabola":
			var tilt := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.08) * Basis.from_scale(Vector3(size.x + 0.8, 0.15, size.z + 0.8))
			_add("roof_sheet", box, plain, Transform3D(tilt, top + Vector3(0, 0.15, 0)), [Color(0.55, 0.55, 0.58), Color(0.6, 0.38, 0.25), Color(0.45, 0.5, 0.55)][v % 3])
			if v % 4 == 0:  # bidón o trastos al lado
				_add("prop", box, plain, _box_t(base + _local(yaw, size.x / 2.0 + 0.8, 0.0), yaw, Vector3(0.8, 1.0, 0.8)), Color(0.3, 0.35, 0.45))
		"nave", "almacen":
			_add("roof_flat", box, plain, _box_t(top, yaw, Vector3(size.x + 0.4, 0.4, size.z + 0.4)), col.darkened(0.25))
			var door := Vector3(minf(8.0, size.x * 0.4), minf(6.0, size.y * 0.7), 0.3)
			_add("door", box, plain, _box_t(base + _local(yaw, 0.0, -size.z / 2.0 - 0.1), yaw, door), Color(0.25, 0.27, 0.3))
		"farol":
			_farol(base, top, yaw, size, v, col)
		"bloque_pobre":
			_add("roof_flat", box, plain, _box_t(top, yaw, Vector3(size.x + 0.6, 0.7, size.z + 0.6)), col.darkened(0.35))
			_squalor(base, yaw, size, v)
		"mansion":
			_add("roof_flat", box, plain, _box_t(top, yaw, Vector3(size.x + 1.6, 0.5, size.z + 1.6)), Color(0.35, 0.33, 0.32))
			var pool_at: Vector3 = base + _local(yaw, size.x * 0.15, size.z / 2.0 + 6.0)
			_add("pool_edge", box, plain, _box_t(pool_at, yaw, Vector3(10.0, 0.3, 5.0)), Color(0.9, 0.9, 0.88))
			_add("pool_water", box, Build.glow_mat(), _box_t(pool_at + Vector3(0, 0.05, 0), yaw, Vector3(9.0, 0.3, 4.0)), Color(0.25, 0.7, 0.9))
		_:
			_add("roof_flat", box, plain, _box_t(top, yaw, Vector3(size.x + 0.6, 0.7, size.z + 0.6)), col.darkened(0.35))
			if kind == "torre" and v % 5 < 2:  # remate escalonado
				_add("body_glass", box, Build.facade_mat("glass"), _box_t(top + Vector3(0, 0.7, 0), yaw, Vector3(size.x * 0.6, size.y * 0.12, size.z * 0.6)), col)
			if kind != "bloque_pobre" and size.y > 12.0:
				for k: int in 1 + v % 3:  # máquinas en la azotea
					var off: Vector3 = _local(yaw, (float(k) - 1.0) * size.x * 0.25, size.z * 0.15 * (1 if k % 2 == 0 else -1))
					_add("roof_unit", box, plain, _box_t(top + Vector3(0, 0.7, 0) + off, yaw, Vector3(3.0, 1.8, 2.2)), Color(0.6, 0.6, 0.62))
			if kind == "hotel":
				var neon: Color = NEON[v % NEON.size()]
				for s: float in [-1.0, 1.0]:
					var at: Vector3 = base + _local(yaw, s * (size.x / 2.0 + 0.15), -size.z / 2.0 - 0.15)
					_add("neon", box, Build.glow_mat(), _box_t(at + Vector3(0, 3.0, 0), yaw, Vector3(0.35, size.y - 4.0, 0.35)), neon)
				_add("neon", box, Build.glow_mat(), _box_t(base + _local(yaw, 0.0, -size.z / 2.0 - 0.2) + Vector3(0, 3.2, 0), yaw, Vector3(size.x * 0.8, 0.4, 0.3)), neon)


## Locales en las caras que dan a una calle, cada uno a la altura de su acera; algunos con toldo o
## banderola. Las torres y los hoteles llevan a veces un cartel grande en la fachada.
func _shops(base: Vector3, yaw: float, size: Vector3, v: int, col: Color) -> void:
	var box: Mesh = _unit_box()
	var stone: Color = col.lerp(Color(0.5, 0.48, 0.45), 0.6)
	for face: int in 4:
		var turn: float = yaw + face * PI / 2.0
		var width: float = size.x if face % 2 == 0 else size.z
		var front: float = -(size.z if face % 2 == 0 else size.x) / 2.0
		var n: int = maxi(1, roundi(width / SHOP_WIDTH))
		var w: float = width / n
		for k: int in n:
			var x: float = (k + 0.5) * w - width / 2.0
			var at: Vector3 = base + _local(turn, x, front - SHOP_DEPTH / 2.0)
			var out: Vector3 = base + _local(turn, x, front - 1.0)
			if map.road_clearance(Vector2(out.x, out.z)) > SHOP_ROAD:
				continue
			at.y = terrain.surface(Vector2(out.x, out.z)) + 0.05
			if at.y + SHOP_HEIGHT > base.y + size.y - 1.0:
				continue
			_add("shop", box, Build.street_mat("shop"), _box_t(at - Vector3(0, SHOP_BURIED, 0), turn, Vector3(w, SHOP_HEIGHT + SHOP_BURIED, SHOP_DEPTH)), stone)
			var roll: int = absi(hash(Vector3i(v, face, k) + Vector3i(roundi(base.x), 0, roundi(base.z))))
			if roll % 100 < 35:
				var slope := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -0.35) * Basis.from_scale(Vector3(w - 0.7, 0.05, 1.5))
				_add("awning", box, Build.street_mat("awning"), Transform3D(slope, at + _local(turn, 0.0, -0.85) + Vector3(0, 2.72, 0)), AWNINGS[(roll / 100) % AWNINGS.size()])
			elif roll % 100 < 50:
				_add("ad", box, Build.street_mat("ad"), _box_t(at + _local(turn, w / 2.0 - 0.3, -0.65) + Vector3(0, SHOP_HEIGHT + 0.2, 0), turn + PI / 2.0, Vector3(0.9, 1.8, 0.14)), Color.WHITE)
	if size.y > 24.0 and v % 3 == 0:
		var side: float = 1.0 if v % 2 == 0 else -1.0
		var tall: float = minf(14.0, size.y * 0.4)
		_add("ad", box, Build.street_mat("ad"), _box_t(base + _local(yaw, side * (size.x / 2.0 - tall / 4.0 - 1.0), -size.z / 2.0 - 0.25) + Vector3(0, 8.0, 0), yaw, Vector3(tall / 2.0, tall, 0.4)), Color.WHITE)


## Casa vieja de la zona roja: cornisa, balcones en cada planta y, en los bajos, escaparate oscuro.
## Uno de cada tres es un bar o club con su rótulo de neón y farolillos rojos a los lados de la puerta;
## otros llevan un letrero vertical de neón.
func _farol(base: Vector3, top: Vector3, yaw: float, size: Vector3, v: int, col: Color) -> void:
	var box: Mesh = _unit_box()
	var plain: Material = Build.facade_mat("plain")
	var glow: Material = Build.glow_mat()
	var front: float = -size.z / 2.0
	_add("roof_flat", box, plain, _box_t(top, yaw, Vector3(size.x + 0.5, 0.6, size.z + 0.5)), col.darkened(0.35))
	_add("door", box, plain, _box_t(base + _local(yaw, 0.0, front - 0.08), yaw, Vector3(size.x - 0.6, 3.2, 0.2)), Color(0.12, 0.1, 0.12))
	var floors: int = int((size.y - 3.5) / 3.0)
	for f: int in floors:  # balcones
		if (v + f) % 3 == 2 or (f == 0 and v % 3 == 0):  # los clubs, sin balcón encima del rótulo
			continue
		var y: float = 3.6 + f * 3.0
		var at: Vector3 = base + _local(yaw, 0.0, front - 0.5) + Vector3(0, y, 0)
		_add("balcony", box, plain, _box_t(at, yaw, Vector3(size.x * 0.55, 0.15, 1.0)), Color(0.55, 0.52, 0.5))
		_add("balcony", box, plain, _box_t(at + _local(yaw, 0.0, -0.45) + Vector3(0, 0.15, 0), yaw, Vector3(size.x * 0.55, 0.9, 0.06)), Color(0.15, 0.15, 0.16))
	var neon: Color = NEON[(v / 3) % NEON.size()]
	if v % 3 == 0:  # bar o club
		_add("neon", box, glow, _box_t(base + _local(yaw, 0.0, front - 0.3) + Vector3(0, 3.3, 0), yaw, Vector3(size.x * 0.8, 0.12, 0.12)), neon)
		for s: float in [-1.0, 1.0]:
			_add("neon", box, glow, _box_t(base + _local(yaw, s * (size.x / 2.0 - 0.9), front - 0.35) + Vector3(0, 2.3, 0), yaw, Vector3(0.32, 0.45, 0.32)), LANTERN)
		var l := Label3D.new()
		l.text = CLUB_NAMES[(v / 3) % CLUB_NAMES.size()]
		l.position = base + _local(yaw, 0.0, front - 0.3) + Vector3(0, 2.75, 0)
		l.rotation.y = yaw + PI
		# letra de hasta 0,9 m, más pequeña si el nombre no cabe entre los farolillos (≈0,62 de ancho por alto)
		l.pixel_size = minf(0.9, (size.x - 2.6) / (0.62 * l.text.length())) / 64.0
		l.font_size = 64
		l.outline_size = 12
		l.modulate = neon.lightened(0.3)
		l.outline_modulate = Color(neon.r, neon.g, neon.b, 0.6)
		l.shaded = false
		l.double_sided = false
		l.visibility_range_end = 350.0
		parent.add_child(l)
	elif v % 3 == 1 and size.y > 9.0:  # letrero vertical
		var at: Vector3 = base + _local(yaw, size.x / 2.0 - 0.6, front - 0.7) + Vector3(0, 4.0, 0)
		_add("neon", box, glow, _box_t(at, yaw, Vector3(0.18, minf(5.0, size.y - 5.0), 1.0)), neon)


## Bloque pobre de la zona de droga: grafitis a ras de suelo en la fachada y en los lados, y alguna
## ventana tapiada con tablones.
func _squalor(base: Vector3, yaw: float, size: Vector3, v: int) -> void:
	var box: Mesh = _unit_box()
	var plain: Material = Build.facade_mat("plain")
	var paints: Array[Color] = [Color(0.9, 0.2, 0.5), Color(0.2, 0.7, 0.9), Color(0.95, 0.8, 0.15), Color(0.3, 0.85, 0.35), Color(0.6, 0.3, 0.9), Color(0.95, 0.95, 0.95)]
	for k: int in 3 + v % 4:  # cada grafiti: una mancha y otra más pequeña de otro color encima
		var face: int = (v + k) % 3  # 0 la fachada; 1 y 2 los lados
		var w: float = 1.5 + float((v * 7 + k * 13) % 30) / 10.0
		var x: float = (float((v * 31 + k * 17) % 100) / 100.0 - 0.5) * (size.x if face == 0 else size.z) * 0.7
		var y: float = 0.6 + float((v + k * 5) % 9) / 10.0
		var tall: float = 0.9 + 0.1 * float(k % 3)
		var at: Vector3
		var s: Vector3
		var s2: Vector3
		if face == 0:
			at = base + _local(yaw, x, -size.z / 2.0 - 0.04)
			s = Vector3(w, tall, 0.04)
			s2 = Vector3(w * 0.6, tall * 0.35, 0.06)
		else:
			at = base + _local(yaw, (size.x / 2.0 + 0.04) * (1.0 if face == 1 else -1.0), x)
			s = Vector3(0.04, tall, w)
			s2 = Vector3(0.06, tall * 0.35, w * 0.6)
		_add("graffiti", box, plain, _box_t(at + Vector3(0, y, 0), yaw, s), paints[(v + k * 3) % paints.size()])
		_add("graffiti", box, plain, _box_t(at + Vector3(0, y + 0.25, 0), yaw, s2), paints[(v + k * 3 + 2) % paints.size()])
	var floors: int = maxi(int(size.y / 3.0), 1)
	for k: int in 1 + v % 3:  # ventanas tapiadas
		var f: int = (v + k * 2) % floors
		var x: float = (float((v * 13 + k * 29) % 100) / 100.0 - 0.5) * size.x * 0.75
		var at: Vector3 = base + _local(yaw, x, -size.z / 2.0 - 0.06) + Vector3(0, 1.2 + f * 3.0, 0)
		_add("graffiti", box, plain, _box_t(at, yaw, Vector3(1.6, 1.4, 0.08)), Color(0.4, 0.3, 0.2))


## Lado de los trozos en que se reparten las piezas (cada trozo, una llamada de dibujo: así la cámara
## no dibuja los que quedan fuera de la vista) y distancias de dibujo de los detalles.
const CHUNK: float = 500.0
const SMALL_RANGE: Dictionary = {"balcony": 700.0, "door": 450.0, "graffiti": 450.0, "prop": 450.0,
	"pool_edge": 900.0, "pool_water": 900.0, "roof_unit": 900.0, "container": 1500.0, "shop": 700.0, "awning": 350.0, "ad": 1200.0, "neon": 2000.0}


func _flush() -> void:
	for part: String in _parts:
		var entry: Dictionary = _parts[part]
		var ts: Array = entry["t"]
		var cs: Array = entry["c"]
		var groups: Dictionary = {}  # trozo → índices
		for k: int in ts.size():
			var o: Vector3 = (ts[k] as Transform3D).origin
			var key := Vector2i(floori(o.x / CHUNK), floori(o.z / CHUNK))
			if not groups.has(key):
				groups[key] = []  # (Array y no PackedInt32Array: este se copia al sacarlo del diccionario)
			(groups[key] as Array).append(k)
		for key: Vector2i in groups:
			var idx: Array = groups[key]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = entry["mesh"] as Mesh
			mm.instance_count = idx.size()
			for j: int in idx.size():
				mm.set_instance_transform(j, ts[int(idx[j])] as Transform3D)
				mm.set_instance_color(j, cs[int(idx[j])] as Color)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Buildings_%s_%d_%d" % [part, key.x, key.y]
			mmi.multimesh = mm
			mmi.material_override = entry["mat"] as Material
			if part in ["neon", "pool_water", "door", "prop", "shop"]:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if SMALL_RANGE.has(part):
				mmi.visibility_range_end = float(SMALL_RANGE[part])
				mmi.visibility_range_end_margin = 50.0
			parent.add_child(mmi)


static var _box_mesh: BoxMesh
static var _prism_mesh: ArrayMesh


static func _unit_box() -> BoxMesh:
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
	return _box_mesh


## Tejado a dos aguas de 1×1×1: la base en y = 0 y la cumbrera a lo largo del eje X.
static func _prism() -> ArrayMesh:
	if _prism_mesh != null:
		return _prism_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(-0.5, 0, -0.5)
	var b := Vector3(0.5, 0, -0.5)
	var c := Vector3(0.5, 0, 0.5)
	var d := Vector3(-0.5, 0, 0.5)
	var r0 := Vector3(-0.5, 1, 0)
	var r1 := Vector3(0.5, 1, 0)
	for tri: Array in [[a, b, r1], [a, r1, r0], [c, d, r0], [c, r0, r1], [a, r0, d], [b, c, r1]]:
		for p: Variant in tri:
			st.add_vertex(p as Vector3)
	st.generate_normals()
	_prism_mesh = st.commit()
	return _prism_mesh


# ---------------------------------------------------------------- edificios singulares

func _landmark(lm: Dictionary) -> void:
	var c: Vector2 = lm["pos"] as Vector2
	var w: float = float(lm["w"])
	var d: float = float(lm["d"])
	var yaw: float = front_yaw(map, c, float(lm["yaw"]), d)
	var base := Vector3(c.x, _base_y(c, yaw, w, d), c.y)
	var root := Node3D.new()
	root.name = "Landmark_" + str(lm["id"])
	root.position = base
	root.rotation.y = yaw
	parent.add_child(root)
	var kind: String = str(lm["kind"])
	var h: float = 12.0  # alto de la caja de colisión
	match kind:
		"catedral":
			_part(root, Vector3(w, 22, d), Vector3.ZERO, Color(0.78, 0.72, 0.6), "windows")
			var roof := MeshInstance3D.new()
			roof.mesh = _prism()
			roof.scale = Vector3(d + 1.0, 9.0, w + 1.0)
			roof.rotation.y = PI / 2.0
			roof.position.y = 22.0
			roof.material_override = Build.mat(Color(0.35, 0.33, 0.36))
			root.add_child(roof)
			for s: float in [-1.0, 1.0]:
				_part(root, Vector3(8, 46, 8), Vector3(s * (w / 2.0 - 4.0), 0, -d / 2.0 + 4.0), Color(0.8, 0.74, 0.62), "windows")
				Build.cyl(root, 4.6, 12.0, Vector3(s * (w / 2.0 - 4.0), 52.0, -d / 2.0 + 4.0), Color(0.3, 0.32, 0.35), Vector3.ZERO, 0.2)
			Build.cyl(root, 3.5, 0.4, Vector3(0, 15, -d / 2.0 - 0.2), Color(0.5, 0.3, 0.7), Vector3(PI / 2.0, 0, 0), -1.0, 1.5)
			h = 22.0
			for s: float in [-1.0, 1.0]:
				_collide(base + _local(yaw, s * (w / 2.0 - 4.0), -d / 2.0 + 4.0), yaw, Vector3(8, 52, 8))
		"casino":
			_part(root, Vector3(w, 18, d), Vector3.ZERO, Color(0.55, 0.12, 0.12), "plain")
			Build.sphere(root, 13.0, Vector3(0, 18, 0), Color(0.85, 0.7, 0.3)).scale = Vector3(1, 0.6, 1)
			_neon_frame(root, w, d, 18.0, Color(1.0, 0.8, 0.2))
			_sign(root, "CASINO", Vector3(0, 21, -d / 2.0 - 0.5), 9.0, Color(1.0, 0.85, 0.3))
			_part(root, Vector3(20, 0.6, 10), Vector3(0, 6, -d / 2.0 - 5.0), Color(0.85, 0.7, 0.3), "plain")
			h = 18.0
		"hotel_alto":
			_part(root, Vector3(w, 78, d), Vector3.ZERO, Color(0.85, 0.9, 0.95), "glass")
			_neon_frame(root, w, d, 78.0, Color(0.2, 0.9, 1.0))
			_sign(root, "HOTEL", Vector3(0, 74, -d / 2.0 - 0.5), 6.0, Color(0.3, 0.95, 1.0))
			h = 78.0
		"hospital":
			_part(root, Vector3(w, 24, d), Vector3.ZERO, Color(0.95, 0.95, 0.95), "windows")
			_part(root, Vector3(3, 10, 0.4), Vector3(0, 9, -d / 2.0 - 0.2), Color(0.85, 0.1, 0.1), "plain")
			_part(root, Vector3(10, 3, 0.4), Vector3(0, 12.5, -d / 2.0 - 0.2), Color(0.85, 0.1, 0.1), "plain")
			Build.cyl(root, 7.0, 0.3, Vector3(0, 24.2, 4), Color(0.25, 0.5, 0.3))
			_sign(root, "HOSPITAL", Vector3(0, 20, -d / 2.0 - 0.5), 5.0, Color(1, 1, 1))
			h = 24.0
		"comisaria":
			_part(root, Vector3(w, 14, d), Vector3.ZERO, Color(0.72, 0.76, 0.82), "windows")
			_part(root, Vector3(w + 0.2, 1.4, d + 0.2), Vector3(0, 4, 0), Color(0.12, 0.25, 0.6), "plain")
			_sign(root, "POLICÍA", Vector3(0, 11, -d / 2.0 - 0.5), 4.5, Color(0.6, 0.8, 1.0))
			h = 14.0
		"banco":
			_part(root, Vector3(w, 22, d), Vector3.ZERO, Color(0.85, 0.82, 0.75), "windows")
			for k: int in 6:
				Build.cyl(root, 0.8, 12.0, Vector3(-w / 2.0 + 3.0 + k * (w - 6.0) / 5.0, 6.0, -d / 2.0 - 2.0), Color(0.9, 0.88, 0.82))
			_part(root, Vector3(w, 1.5, 4.5), Vector3(0, 12, -d / 2.0 - 1.5), Color(0.88, 0.85, 0.78), "plain")
			_sign(root, "BANCO", Vector3(0, 14.5, -d / 2.0 - 3.9), 4.0, Color(1, 0.9, 0.6))
			h = 22.0
		"estacion":
			_part(root, Vector3(w, 12, d), Vector3.ZERO, Color(0.72, 0.55, 0.42), "windows")
			var arch: MeshInstance3D = Build.cyl(root, d * 0.55, w + 2.0, Vector3(0, 12, 0), Color(0.45, 0.55, 0.6), Vector3(0, 0, PI / 2.0))
			arch.scale = Vector3(1, 1, 0.45)
			_sign(root, "ESTACIÓN", Vector3(0, 9.5, -d / 2.0 - 0.5), 4.0, Color(1, 1, 1))
		"centro_comercial":
			_part(root, Vector3(w, 14, d), Vector3.ZERO, Color(0.82, 0.8, 0.78), "plain")
			_part(root, Vector3(w * 0.6, 9, 0.5), Vector3(0, 0, -d / 2.0 - 0.2), Color(0.4, 0.55, 0.7), "glass")
			_sign(root, "CENTRO COMERCIAL" if str(lm["id"]) != "bahia" else "CENTRO COMERCIAL BAHÍA", Vector3(0, 11, -d / 2.0 - 0.5), 4.0, Color(1.0, 0.4, 0.3))
			h = 14.0
		"motel":
			_part(root, Vector3(w, 6.5, d), Vector3.ZERO, Color(0.78, 0.66, 0.5), "windows")
			Build.cyl(root, 0.3, 9.0, Vector3(w / 2.0 + 4.0, 4.5, -d / 2.0 - 4.0), Color(0.3, 0.3, 0.3))
			_sign(root, "MOTEL", Vector3(w / 2.0 + 4.0, 10.0, -d / 2.0 - 4.0), 5.0, Color(1.0, 0.3, 0.6))
		"gasolinera":
			_part(root, Vector3(10, 4, 8), Vector3(0, 0, d / 2.0 - 4.0), Color(0.9, 0.9, 0.88), "plain")
			_part(root, Vector3(w, 0.8, d * 0.55), Vector3(0, 5.5, -d * 0.15), Color(0.85, 0.25, 0.15), "plain")
			for s: float in [-1.0, 1.0]:
				for t: float in [-1.0, 1.0]:
					Build.cyl(root, 0.25, 5.5, Vector3(s * w * 0.35, 2.75, -d * 0.15 + t * d * 0.18), Color(0.8, 0.8, 0.8))
				_part(root, Vector3(0.8, 1.6, 0.6), Vector3(s * w * 0.18, 0, -d * 0.15), Color(0.2, 0.4, 0.7), "plain")
			_sign(root, "GASOLINERA", Vector3(0, 7.0, -d * 0.15 - d * 0.28), 3.0, Color(1, 1, 1))
			_collide(base + _local(yaw, 0.0, d / 2.0 - 4.0), yaw, Vector3(10, 4, 8))  # solo la tienda: bajo la marquesina se pasa
			return
		"grua":
			var yellow := Color(0.92, 0.7, 0.12)
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					_part(root, Vector3(1.2, 34, 1.2), Vector3(sx * (w / 2.0 - 1.0), 0, sz * (d / 2.0 - 1.0)), yellow, "plain")
			_part(root, Vector3(w, 2.5, d), Vector3(0, 34, 0), yellow, "plain")
			_part(root, Vector3(3, 2, 70), Vector3(0, 33, d / 2.0 + 27.0), yellow, "plain")  # pluma sobre el agua
			_part(root, Vector3(3, 2, 22), Vector3(0, 33, -d / 2.0 - 9.0), yellow, "plain")  # contrapeso
			_part(root, Vector3(5, 4, 6), Vector3(0, 30, 6), Color(0.85, 0.85, 0.82), "plain")  # cabina
			_part(root, Vector3(0.3, 18, 0.3), Vector3(0, 15, d / 2.0 + 38.0), Color(0.2, 0.2, 0.2), "plain")  # cable
			_collide(base, yaw, Vector3(w, 6.0, d))
			return
		"mercado":
			_part(root, Vector3(w, 9, d), Vector3.ZERO, Color(0.7, 0.62, 0.5), "windows")
			var vault: MeshInstance3D = Build.cyl(root, w * 0.5, d + 1.0, Vector3(0, 9, 0), Color(0.45, 0.5, 0.48), Vector3(PI / 2.0, 0, 0))
			vault.scale = Vector3(1, 1, 0.3)
			_sign(root, "MERCADO", Vector3(0, 7.5, -d / 2.0 - 0.5), 4.0, Color(1, 0.95, 0.8))
		_:
			if not _landmark_more(root, kind, str(lm["id"]), base, yaw, w, d):
				push_warning("edificio singular sin modelo: " + kind)
			return
	_collide(base, yaw, Vector3(w, h, d))


## Los singulares de Puerto Brisa (fase 5 de M9). Cada uno pone su colisión. Devuelve si conoce el tipo.
func _landmark_more(root: Node3D, kind: String, id: String, base: Vector3, yaw: float, w: float, d: float) -> bool:
	match kind:
		"ayuntamiento":
			var stone := Color(0.86, 0.8, 0.66)
			_part(root, Vector3(w, 16, d), Vector3.ZERO, stone, "windows")
			_part(root, Vector3(w + 0.6, 1.2, d + 0.6), Vector3(0, 16, 0), stone.darkened(0.2), "plain")
			for k: int in 8:  # pórtico
				Build.cyl(root, 0.7, 7.0, Vector3(-w * 0.35 + k * w * 0.1, 3.5, -d / 2.0 - 2.5), Color(0.92, 0.9, 0.84))
			_part(root, Vector3(w * 0.8, 1.0, 4.0), Vector3(0, 7, -d / 2.0 - 2.0), stone, "plain")
			_part(root, Vector3(9, 32, 9), Vector3(0, 0, 0), stone.lightened(0.05), "windows")  # torre del reloj
			_part(root, Vector3(10, 1.0, 10), Vector3(0, 32, 0), stone.darkened(0.2), "plain")
			Build.cyl(root, 2.6, 0.3, Vector3(0, 27, -4.6), Color(0.96, 0.96, 0.92), Vector3(PI / 2.0, 0, 0))
			Build.box(root, Vector3(0.2, 2.0, 0.1), Vector3(0, 27.6, -4.8), Color(0.1, 0.1, 0.1))
			Build.box(root, Vector3(1.4, 0.2, 0.1), Vector3(0.5, 27, -4.8), Color(0.1, 0.1, 0.1))
			Build.cyl(root, 0.08, 7.0, Vector3(0, 36.5, 0), Color(0.8, 0.8, 0.8))
			Build.box(root, Vector3(2.4, 1.5, 0.05), Vector3(1.3, 39, 0), Color(0.15, 0.45, 0.75))
			_sign(root, "AYUNTAMIENTO", Vector3(0, 12.5, -d / 2.0 - 0.5), 4.0, Color(1, 0.95, 0.8))
			_collide(base, yaw, Vector3(w, 17, d))
			_collide(base, yaw, Vector3(9, 33, 9))
		"rascacielos":
			var blue := Color(0.55, 0.7, 0.85)
			_part(root, Vector3(w, 120, d), Vector3.ZERO, blue, "glass")
			_part(root, Vector3(w * 0.72, 34, d * 0.72), Vector3(0, 120, 0), blue.lightened(0.1), "glass")
			_part(root, Vector3(w * 0.4, 6, d * 0.4), Vector3(0, 154, 0), Color(0.3, 0.32, 0.36), "plain")
			Build.cyl(root, 0.3, 30.0, Vector3(0, 175, 0), Color(0.8, 0.8, 0.82), Vector3.ZERO, 0.05)
			Build.sphere(root, 0.6, Vector3(0, 190.5, 0), Color(1.0, 0.15, 0.1), 4.0)
			_neon_frame(root, w * 0.72, d * 0.72, 154.0, Color(0.3, 0.8, 1.0))
			_sign(root, "TORRE BRISA", Vector3(0, 146, -d * 0.36 - 0.5), 9.0, Color(0.85, 0.95, 1.0))
			_collide(base, yaw, Vector3(w, 120, d))
			_collide(base + Vector3(0, 120, 0), yaw, Vector3(w * 0.72, 40, d * 0.72))
		"museo":
			_part(root, Vector3(w, 10, d), Vector3.ZERO, Color(0.95, 0.95, 0.93), "plain")
			var top := _part(root, Vector3(w * 0.6, 9, d * 0.7), Vector3(w * 0.12, 10, 0), Color(0.9, 0.9, 0.88), "plain")
			top.rotation.y = 0.18
			_part(root, Vector3(w * 0.4, 8, 0.5), Vector3(-w * 0.2, 0, -d / 2.0 - 0.3), Color(0.4, 0.55, 0.65), "glass")
			_part(root, Vector3(w + 4.0, 0.4, 10), Vector3(0, 0, -d / 2.0 - 5.0), Color(0.75, 0.73, 0.7), "plain")
			_sign(root, "MUSEO DE LA RIBERA", Vector3(w * 0.15, 8.5, -d / 2.0 - 0.5), 3.5, Color(0.15, 0.15, 0.18))
			_collide(base, yaw, Vector3(w, 19, d))
		"universidad":
			var brick := Color(0.66, 0.38, 0.28)
			_part(root, Vector3(w, 16, d), Vector3.ZERO, brick, "windows")
			_part(root, Vector3(18, 22, d + 6), Vector3.ZERO, brick.lightened(0.1), "windows")
			_part(root, Vector3(20, 1.0, d + 8), Vector3(0, 22, 0), Color(0.4, 0.36, 0.34), "plain")
			for k: int in 4:
				Build.cyl(root, 0.6, 9.0, Vector3(-6.0 + k * 4.0, 4.5, -d / 2.0 - 4.0), Color(0.92, 0.9, 0.84))
			_sign(root, "UNIVERSIDAD", Vector3(0, 17.5, -d / 2.0 - 3.6), 4.0, Color(1, 0.95, 0.85))
			_collide(base, yaw, Vector3(w, 16, d))
			_collide(base, yaw, Vector3(18, 23, d + 6))
		"ferris":
			_part(root, Vector3(w, 9, d), Vector3.ZERO, Color(0.5, 0.65, 0.75), "glass")
			var roof: MeshInstance3D = Build.cyl(root, d * 0.6, w + 6.0, Vector3(0, 9, 0), Color(0.92, 0.92, 0.9), Vector3(0, 0, PI / 2.0))
			roof.scale = Vector3(1, 1, 0.25)
			_sign(root, "TERMINAL DE FERRIS", Vector3(0, 7, -d / 2.0 - 0.5), 4.0, Color(0.1, 0.25, 0.5))
			_collide(base, yaw, Vector3(w, 12, d))
		"central":
			var grey := Color(0.6, 0.6, 0.6)
			_part(root, Vector3(w, 22, d), Vector3.ZERO, grey, "plain")
			_part(root, Vector3(w * 0.4, 12, d * 0.5), Vector3(-w * 0.3, 22, 0), grey.darkened(0.15), "plain")
			for s: float in [-1.0, 1.0]:
				var at := Vector3(w * 0.2 * s + w * 0.1, 0, d * 0.25)
				Build.cyl(root, 3.2, 80.0, at + Vector3(0, 40, 0), Color(0.75, 0.73, 0.7), Vector3.ZERO, 2.4)
				for b: int in 2:
					Build.cyl(root, 2.55 - b * 0.05, 3.0, at + Vector3(0, 71.5 + b * 6.0, 0), Color(0.85, 0.15, 0.1))
				_collide(base + _local(yaw, at.x, at.z), yaw, Vector3(5.5, 80, 5.5))
			_sign(root, "CENTRAL TÉRMICA", Vector3(0, 18, -d / 2.0 - 0.5), 4.0, Color(1, 1, 1))
			_collide(base, yaw, Vector3(w, 22, d))
		"concesionario":
			_part(root, Vector3(w, 8, d), Vector3.ZERO, Color(0.6, 0.72, 0.8), "glass")
			_part(root, Vector3(w + 1.0, 1.4, d + 1.0), Vector3(0, 8, 0), Color(0.85, 0.15, 0.15), "plain")
			_part(root, Vector3(w * 0.4, 6, 14), Vector3(w * 0.3, 0, d / 2.0 + 7.0), Color(0.75, 0.75, 0.75), "plain")  # taller
			_sign(root, "CONCESIONARIO · TALLER", Vector3(0, 8.7, -d / 2.0 - 0.6), 3.0, Color(1, 1, 1))
			_collide(base, yaw, Vector3(w, 9.4, d))
			_collide(base + _local(yaw, w * 0.3, d / 2.0 + 7.0), yaw, Vector3(w * 0.4, 6, 14))
		"bomberos":
			var brick := Color(0.7, 0.36, 0.28)
			_part(root, Vector3(w, 11, d), Vector3.ZERO, brick, "windows")
			for k: int in 3:
				_part(root, Vector3(w * 0.22, 6, 0.3), Vector3(-w * 0.3 + k * w * 0.3, 0, -d / 2.0 - 0.15), Color(0.85, 0.12, 0.1), "plain")
			_part(root, Vector3(6, 22, 6), Vector3(w / 2.0 - 3.0, 0, d / 2.0 - 3.0), brick.darkened(0.1), "plain")  # torre de mangueras
			_sign(root, "BOMBEROS", Vector3(0, 8.5, -d / 2.0 - 0.5), 4.0, Color(1, 0.9, 0.3))
			_collide(base, yaw, Vector3(w, 11, d))
			_collide(base + _local(yaw, w / 2.0 - 3.0, d / 2.0 - 3.0), yaw, Vector3(6, 22, 6))
		"autobuses":
			_part(root, Vector3(w, 7, d * 0.3), Vector3(0, 0, d * 0.35), Color(0.8, 0.78, 0.72), "windows")
			_part(root, Vector3(w, 0.7, d * 0.7), Vector3(0, 5.6, -d * 0.15), Color(0.2, 0.45, 0.35), "plain")
			for k: int in 5:
				for t: float in [-0.35, 0.05]:
					Build.cyl(root, 0.25, 5.6, Vector3(-w * 0.4 + k * w * 0.2, 2.8, d * t), Color(0.75, 0.75, 0.75))
			_sign(root, "ESTACIÓN DE AUTOBUSES", Vector3(0, 6.9, -d * 0.5 - 0.3), 3.5, Color(1, 1, 1))
			_collide(base + _local(yaw, 0.0, d * 0.35), yaw, Vector3(w, 7, d * 0.3))
		"armeria":
			_part(root, Vector3(w, 5, d), Vector3.ZERO, Color(0.3, 0.3, 0.3), "plain")
			_part(root, Vector3(w * 0.6, 2.5, 0.2), Vector3(-w * 0.1, 0.5, -d / 2.0 - 0.1), Color(0.15, 0.2, 0.22), "glass")
			for k: int in 6:  # rejas
				Build.box(root, Vector3(0.08, 2.7, 0.08), Vector3(-w * 0.35 + k * w * 0.1, 1.85, -d / 2.0 - 0.3), Color(0.12, 0.12, 0.12))
			_sign(root, "ARMERÍA", Vector3(0, 4.2, -d / 2.0 - 0.4), 2.5, Color(1, 0.25, 0.2))
			_collide(base, yaw, Vector3(w, 5, d))
		_:
			return false
	return true


## Giro de un singular para que su fachada (-Z local) dé a la calle: el del mapa o media vuelta
## (la planta no cambia), el que deje el centro de la fachada más cerca de una calzada.
static func front_yaw(m: CityMap, c: Vector2, yaw: float, d: float) -> float:
	var best: float = yaw
	var best_gap: float = INF
	for y: float in [yaw, yaw + PI]:
		var front: Vector3 = Basis(Vector3.UP, y) * Vector3(0, 0, -d / 2.0)
		var gap: float = m.road_clearance(c + Vector2(front.x, front.z))
		if gap < best_gap - 0.5:
			best_gap = gap
			best = y
	return best


## Los detalles de un singular (columnas, rótulos, reloj, farolas…) solo se dibujan de cerca;
## las piezas grandes, de lejos también (se ven por encima de la ciudad).
const DETAIL_SIZE: float = 15.0
const DETAIL_RANGE: float = 600.0


static func _limit_details(node: Node) -> void:
	for c: Node in node.get_children():
		var g: GeometryInstance3D = c as GeometryInstance3D
		if g != null:
			var big: bool = false
			var mi: MeshInstance3D = g as MeshInstance3D
			if mi != null and mi.mesh != null:
				var s: Vector3 = mi.mesh.get_aabb().size * mi.scale
				big = maxf(s.x, maxf(s.y, s.z)) >= DETAIL_SIZE
			if not big:
				g.visibility_range_end = DETAIL_RANGE
				g.visibility_range_end_margin = 50.0
		_limit_details(c)


## Bloque con la base en `at` (local al edificio singular) y su material de fachada.
func _part(root: Node3D, size: Vector3, at: Vector3, color: Color, facade: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Build.facade_part_mat(facade, color)
	mi.position = at + Vector3(0, size.y / 2.0, 0)
	root.add_child(mi)
	return mi


func _neon_frame(root: Node3D, w: float, d: float, h: float, color: Color) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	for s: float in [-1.0, 1.0]:
		for t: float in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.4, h, 0.4)
			mi.mesh = bm
			mi.material_override = m
			mi.position = Vector3(s * (w / 2.0 + 0.2), h / 2.0, t * (d / 2.0 + 0.2))
			root.add_child(mi)


func _sign(root: Node3D, text: String, at: Vector3, size: float, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.position = at
	l.rotation.y = PI  # el texto mira hacia -Z (la fachada)
	l.pixel_size = size / 64.0
	l.font_size = 64
	l.outline_size = 10
	l.modulate = color
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.shaded = false
	l.double_sided = false  # desde detrás no se ve (ni se lee al revés)
	root.add_child(l)
