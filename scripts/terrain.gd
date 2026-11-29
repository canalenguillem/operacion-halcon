class_name Terrain
extends RefCounted
## Relieve de la isla en una rejilla de `CELL` metros. El terreno natural viene del mapa
## (`CityMap.relief_at`); junto a cada calle el suelo se lleva a la altura de la calzada (desmonte o
## terraplén con su talud). Orillas en pendiente hacia el mar y el río, malla en trozos con colores
## por vértice y colisión `HeightMapShape3D`. Los islotes no van aquí (ver `CityBuilder`).

const CELL: float = 10.0
## Margen de mar alrededor de la isla que cubre la rejilla.
const MARGIN: float = 150.0
## Cuánto se ensancha la tierra hacia el agua (para que la pendiente de la orilla caiga fuera
## de las calles y los barrios, que llegan justo hasta la costa).
const SHORE_PAD: float = 7.0
## Pasadas de suavizado (quitan los escalones donde se juntan los taludes de dos calles).
const SMOOTH_PASSES: int = 2
## Talud de los desmontes y terraplenes: metros en horizontal por cada metro de altura, y el mínimo.
const BANK_RUN: float = 1.6
const BANK_MIN: float = 7.0
## Arcén llano entre la acera y el talud: algo menos de una celda, porque los triángulos de la malla
## empiezan a subir desde el último vértice llano (si no, el talud se mete en la calzada).
const SHOULDER: float = 9.0
## Lado (en celdas) de cada trozo de la malla.
const CHUNK: int = 64

var map: CityMap
## Esquina noroeste de la rejilla y su tamaño en vértices.
var origin: Vector2 = Vector2.ZERO
var cols: int = 0
var rows: int = 0
var heights: PackedFloat32Array = PackedFloat32Array()
var land: PackedByteArray = PackedByteArray()
## Vértices bajo una calzada o su acera: el suavizado no los toca (así quedan justo a la altura de
## la calle y el tablero de los puentes no deja canto).
var paved: PackedByteArray = PackedByteArray()


func _init(m: CityMap) -> void:
	map = m
	var r: Rect2 = m.island_bounds().grow(MARGIN)
	origin = (r.position / CELL).floor() * CELL
	cols = ceili(r.size.x / CELL) + 2
	rows = ceili(r.size.y / CELL) + 2


## Altura del suelo firme: la natural, pero junto a cada calle a la altura de su calzada, con un
## talud que se alarga cuanto más alto sea el desmonte o el terraplén.
func ground_height(p: Vector2) -> float:
	var raw: float = map.relief_at(p)
	var near: Array = map.closest_road(p, 90.0)
	if near.is_empty():
		return raw
	var i: int = near[0]
	var q: Vector2 = near[1]
	var road: float = map.road_y(i, q)
	var edge: float = map.width(i) / 2.0 + map.sidewalk + SHOULDER
	var run: float = maxf(BANK_MIN, absf(raw - road) * BANK_RUN)
	var t: float = smoothstep(edge + run, edge, p.distance_to(q))
	return lerpf(raw, road, t)


## ¿Está el punto bajo una calzada o su acera?
func _is_paved(p: Vector2) -> bool:
	var near: Array = map.closest_road(p, 30.0)
	if near.is_empty():
		return false
	var i: int = near[0]
	return p.distance_to(near[1] as Vector2) < map.width(i) / 2.0 + map.sidewalk + 0.5


func build() -> void:
	heights.resize(cols * rows)
	land.resize(cols * rows)
	paved.resize(cols * rows)
	var river: PackedVector2Array = map.river_polygon()
	for row: int in rows:
		var z: float = origin.y + row * CELL
		var land_iv: Array[Vector2] = []
		for dz: float in [-SHORE_PAD, 0.0, SHORE_PAD]:
			land_iv.append_array(_intervals(map.island, z + dz, SHORE_PAD))
			for pier: PackedVector2Array in map.piers:
				land_iv.append_array(_intervals(pier, z + dz, SHORE_PAD))
		var river_iv: Array[Vector2] = _intervals(river, z, -SHORE_PAD)
		for col: int in cols:
			var x: float = origin.x + col * CELL
			var is_land: bool = _inside(land_iv, x) and not _inside(river_iv, x)
			var k: int = row * cols + col
			land[k] = 1 if is_land else 0
			heights[k] = ground_height(Vector2(x, z)) if is_land else CityBuilder.FLOOR_Y
			paved[k] = 1 if is_land and _is_paved(Vector2(x, z)) else 0
			if paved[k] == 1:  # bajo las calles, a la altura de la más baja (no asoma por ninguna)
				heights[k] = minf(heights[k], map.paved_height(Vector2(x, z), 0.5))
	_flatten_roundabouts()
	_dig_underpasses()
	_smooth(SMOOTH_PASSES)


## Bajo cada paso elevado, el suelo queda a la altura de la calle de abajo hasta una celda más allá
## de su acera (si no, el talud del terraplén se mete en los carriles; los muros tapan el escalón).
func _dig_underpasses() -> void:
	for o: Dictionary in map.overpasses:
		var x: Vector2 = o["at"]
		var up: int = o["upper"]
		var lo: int = o["lower"]
		var reach_lo: float = map.width(lo) / 2.0 + map.sidewalk + CELL * 1.2
		var reach_up: float = map.width(up) / 2.0 + map.sidewalk + CELL * 1.5
		var r: float = reach_lo + reach_up + CELL * 3.0
		for row: int in range(maxi(0, floori((x.y - r - origin.y) / CELL)), mini(rows, ceili((x.y + r - origin.y) / CELL) + 1)):
			for col: int in range(maxi(0, floori((x.x - r - origin.x) / CELL)), mini(cols, ceili((x.x + r - origin.x) / CELL) + 1)):
				var k: int = row * cols + col
				if land[k] == 0:
					continue
				var p := Vector2(origin.x + col * CELL, origin.y + row * CELL)
				var ql: Vector2 = Geometry2D.get_closest_point_to_segment(p, map.road_start(lo), map.road_end(lo))
				var qu: Vector2 = Geometry2D.get_closest_point_to_segment(p, map.road_start(up), map.road_end(up))
				if p.distance_to(ql) < reach_lo and p.distance_to(qu) < reach_up:
					heights[k] = minf(heights[k], map.road_y(lo, ql))
					paved[k] = 1


## Dentro de las rotondas y las plazas el suelo queda a la altura de su anillo (si no, asoma por
## encima de la isleta).
func _flatten_roundabouts() -> void:
	for rb: Dictionary in map.roundabouts:
		var y: float = map.roundabout_y(rb)
		if is_nan(y):
			continue
		var c: Vector2 = rb["center"]
		var r: float = rb["radius"]
		for row: int in range(maxi(0, floori((c.y - r - origin.y) / CELL)), mini(rows, ceili((c.y + r - origin.y) / CELL) + 1)):
			for col: int in range(maxi(0, floori((c.x - r - origin.x) / CELL)), mini(cols, ceili((c.x + r - origin.x) / CELL) + 1)):
				var k: int = row * cols + col
				if land[k] == 1 and Vector2(origin.x + col * CELL, origin.y + row * CELL).distance_to(c) < r:
					heights[k] = minf(heights[k], y)
					paved[k] = 1


## Promedia cada vértice de tierra con sus vecinos: quita los escalones que quedan donde
## se juntan los taludes de dos calles a distinta altura.
func _smooth(passes: int) -> void:
	for p: int in passes:
		var out: PackedFloat32Array = heights.duplicate()
		for row: int in range(1, rows - 1):
			for col: int in range(1, cols - 1):
				var k: int = row * cols + col
				if land[k] == 0 or paved[k] == 1:
					continue
				var sum: float = heights[k] * 4.0
				var count: float = 4.0
				for o: int in [k - 1, k + 1, k - cols, k + cols]:
					if land[o] == 1:
						sum += heights[o]
						count += 1.0
				out[k] = sum / count
		heights = out


## Altura de la superficie de la malla en un punto (la misma interpolación que sus triángulos).
func sample(p: Vector2) -> float:
	var fx: float = (p.x - origin.x) / CELL
	var fz: float = (p.y - origin.y) / CELL
	var col: int = clampi(floori(fx), 0, cols - 2)
	var row: int = clampi(floori(fz), 0, rows - 2)
	var u: float = clampf(fx - col, 0.0, 1.0)
	var v: float = clampf(fz - row, 0.0, 1.0)
	var h00: float = heights[row * cols + col]
	var h10: float = heights[row * cols + col + 1]
	var h01: float = heights[(row + 1) * cols + col]
	var h11: float = heights[(row + 1) * cols + col + 1]
	if u + v <= 1.0:  # triángulo (00, 10, 01)
		return h00 + (h10 - h00) * u + (h01 - h00) * v
	return h11 + (h01 - h11) * (1.0 - u) + (h10 - h11) * (1.0 - v)


## Altura a la que se apoya lo que va sobre el suelo (sin hundirse hacia la orilla).
func surface(p: Vector2) -> float:
	return maxf(sample(p), 0.0)


## Tramos [x0, x1] de la fila `z` dentro del polígono, ensanchados (o encogidos si pad < 0).
static func _intervals(poly: PackedVector2Array, z: float, pad: float) -> Array[Vector2]:
	var xs: Array[float] = []
	var n: int = poly.size()
	for i: int in n:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % n]
		if (a.y > z) != (b.y > z):
			xs.append(a.x + (z - a.y) * (b.x - a.x) / (b.y - a.y))
	xs.sort()
	var out: Array[Vector2] = []
	for i: int in range(0, xs.size() - 1, 2):
		if xs[i + 1] - xs[i] + pad * 2.0 > 0.0:
			out.append(Vector2(xs[i] - pad, xs[i + 1] + pad))
	return out


static func _inside(iv: Array[Vector2], x: float) -> bool:
	for r: Vector2 in iv:
		if x >= r.x and x <= r.y:
			return true
	return false


# ---------------------------------------------------------------- malla y colisión

func make_node() -> Node3D:
	var root := Node3D.new()
	root.name = "Terrain"
	var mat: StandardMaterial3D = _material()
	var colors: PackedColorArray = _colors()
	for r0: int in range(0, rows - 1, CHUNK):
		for c0: int in range(0, cols - 1, CHUNK):
			var mesh: ArrayMesh = _chunk(c0, r0, mini(c0 + CHUNK, cols - 1), mini(r0 + CHUNK, rows - 1), colors)
			if mesh == null:
				continue
			var mi := MeshInstance3D.new()
			mi.name = "TerrainMesh_%d_%d" % [c0 / CHUNK, r0 / CHUNK]
			mi.mesh = mesh
			mi.material_override = mat
			root.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	var shape := HeightMapShape3D.new()
	shape.map_width = cols
	shape.map_depth = rows
	var data := PackedFloat32Array()
	data.resize(heights.size())
	for k: int in heights.size():
		data[k] = heights[k] / CELL  # la forma se escala por CELL en los tres ejes
	shape.map_data = data
	var col := CollisionShape3D.new()
	col.shape = shape
	col.scale = Vector3.ONE * CELL
	col.position = Vector3(origin.x + (cols - 1) * CELL / 2.0, 0.0, origin.y + (rows - 1) * CELL / 2.0)
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.add_child(col)
	root.add_child(body)
	return root


## Color de cada vértice: hierba o matorral según el ruido, tierra en las laderas, roca arriba,
## arena en la orilla, la playa y el fondo del embalse, y verde de marisma.
func _colors() -> PackedColorArray:
	var colors := PackedColorArray()
	colors.resize(cols * rows)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.004
	noise.seed = 5
	var golf: PackedVector2Array = map.zones.get("golf", PackedVector2Array()) as PackedVector2Array
	var golf_box: Rect2 = _bbox(golf)
	var marsh: PackedVector2Array = map.zones.get("marismas", PackedVector2Array()) as PackedVector2Array
	var marsh_box: Rect2 = _bbox(marsh)
	var beach_boxes: Array[Rect2] = []
	for b: PackedVector2Array in map.beaches:
		beach_boxes.append(_bbox(b))
	# suelo de los barrios (el color del terreno, que sigue las cuestas)
	var ground_polys: Array[PackedVector2Array] = []
	var ground_boxes: Array[Rect2] = []
	var ground_cols: Array[Color] = []
	for d: Dictionary in map.districts:
		var style: String = str(d["style"])
		if CityBuilder.DISTRICT_GROUND.has(style):
			ground_polys.append(d["poly"] as PackedVector2Array)
			ground_boxes.append(_bbox(d["poly"] as PackedVector2Array))
			ground_cols.append(CityBuilder.DISTRICT_GROUND[style] as Color)
	for row: int in rows:
		for col: int in cols:
			var k: int = row * cols + col
			var x: float = origin.x + col * CELL
			var z: float = origin.y + row * CELL
			var h: float = heights[k]
			var p := Vector2(x, z)
			var ny: float = _normal(col, row).y
			var n: float = noise.get_noise_2d(x, z) * 0.5 + 0.5
			var c: Color = Color(0.25, 0.38, 0.18).lerp(Color(0.47, 0.5, 0.28), n)
			if land[k] == 0 or h < -0.3:
				c = Color(0.62, 0.57, 0.42)  # arena y fondo de la orilla
			elif _in_lake(p):
				c = Color(0.55, 0.5, 0.38)
			elif _in_beach(p, beach_boxes):
				c = Color(0.86, 0.78, 0.58)
			elif golf_box.has_point(p) and Geometry2D.is_point_in_polygon(p, golf):
				c = Color(0.3, 0.55, 0.22) if fmod(x + z, 40.0) < 20.0 else Color(0.27, 0.5, 0.2)
			elif marsh_box.has_point(p) and Geometry2D.is_point_in_polygon(p, marsh):
				c = Color(0.36, 0.45, 0.28).lerp(Color(0.5, 0.52, 0.36), n)
			else:
				for g: int in ground_polys.size():
					if ground_boxes[g].has_point(p) and Geometry2D.is_point_in_polygon(p, ground_polys[g]):
						c = ground_cols[g].lerp(c, 0.15)
						break
				if h > 160.0:
					c = c.lerp(Color(0.5, 0.47, 0.42), smoothstep(160.0, 300.0, h))  # roca en la sierra
				if ny < 0.9:
					c = c.lerp(Color(0.45, 0.4, 0.33), smoothstep(0.9, 0.75, ny))  # ladera empinada: tierra
			colors[k] = c
	return colors


func _in_beach(p: Vector2, boxes: Array[Rect2]) -> bool:
	for i: int in map.beaches.size():
		if boxes[i].has_point(p) and Geometry2D.is_point_in_polygon(p, map.beaches[i]):
			return true
	return false


func _in_lake(p: Vector2) -> bool:
	for l: Dictionary in map.lakes:
		if Geometry2D.is_point_in_polygon(p, l["poly"] as PackedVector2Array):
			return true
	return false


func _normal(col: int, row: int) -> Vector3:
	var k: int = row * cols + col
	var h: float = heights[k]
	var hl: float = heights[k - 1] if col > 0 else h
	var hr: float = heights[k + 1] if col < cols - 1 else h
	var hu: float = heights[k - cols] if row > 0 else h
	var hd: float = heights[k + cols] if row < rows - 1 else h
	return Vector3(hl - hr, 2.0 * CELL, hu - hd).normalized()


## Malla de las celdas [c0, c1) × [r0, r1); null si todo es fondo del mar.
func _chunk(c0: int, r0: int, c1: int, r1: int, colors: PackedColorArray) -> ArrayMesh:
	var w: int = c1 - c0 + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols_out := PackedColorArray()
	for row: int in range(r0, r1 + 1):
		for col: int in range(c0, c1 + 1):
			var k: int = row * cols + col
			verts.append(Vector3(origin.x + col * CELL, heights[k], origin.y + row * CELL))
			normals.append(_normal(col, row))
			cols_out.append(colors[k])
	var idx := PackedInt32Array()
	for row: int in range(r0, r1):
		for col: int in range(c0, c1):
			var k: int = row * cols + col
			if land[k] + land[k + 1] + land[k + cols] + land[k + cols + 1] == 0:
				continue  # fondo del mar: no se ve
			var a: int = (row - r0) * w + (col - c0)
			idx.append_array([a, a + 1, a + w, a + w + 1, a + w, a + 1])
	if idx.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = cols_out
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _material() -> StandardMaterial3D:
	var detail := NoiseTexture2D.new()
	detail.width = 256
	detail.height = 256
	detail.seamless = true
	var dn := FastNoiseLite.new()
	dn.frequency = 0.05
	detail.noise = dn
	var grad := Gradient.new()
	grad.set_color(0, Color(0.78, 0.78, 0.78))
	grad.set_color(1, Color(1, 1, 1))
	detail.color_ramp = grad
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_texture = detail
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / 24.0
	m.roughness = 1.0
	m.metallic_specular = 0.2
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _bbox(poly: PackedVector2Array) -> Rect2:
	if poly.is_empty():
		return Rect2()
	var r := Rect2(poly[0], Vector2.ZERO)
	for p: Vector2 in poly:
		r = r.expand(p)
	return r
