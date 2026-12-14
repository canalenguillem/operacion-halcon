extends GutTest
## Relieve de la isla: sierra, valle y llanos; calzadas a su altura; orillas, río y embalse.

var m: CityMap = CityMap.get_default()
var t: Terrain


func before_all() -> void:
	t = Terrain.new(m)
	t.build()


func test_la_sierra_es_alta_y_el_valle_del_rio_bajo() -> void:
	assert_gt(m.relief_at(m.poi("pena_negra")), 200.0, "Peña Negra")
	assert_lt(m.relief_at(m.poi("canon") + Vector2(0, -60)), 40.0, "junto al río")


func test_el_aeropuerto_y_la_base_estan_llanos_a_cero() -> void:
	assert_almost_eq(t.surface(Vector2(World.PLAYER_START.x, World.PLAYER_START.z)), 0.0, 0.3, "aeropuerto")
	assert_almost_eq(t.surface(Vector2(World.GATE.x, World.GATE.z - 20.0)), 0.0, 0.3, "puerta de la base")
	assert_almost_eq(t.surface(Vector2(World.BASE_CENTER.x, World.BASE_CENTER.z)), 0.0, 0.3, "base")


func test_las_calles_van_a_la_altura_de_su_calzada_y_llanas_a_lo_ancho() -> void:
	var across: float = 0.0
	var along: float = 0.0
	var checked: int = 0
	for i: int in m.road_count():
		if m.road_bridge[i]:
			continue
		var a: Vector2 = m.road_start(i)
		var b: Vector2 = m.road_end(i)
		var mid: Vector2 = (a + b) / 2.0
		var n: Vector2 = (b - a).normalized().orthogonal() * (m.width(i) / 2.0)
		across += absf(t.surface(mid + n) - t.surface(mid - n))
		along += absf(t.surface(mid) - m.road_y(i, mid))
		checked += 1
	assert_gt(checked, 100)
	assert_lt(across / checked, 0.6, "desnivel medio a lo ancho (m)")
	assert_lt(along / checked, 0.6, "diferencia media con la altura de la calzada (m)")


func test_ninguna_calle_pasa_de_su_pendiente_maxima() -> void:
	var worst: float = 0.0
	for i: int in m.road_count():
		var run: float = m.road_start(i).distance_to(m.road_end(i))
		if run > 1.0:
			worst = maxf(worst, absf(m.node_y[m.road_a[i]] - m.node_y[m.road_b[i]]) / run)
	assert_lt(worst, 0.155, "pendiente máxima")


func test_el_mar_y_el_rio_estan_al_fondo() -> void:
	var r: Rect2 = m.island_bounds()
	assert_almost_eq(t.sample(r.position - Vector2(80, 80)), CityBuilder.FLOOR_Y, 0.01)
	assert_lt(t.sample(m.river_line[2]), CityBuilder.WATER_Y)


func test_el_embalse_tiene_el_fondo_bajo_el_agua_y_la_orilla_encima() -> void:
	var lake: Dictionary = m.lakes[0]
	var poly: PackedVector2Array = lake["poly"] as PackedVector2Array
	var c := Vector2.ZERO
	for p: Vector2 in poly:
		c += p
	c /= poly.size()
	assert_lt(t.sample(c), float(lake["level"]) - 2.0, "fondo")
	assert_false(m.on_land(c), "el agua no es tierra firme")


func test_la_muestra_coincide_con_los_vertices_de_la_rejilla() -> void:
	var p := t.origin + Vector2(Terrain.CELL * 150, Terrain.CELL * 120)
	assert_almost_eq(t.sample(p), t.heights[120 * t.cols + 150], 0.001)


## El mar es un plano a `CityBuilder.WATER_Y`: lo que queda por debajo sale inundado.
func test_ninguna_calle_queda_bajo_el_nivel_del_mar() -> void:
	var low: float = INF
	for y: float in m.node_y:
		low = minf(low, y)
	assert_gte(low, 0.0, "cruce más bajo (m)")


func test_el_suelo_de_los_barrios_y_junto_a_las_calles_no_queda_bajo_el_agua() -> void:
	var wet: Array[Vector2] = []
	for k: int in t.heights.size():
		if t.land[k] == 0 or t.heights[k] >= CityBuilder.WATER_Y + 0.3:
			continue
		var p: Vector2 = t.origin + Vector2(k % t.cols, floori(float(k) / t.cols)) * Terrain.CELL
		if m.on_land(p) and (m.district_at(p) != "" or not m.closest_road(p, 40.0).is_empty()):
			wet.append(p)
	assert_eq(wet.size(), 0, "bajo el agua: %s" % [wet.slice(0, 5)])

