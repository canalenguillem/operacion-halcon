extends GutTest


func test_los_cazas_estan_dentro_de_la_base() -> void:
	for p: Vector3 in World.JET_SPOTS:
		assert_true(World.in_base(p))


func test_el_jugador_y_los_coches_empiezan_fuera_de_la_base() -> void:
	assert_false(World.in_base(World.PLAYER_START))
	for p: Vector3 in World.CAR_SPOTS:
		assert_false(World.in_base(p))


func test_justo_pasada_la_puerta_ya_es_base() -> void:
	assert_true(World.in_base(World.GATE + Vector3(0, 0, -1)))
	assert_false(World.in_base(World.GATE + Vector3(0, 0, 1)))


func test_hay_un_color_por_coche() -> void:
	assert_eq(World.CAR_COLORS.size(), World.CAR_SPOTS.size())


func test_la_distancia_al_aerodromo_ignora_la_altura() -> void:
	assert_eq(World.dest_distance(World.DEST + Vector3(0, 500, 0)), 0.0)
	assert_almost_eq(World.dest_distance(World.DEST + Vector3(300, 0, 400)), 500.0, 0.01)


func test_no_se_plantan_arboles_en_la_base_ni_en_calles_ni_en_el_mar_ni_en_el_aerodromo() -> void:
	assert_false(World.clear_spot(World.BASE_CENTER.x, World.BASE_CENTER.z), "base")
	var m: CityMap = CityMap.get_default()
	var road: Vector2 = (m.road_start(0) + m.road_end(0)) / 2.0
	assert_false(World.clear_spot(road.x, road.y), "calle")
	var sea: Vector2 = m.island_bounds().position - Vector2(100, 100)
	assert_false(World.clear_spot(sea.x, sea.y), "mar")
	assert_false(World.clear_spot(World.DEST.x, World.DEST.z), "aeródromo")
	var torre: Vector2 = m.poi("torre")
	assert_false(World.clear_spot(torre.x, torre.y), "Nueva Ribera")
	var bodega: Vector2 = m.poi("bodega")
	assert_true(World.clear_spot(bodega.x, bodega.y), "campo de la meseta")


func test_el_jugador_los_coches_la_base_y_las_baterias_estan_en_tierra() -> void:
	var m: CityMap = CityMap.get_default()
	assert_true(m.on_land(Vector2(World.PLAYER_START.x, World.PLAYER_START.z)))
	for p: Vector3 in World.CAR_SPOTS + World.JET_SPOTS + World.BASE_SAMS + World.ROUTE_SAMS:
		assert_true(m.on_land(Vector2(p.x, p.z)), "en tierra: %s" % p)
	assert_true(m.on_land(Vector2(World.DEST.x, World.DEST.z)))


func test_las_baterias_de_la_base_estan_dentro_y_las_de_ruta_fuera() -> void:
	for p: Vector3 in World.BASE_SAMS:
		assert_true(World.in_base(p))
	for p: Vector3 in World.ROUTE_SAMS:
		assert_false(World.in_base(p))


func test_no_se_plantan_arboles_en_la_via_del_tren() -> void:
	var m: CityMap = CityMap.get_default()
	for k: int in range(0, m.rail_pts.size(), 7):
		assert_false(World.clear_spot(m.rail_pts[k].x, m.rail_pts[k].z), "vía en (%.0f, %.0f)" % [m.rail_pts[k].x, m.rail_pts[k].z])


func test_los_edificios_se_reparten_en_trozos_sin_perder_ninguno() -> void:
	var m: CityMap = CityMap.get_default()
	var terrain := Terrain.new(m)
	terrain.build()
	var root := Node3D.new()
	add_child(root)
	BuildingsBuilder.new(m, terrain, root).build()
	var bodies: int = 0
	var chunks: int = 0
	for c: Node in root.get_children():
		if str(c.name).begins_with("Buildings_body"):
			bodies += (c as MultiMeshInstance3D).multimesh.instance_count
			chunks += 1
	assert_between(bodies, m.building_count(), m.building_count() * 11 / 10, "al menos un cuerpo por edificio")
	assert_gt(chunks, 10, "en varios trozos")
	root.free()
