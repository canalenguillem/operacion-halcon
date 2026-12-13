extends GutTest
## Vegetación del campo por zonas (`Countryside`).

var d: CountrysideData = preload("res://data/countryside.tres")


func test_la_zona_depende_de_altura_ladera_rio_y_parcela() -> void:
	var lejos := Vector2(3000, 3000)  # fuera de la meseta
	assert_eq(Countryside.biome(d, lejos, 5.0, 1.0, 10.0, false, 0), "canaveral", "junto al río y bajo")
	assert_eq(Countryside.biome(d, lejos, 60.0, 1.0, 900.0, true, 0), "canaveral", "marisma")
	assert_eq(Countryside.biome(d, lejos, d.pine_height + 1.0, 1.0, 900.0, false, 0), "pinar", "alto")
	assert_eq(Countryside.biome(d, lejos, 60.0, 0.8, 900.0, false, 9999), "pinar", "ladera empinada")
	assert_eq(Countryside.biome(d, lejos, 30.0, 1.0, 900.0, false, 0), "olivar", "loma de parcela de olivar")
	assert_eq(Countryside.biome(d, lejos, 30.0, 1.0, 900.0, false, 9999), "prado", "loma de parcela de prado")
	assert_eq(Countryside.biome(d, d.meseta_center, 80.0, 1.0, 900.0, false, 0), "vina", "meseta")
	assert_eq(Countryside.biome(d, d.meseta_center, 80.0, 1.0, 900.0, false, 9999), "prado", "meseta sin viña ni olivo")


func test_el_numero_de_parcela_es_fijo_y_cambia_de_una_a_otra() -> void:
	var a: int = Countryside.parcel_roll(d, Vector2(10, 10))
	assert_eq(a, Countryside.parcel_roll(d, Vector2(100, 150)), "misma parcela")
	var distinct: Dictionary = {}
	for k: int in 20:
		distinct[Countryside.parcel_roll(d, Vector2(k * d.parcel + 1.0, 5.0))] = true
	assert_gt(distinct.size(), 15)


func test_se_planta_de_todo_y_nada_en_la_ciudad_las_calles_ni_la_via() -> void:
	var m: CityMap = CityMap.get_default()
	var terrain := Terrain.new(m)
	terrain.build()
	var root := Node3D.new()
	add_child(root)
	var c := Countryside.new(m, terrain, root)
	c.build()
	for kind: String in ["pino", "pino_cono", "olivo", "vina", "cana", "arbol", "muro", "roca"]:
		assert_gt(int(c.counts.get(kind, 0)), 50, kind)
	var bad: int = 0
	for k: int in range(0, c.planted.size(), 7):
		var p: Vector2 = c.planted[k]
		var dist: String = m.district_at(p)
		if not m.on_land(p) or (dist != "" and dist != "altos") or m.road_clearance(p) < 3.0 or m.rail_clearance(p) < 3.0:
			bad += 1
	assert_eq(bad, 0)
	var body: StaticBody3D = root.get_node("CountrySolid")
	assert_gt(body.get_child_count(), 200, "muros y rocas chocan")
	root.free()
