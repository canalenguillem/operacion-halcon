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


## Lo más bajo que queda la tierra de los barrios y junto a las calles (el mar está a
## `CityBuilder.WATER_Y`, y es un plano: lo que quede por debajo sale inundado). El relieve del mapa
## es una rejilla de 20 m que mezcla tierra y mar en la orilla y ahí baja de cero.
const LAND_MIN: float = 0.0
## Hasta dónde llega el talud de una calle (y se busca la calle más cercana).
const BANK_REACH: float = 90.0
## Explanación de los barrios: el suelo de las manzanas sale de las rasantes de las calles que hay a
## menos de `URBAN_REACH` metros, cada una con peso 1 / (metros desde su acera + `URBAN_SOFT`)²; el
## relieve natural cuenta como una calle a `URBAN_REACH` (pesa donde no hay calles cerca). En el borde
## del barrio se funde con el campo a lo largo de `URBAN_BLEND` celdas.
const URBAN_REACH: float = 70.0
const URBAN_SOFT: float = 4.0
const URBAN_BLEND: int = 6

## Vértices que se suben a `LAND_MIN` al final (después de suavizar).
var dry: PackedInt32Array = PackedInt32Array()


## Altura de cada vértice, como en obra civil:
## - En el campo, el relieve natural; junto a cada calle, a la altura de su calzada con un arcén
##   llano y un talud (desmonte o terraplén) que se alarga cuanto más alto sea.
## - En los barrios, explanado: cada manzana es una superficie suave entre las calles que la rodean
##   (sin las lomas del relieve natural, que dejaban calles y edificios subiendo y bajando).
## - Bajo cada calle, nunca por encima de su rasante; en tierra firme junto a las calles y en los
##   barrios, nunca bajo el mar.
## Las calles se recorren una vez cada una y anotan sus vértices cercanos (buscar para cada vértice
## su calle más cercana era mucho más lento).
func build() -> void:
	var n: int = cols * rows
	heights.resize(n)
	land.resize(n)
	paved.resize(n)
	var raw := PackedFloat32Array()
	raw.resize(n)
	var firm := PackedByteArray()  # tierra de la isla sin el margen de la orilla
	firm.resize(n)
	var urban := PackedFloat32Array()
	urban.resize(n)
	var river: PackedVector2Array = map.river_polygon()
	for row: int in rows:
		var z: float = origin.y + row * CELL
		var land_iv: Array[Vector2] = []
		for dz: float in [-SHORE_PAD, 0.0, SHORE_PAD]:
			land_iv.append_array(_intervals(map.island, z + dz, SHORE_PAD))
			for pier: PackedVector2Array in map.piers:
				land_iv.append_array(_intervals(pier, z + dz, SHORE_PAD))
		var river_iv: Array[Vector2] = _intervals(river, z, -SHORE_PAD)
		var strict_iv: Array[Vector2] = _intervals(map.island, z, 0.0)
		var strict_river: Array[Vector2] = _intervals(river, z, 0.0)
		var district_iv: Array[Vector2] = []
		for d: Dictionary in map.districts:
			district_iv.append_array(_intervals(d["poly"] as PackedVector2Array, z, 0.0))
		for col: int in cols:
			var x: float = origin.x + col * CELL
			var k: int = row * cols + col
			var is_land: bool = _inside(land_iv, x) and not _inside(river_iv, x)
			land[k] = 1 if is_land else 0
			raw[k] = map.relief_at(Vector2(x, z)) if is_land else CityBuilder.FLOOR_Y
			firm[k] = 1 if is_land and _inside(strict_iv, x) and not _inside(strict_river, x) else 0
			urban[k] = 1.0 if is_land and _inside(district_iv, x) else 0.0
	urban = _box_blur(urban, URBAN_BLEND)

	# lo que deja cada calle en los vértices de alrededor
	var best_d := PackedFloat32Array()  # distancia a la calle más cercana…
	var best_y := PackedFloat32Array()  # …su rasante a esa altura…
	var best_band := PackedFloat32Array()  # …y su media anchura con la acera
	var low_paved := PackedFloat32Array()  # la calzada más baja que pisa el vértice
	var acc_w := PackedFloat32Array()  # explanación de los barrios: suma de pesos…
	var acc_h := PackedFloat32Array()  # …y de pesos por rasante
	for arr: PackedFloat32Array in [best_d, best_y, best_band, low_paved, acc_w, acc_h]:
		arr.resize(n)
	best_d.fill(INF)
	low_paved.fill(INF)
	for bed: Array in beds():
		var a: Vector2 = bed[0]
		var b: Vector2 = bed[1]
		var ya: float = bed[2]
		var yb: float = bed[3]
		var band: float = bed[4]
		var deck: bool = bed[5]  # puentes y pasos elevados no explanan el barrio
		var len2: float = a.distance_squared_to(b)
		var lo: Vector2 = Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * BANK_REACH
		var hi: Vector2 = Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * BANK_REACH
		for row: int in range(maxi(0, ceili((lo.y - origin.y) / CELL)), mini(rows, floori((hi.y - origin.y) / CELL) + 1)):
			for col: int in range(maxi(0, ceili((lo.x - origin.x) / CELL)), mini(cols, floori((hi.x - origin.x) / CELL) + 1)):
				var k: int = row * cols + col
				if land[k] == 0:
					continue
				var v := Vector2(origin.x + col * CELL, origin.y + row * CELL)
				var q: Vector2 = Geometry2D.get_closest_point_to_segment(v, a, b)
				var d: float = v.distance_to(q)
				if d > BANK_REACH:
					continue
				var y: float = lerpf(ya, yb, 0.0 if len2 < 0.001 else (q - a).dot(b - a) / len2)
				if d < best_d[k]:
					best_d[k] = d
					best_y[k] = y
					best_band[k] = band
				if d < band + 0.5:
					low_paved[k] = minf(low_paved[k], y)
				if urban[k] > 0.0 and not deck and d < URBAN_REACH:
					var w: float = (1.0 - smoothstep(URBAN_REACH * 0.5, URBAN_REACH, d)) / pow(maxf(d - band, 0.0) + URBAN_SOFT, 2.0)
					acc_w[k] += w
					acc_h[k] += w * y

	var free_w: float = 1.0 / (URBAN_REACH * URBAN_REACH)
	for k: int in n:
		if land[k] == 0:
			heights[k] = CityBuilder.FLOOR_Y
			continue
		var h: float = raw[k]
		var near: bool = best_d[k] < INF
		if near:
			# arcén llano y talud hasta el relieve natural
			var edge: float = best_band[k] + SHOULDER
			var run: float = maxf(BANK_MIN, absf(raw[k] - best_y[k]) * BANK_RUN)
			h = lerpf(raw[k], best_y[k], smoothstep(edge + run, edge, best_d[k]))
		if urban[k] > 0.0:
			var graded: float = (acc_h[k] + free_w * raw[k]) / (acc_w[k] + free_w)
			if near:  # bajo la calle y su acera, su rasante
				graded = lerpf(graded, best_y[k], smoothstep(best_band[k] + 6.0, best_band[k], best_d[k]))
			h = lerpf(h, graded, urban[k])
		paved[k] = 1 if near and best_d[k] < best_band[k] + 0.5 else 0
		if paved[k] == 1:  # bajo las calles, a la altura de la más baja (no asoma por ninguna)
			h = minf(h, low_paved[k])
		heights[k] = h
		if firm[k] == 1 and h < LAND_MIN and (urban[k] > 0.0 or best_d[k] < 40.0):
			dry.append(k)
	_flatten_roundabouts()
	_dig_underpasses()
	_smooth(SMOOTH_PASSES)
	_clear_road_beds()
	for k: int in dry:
		heights[k] = maxf(heights[k], LAND_MIN)


## Todo lo que se explana: cada calle y cada tramo de vía de tren a ras o en túnel (artificial, como
## los de las autovías; en viaducto no):
## [desde, hasta, altura desde, altura hasta, media anchura con la acera o el balasto, ¿tablero?].
func beds() -> Array:
	var out: Array = []
	for i: int in map.road_count():
		out.append([map.road_start(i), map.road_end(i), map.node_y[map.road_a[i]], map.node_y[map.road_b[i]],
			map.width(i) / 2.0 + map.sidewalk, map.road_bridge[i]])
	for k: int in map.rail_pts.size() - 1:
		if map.rail_kind[k] != "viaducto" and map.rail_kind[k + 1] != "viaducto":
			var pa: Vector3 = map.rail_pts[k]
			var pb: Vector3 = map.rail_pts[k + 1]
			out.append([Vector2(pa.x, pa.z), Vector2(pb.x, pb.z), pa.y - RAIL_BED, pb.y - RAIL_BED, map.rail_half_width, false])
	return out


## Lo que va el suelo bajo el carril en la vía a ras (balasto y traviesas).
const RAIL_BED: float = 0.5


## Media de cada valor con los de su alrededor (un cuadrado de `r` celdas a cada lado).
func _box_blur(src: PackedFloat32Array, r: int) -> PackedFloat32Array:
	var tmp := PackedFloat32Array()
	tmp.resize(src.size())
	var out := PackedFloat32Array()
	out.resize(src.size())
	var span: float = 2.0 * r + 1.0
	for row: int in rows:
		var sum: float = 0.0
		for col: int in range(-r, r + 1):
			sum += src[row * cols + clampi(col, 0, cols - 1)]
		for col: int in cols:
			tmp[row * cols + col] = sum / span
			sum += src[row * cols + mini(col + r + 1, cols - 1)] - src[row * cols + maxi(col - r, 0)]
	for col: int in cols:
		var sum: float = 0.0
		for row: int in range(-r, r + 1):
			sum += tmp[clampi(row, 0, rows - 1) * cols + col]
		for row: int in rows:
			out[row * cols + col] = sum / span
			sum += tmp[mini(row + r + 1, rows - 1) * cols + col] - tmp[maxi(row - r, 0) * cols + col]
	return out


## Explanación de las calles: ningún vértice a menos de una celda de la acera queda por encima de la
## rasante (la altura de la calzada a su altura), salvo los que son de otra calzada. Las calles se dibujan apoyadas en el relieve y, si
## un vértice del arcén quedara alto (el suavizado lo sube junto a un talud), el triángulo que pasa
## bajo la acera haría joroba y el suelo asomaría por el asfalto. En los túneles el monte sigue encima.
func _clear_road_beds() -> void:
	var list: Array = beds()
	for j: int in list.size():
		if j < map.road_count() and map.road_tunnel[j] != 0:
			continue
		var a: Vector2 = list[j][0]
		var b: Vector2 = list[j][1]
		var ya: float = list[j][2]
		var yb: float = list[j][3]
		var len2: float = a.distance_squared_to(b)
		var reach: float = float(list[j][4]) + CELL
		var lo: Vector2 = Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(reach, reach)
		var hi: Vector2 = Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(reach, reach)
		for row: int in range(maxi(0, ceili((lo.y - origin.y) / CELL)), mini(rows, floori((hi.y - origin.y) / CELL) + 1)):
			for col: int in range(maxi(0, ceili((lo.x - origin.x) / CELL)), mini(cols, floori((hi.x - origin.x) / CELL) + 1)):
				var k: int = row * cols + col
				if land[k] == 0:
					continue
				var v := Vector2(origin.x + col * CELL, origin.y + row * CELL)
				var q: Vector2 = Geometry2D.get_closest_point_to_segment(v, a, b)
				var d: float = v.distance_to(q)
				# el suelo de otra calzada (el terraplén de una autovía junto a la calle) no se toca
				if d < reach and (paved[k] == 0 or d < reach - CELL + 0.5):
					heights[k] = minf(heights[k], lerpf(ya, yb, 0.0 if len2 < 0.001 else (q - a).dot(b - a) / len2))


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


## Color de cada vértice: hierba o matorral según el ruido, el tono de cada zona del campo
## (pinar, olivar, viña, cañaveral: `Countryside.biome`), tierra en las laderas, roca arriba,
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
	# parques, estadio y cementerio: su césped también lo pinta el terreno, que sigue las cuestas
	var zone_polys: Array[PackedVector2Array] = []
	var zone_boxes: Array[Rect2] = []
	var zone_cols: Array[Color] = []
	for id: String in map.zones:
		if CityBuilder.ZONE_GROUND.has(id) and id != "golf":
			zone_polys.append(map.zones[id] as PackedVector2Array)
			zone_boxes.append(_bbox(map.zones[id] as PackedVector2Array))
			zone_cols.append(CityBuilder.ZONE_GROUND[id] as Color)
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
				var zoned: bool = false
				for g: int in zone_polys.size():
					if zone_boxes[g].has_point(p) and Geometry2D.is_point_in_polygon(p, zone_polys[g]):
						c = zone_cols[g].lerp(c, 0.2)
						zoned = true
						break
				for g: int in ground_polys.size():
					if zoned:
						break
					if ground_boxes[g].has_point(p) and Geometry2D.is_point_in_polygon(p, ground_polys[g]):
						c = ground_cols[g].lerp(c, 0.15)
						zoned = true
						break
				if not zoned:  # el campo: el tono de su zona
					var zone: String = Countryside.biome(Countryside.DATA, p, h, ny, Countryside.river_distance(map, p),
						false, Countryside.parcel_roll(Countryside.DATA, p))
					var tint: Color = Countryside.ground_tint(Countryside.DATA, zone)
					if tint.a > 0.0:
						c = c.lerp(Color(tint.r, tint.g, tint.b), 0.6 + 0.25 * n)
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
