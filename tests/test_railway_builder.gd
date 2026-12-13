extends GutTest
## La vía del tren construida sobre el mapa del juego (`RailwayBuilder`).

var m: CityMap = CityMap.get_default()
var root: Node3D
var builder: RailwayBuilder


func before_all() -> void:
	var terrain := Terrain.new(m)
	terrain.build()
	root = Node3D.new()
	add_child(root)
	builder = RailwayBuilder.new(m, terrain, root)
	builder.build()


func after_all() -> void:
	root.free()


func test_dos_barreras_por_paso_a_nivel() -> void:
	assert_eq(builder.gates.size(), m.rail_crossings.size() * 2)
	for c: int in m.rail_crossings.size():
		assert_eq(builder.gate_crossing.count(c), 2)


func test_ninguna_pila_del_viaducto_pisa_una_calzada() -> void:
	var pillars: int = 0
	for child: Node in root.get_node("Railway").get_children():
		var mi: MeshInstance3D = child as MeshInstance3D
		if mi == null or not (mi.mesh is BoxMesh):
			continue
		var size: Vector3 = (mi.mesh as BoxMesh).size
		if is_equal_approx(size.x, 2.4) and is_equal_approx(size.z, 2.4):
			pillars += 1
			assert_gt(m.road_clearance(Vector2(mi.position.x, mi.position.z)), 1.0, "pila en %s" % str(mi.position))
	assert_gt(pillars, 50)


func test_el_viaducto_tiene_colision() -> void:
	var bodies: int = 0
	for child: Node in root.get_node("Railway").get_children():
		if child is StaticBody3D:
			bodies += 1
	assert_gt(bodies, 5)
