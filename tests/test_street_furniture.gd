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
