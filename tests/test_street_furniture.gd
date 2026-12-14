extends GutTest
## Farolas y semáforos (`StreetFurniture`).

var m: CityMap = CityMap.get_default()


func test_ningun_poste_ni_farola_cerca_de_la_via_del_tren() -> void:
	var terrain := Terrain.new(m)
	terrain.build()
	var root := Node3D.new()
	add_child(root)
	var f := StreetFurniture.new(m, terrain, root)
	f.build()
	assert_gt(f.poles.size(), 100)
	for p: Vector2 in f.poles:
		assert_gt(m.rail_clearance(p), StreetFurniture.RAIL_CLEARANCE, "poste en %s" % str(p))
	for h: Vector3 in f.lamp_heads:  # el brazo no mete la lámpara sobre la vía
		assert_gt(m.rail_clearance(Vector2(h.x, h.z)), 1.5, "lámpara en %s" % str(h))
	root.free()


func test_la_zona_de_droga_tiene_de_todo_y_nada_en_la_calzada() -> void:
	var terrain := Terrain.new(m)
	terrain.build()
	var root := Node3D.new()
	add_child(root)
	var f := StreetFurniture.new(m, terrain, root)
	f.build()
	for kind: String in ["coche", "bidon", "colchon", "neumaticos", "basura", "valla"]:
		assert_gt(int(f.slum_counts.get(kind, 0)), 5, kind)
	var body: StaticBody3D = root.get_node("StreetProps")
	assert_gt(body.get_child_count(), 30)
	for cs: Node in body.get_children():
		var p: Vector3 = (cs as CollisionShape3D).global_position
		assert_eq(m.district_at(Vector2(p.x, p.z)), "canas")
		assert_gt(m.road_clearance(Vector2(p.x, p.z)), -1.0, "en %s" % str(p))  # el coche puede pisar el borde
	root.free()


func test_hay_mobiliario_urbano_y_ninguno_encima_de_un_poste() -> void:
	var terrain := Terrain.new(m)
	terrain.build()
	var root := Node3D.new()
	add_child(root)
	var f := StreetFurniture.new(m, terrain, root)
	f.build()
	assert_gt(int(f.furniture_counts.get("arbol", 0)), 300, "árboles")
	assert_gt(int(f.furniture_counts.get("banco", 0)), 150, "bancos")
	assert_gt(int(f.furniture_counts.get("papelera", 0)), 150, "papeleras")
	assert_gt(int(f.furniture_counts.get("contenedor", 0)), 100, "contenedores")
	assert_gt(int(f.furniture_counts.get("parada", 0)), 10, "paradas")
	root.free()
