extends GutTest
## El mapa de la isla (data/map/city.json) es coherente.

var m: CityMap = CityMap.get_default()


func test_hay_calles_y_cada_una_une_dos_cruces_validos() -> void:
	assert_gt(m.road_count(), 500)
	for i: int in m.road_count():
		assert_true(m.road_a[i] >= 0 and m.road_a[i] < m.nodes.size())
		assert_true(m.road_b[i] >= 0 and m.road_b[i] < m.nodes.size())
		assert_ne(m.road_a[i], m.road_b[i])
		assert_true(m.road_widths.has(m.road_type[i]), "tipo conocido: %s" % m.road_type[i])


func test_la_red_de_calles_esta_toda_conectada() -> void:
	var adj: Dictionary = {}
	for i: int in m.road_count():
		for pair: Array in [[m.road_a[i], m.road_b[i]], [m.road_b[i], m.road_a[i]]]:
			if not adj.has(pair[0]):
				adj[pair[0]] = []
			(adj[pair[0]] as Array).append(pair[1])
	var seen: Dictionary = {m.road_a[0]: true}
	var stack: Array[int] = [m.road_a[0]]
	while not stack.is_empty():
		var n: int = stack.pop_back()
		for o: int in (adj[n] as Array):
			if not seen.has(o):
				seen[o] = true
				stack.append(o)
	assert_eq(seen.size(), adj.size())


func test_las_calles_estan_en_tierra_salvo_los_puentes() -> void:
	var wet: int = 0
	for i: int in m.road_count():
		var mid: Vector2 = (m.road_start(i) + m.road_end(i)) / 2.0
		if not m.road_bridge[i] and not m.on_land(mid):
			wet += 1
	assert_eq(wet, 0)


func test_hay_puentes_sobre_el_rio() -> void:
	assert_gt(m.road_bridge.count(true), 4)


func test_el_rio_no_es_tierra_y_la_isla_si() -> void:
	assert_false(m.on_land(m.river_line[2]))
	assert_true(m.on_land(m.poi("torre")), "centro")
	assert_false(m.on_land(m.island_bounds().position - Vector2(50, 50)), "mar")
	assert_false(m.on_land(Vector2(2200, 15)), "ría")


func test_cada_lugar_conocido_esta_en_tierra() -> void:
	for p: Dictionary in m.pois:
		assert_true(m.on_land(p["pos"] as Vector2), "%s en tierra" % p["id"])


func test_barrio_de_un_punto() -> void:
	assert_eq(m.district_at(m.poi("torre")), "centro")
	assert_eq(m.district_at(m.poi("neones")), "farol")
	assert_eq(m.district_at(m.poi("bodega")), "")


func test_distancia_a_la_calzada() -> void:
	var a: Vector2 = m.road_start(0)
	var b: Vector2 = m.road_end(0)
	assert_lt(m.road_clearance((a + b) / 2.0), 0.0, "en mitad de una calzada")
	assert_gt(m.road_clearance(m.poi("bodega")), 50.0, "en el campo")


func test_hay_edificios_en_tierra_y_fuera_de_las_calzadas() -> void:
	if m.building_count() == 0:
		pending("los edificios llegan en la fase 5 de M9")
		return
	assert_gt(m.building_count(), 1500)
	var bad: int = 0
	for i: int in m.building_count():
		var c: Vector2 = m.b_pos[i]
		if not m.on_land(c) or m.road_clearance(c) < 0.0:
			bad += 1
	assert_eq(bad, 0)


func test_los_edificios_singulares_estan_cerca_de_su_lugar() -> void:
	if m.landmarks.is_empty():
		pending("los edificios singulares llegan en la fase 5 de M9")
		return
	var ids: Array[String] = []
	for lm: Dictionary in m.landmarks:
		ids.append(str(lm["id"]))
	for id: String in ["ayuntamiento", "torre_brisa", "casino", "hospital", "comisaria", "banco", "gasolinera", "central"]:
		assert_has(ids, id)
	for lm: Dictionary in m.landmarks:  # en tierra y fuera de las calzadas y de la vía del tren
		var c: Vector2 = lm["pos"]
		assert_true(m.on_land(c), str(lm["id"]))
		assert_gt(m.road_clearance(c), 0.0, str(lm["id"]))
		assert_gt(m.rail_clearance(c), 0.0, str(lm["id"]))


func test_esquinas_de_un_rectangulo_girado() -> void:
	var cs: PackedVector2Array = CityMap.rect_corners(Vector2.ZERO, 0.0, 4.0, 2.0)
	assert_eq(cs[0], Vector2(-2, -1))
	assert_eq(cs[2], Vector2(2, 1))
	var r: PackedVector2Array = CityMap.rect_corners(Vector2.ZERO, PI / 2.0, 4.0, 2.0)
	assert_almost_eq(r[0].x, -1.0, 0.001, "girado 90°, el ancho va a lo largo de z")
	assert_almost_eq(r[0].y, 2.0, 0.001)


## Cruce en T: una calle (0→1) y otra que sale de su centro con un ángulo dado.
func _tee(angle_deg: float) -> CityMap:
	var a: float = deg_to_rad(angle_deg)
	var pts := PackedVector2Array([Vector2(-100, 0), Vector2(100, 0), Vector2(0, 0), Vector2(cos(a), sin(a)) * 100.0])
	return CityMap.from_graph(pts, PackedInt32Array([0, 2, 2]), PackedInt32Array([2, 1, 3]), PackedStringArray(["calle", "calle", "calle"]))


func test_en_un_cruce_recto_basta_con_el_ancho_de_la_otra_calle() -> void:
	var t: CityMap = _tee(90.0)
	# la calle 2 sale hacia arriba; la otra calle mide 11 m (5,5 de media) más 3 de acera
	assert_almost_eq(t.junction_setback(2, 2), 8.5, 0.01)


func test_en_un_cruce_agudo_hay_que_alejarse_mas() -> void:
	assert_gt(_tee(25.0).junction_setback(2, 2), _tee(90.0).junction_setback(2, 2) * 2.0)


func test_un_tramo_que_solo_sigue_la_curva_no_tiene_retranqueo() -> void:
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(50, 0), Vector2(90, 20)])
	var m2: CityMap = CityMap.from_graph(pts, PackedInt32Array([0, 1]), PackedInt32Array([1, 2]), PackedStringArray(["calle", "calle"]))
	assert_eq(m2.junction_setback(1, 0), 0.0)


func test_un_leve_quiebro_en_un_cruce_no_aleja_el_paso_de_cebra() -> void:
	# la calle 0→1 sigue casi recta en 1→2 (quiebro de 12°) y en 1 sale otra calle en ángulo recto
	var pts := PackedVector2Array([Vector2(-100, 0), Vector2(0, 0), Vector2(cos(deg_to_rad(12.0)), -sin(deg_to_rad(12.0))) * 100.0, Vector2(0, 100)])
	var m: CityMap = CityMap.from_graph(pts, PackedInt32Array([0, 1, 1]), PackedInt32Array([1, 2, 3]), PackedStringArray(["calle", "calle", "calle"]))
	assert_lt(m.junction_setback(1, 0), 12.0)
	assert_lt(m.junction_setback(1, 1), 12.0)


func test_no_hay_calles_sin_salida_salvo_los_fondos_de_saco() -> void:
	var ends: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/map/city.json")) as Dictionary).get("dead_ends", []) as Array
	var bad: Array[Vector2] = []
	for n: int in m.nodes.size():
		if m.edges_at(n).size() != 1:
			continue
		var ok: bool = false
		for e: Variant in ends:
			if m.nodes[n].distance_to(Vector2((e as Array)[0], (e as Array)[1])) < 3.0:
				ok = true
		if not ok:
			bad.append(m.nodes[n])
	assert_eq(bad.size(), 0, "finales sin salida no marcados en streets.json: %s" % [bad])


# ---------------------------------------------------------------- ferrocarril

func test_la_via_del_tren_tiene_cinco_estaciones_en_orden() -> void:
	assert_gt(m.rail_length(), 5000.0)
	assert_eq(m.rail_kind.size(), m.rail_pts.size())
	var names: Array[String] = []
	var last: float = -1.0
	for st: Dictionary in m.rail_stations:
		names.append(str(st["name"]))
		assert_gt(float(st["s"]), last, "en orden a lo largo de la vía")
		last = float(st["s"])
	assert_eq(names, ["Villalba de la Sierra", "La Fundición", "Estación Central", "El Puerto", "Aeropuerto"])


func test_la_via_no_pasa_de_su_pendiente_maxima() -> void:
	for k: int in m.rail_pts.size() - 1:
		var run: float = m.rail_s[k + 1] - m.rail_s[k]
		var grade: float = absf(m.rail_pts[k + 1].y - m.rail_pts[k].y) / run
		assert_lt(grade, 0.05, "pendiente en (%.0f, %.0f)" % [m.rail_pts[k].x, m.rail_pts[k].z])


func test_los_andenes_son_llanos_y_estan_en_tierra() -> void:
	for st: Dictionary in m.rail_stations:
		var y0: float = m.rail_point(float(st["from"])).y
		var y1: float = m.rail_point(float(st["to"])).y
		assert_almost_eq(y0, y1, 0.05, str(st["name"]))
		assert_true(m.on_land(st["pos"] as Vector2), "%s en tierra" % st["name"])


func test_hay_viaducto_tunel_y_tramos_a_ras() -> void:
	for kind: String in ["suelo", "viaducto", "tunel"]:
		assert_true(kind in m.rail_kind, kind)


func test_los_pasos_a_nivel_estan_a_la_altura_de_su_calle() -> void:
	assert_gt(m.rail_crossings.size(), 0)
	for c: Dictionary in m.rail_crossings:
		var y: float = m.rail_point(float(c["s"])).y
		assert_almost_eq(y, float(c["y"]), 0.3, "paso a nivel en %s" % str(c["pos"]))


func test_ningun_edificio_pisa_la_via() -> void:
	var hits: int = 0
	for b: int in m.b_pos.size():
		var p: Vector2 = m.b_pos[b]
		var r: float = Vector2(m.b_size[b].x, m.b_size[b].z).length() / 2.0
		for k: int in range(0, m.rail_pts.size() - 1):
			if m.rail_kind[k] == "tunel":
				continue
			var a := Vector2(m.rail_pts[k].x, m.rail_pts[k].z)
			var c := Vector2(m.rail_pts[k + 1].x, m.rail_pts[k + 1].z)
			# el centro del edificio, a más de su media diagonal de la plataforma
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, c)) < m.rail_half_width + r * 0.5:
				hits += 1
				break
	assert_eq(hits, 0)


func test_distancia_a_la_via_del_tren() -> void:
	var p: Vector3 = m.rail_pts[100]
	assert_almost_eq(m.rail_clearance(Vector2(p.x, p.z)), -m.rail_half_width, 0.01, "en el eje")
	assert_eq(m.rail_clearance(m.island_bounds().position), INF, "lejos")


func test_la_fachada_de_un_singular_da_a_la_calle() -> void:
	for lm: Dictionary in m.landmarks:
		var c: Vector2 = lm["pos"]
		var d: float = float(lm["d"])
		var yaw: float = BuildingsBuilder.front_yaw(m, c, float(lm["yaw"]), d)
		var front: Vector3 = Basis(Vector3.UP, yaw) * Vector3(0, 0, -d / 2.0)
		var back: Vector3 = Basis(Vector3.UP, yaw) * Vector3(0, 0, d / 2.0)
		assert_true(m.road_clearance(c + Vector2(front.x, front.z)) <= m.road_clearance(c + Vector2(back.x, back.z)) + 0.5, str(lm["id"]))
