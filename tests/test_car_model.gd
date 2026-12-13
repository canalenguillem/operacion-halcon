extends GutTest
## Aspecto del coche: ruedas en su sitio, que giran, y la pintura de cada coche.


func _car(color: Color) -> Car:
	var c := Car.new()
	c.color = color
	add_child_autofree(c)
	c.set_physics_process(false)
	return c


func _paint_of(c: Car) -> StandardMaterial3D:
	var shell: MeshInstance3D = c.model.get_child(0) as MeshInstance3D
	for k: int in shell.mesh.get_surface_count():
		if shell.mesh.surface_get_material(k).resource_name == "M_Paint":
			return shell.get_surface_override_material(k) as StandardMaterial3D
	return null


func test_cada_coche_lleva_su_color() -> void:
	assert_eq(_paint_of(_car(Color.RED)).albedo_color, Color.RED)
	assert_eq(_paint_of(_car(Color.BLUE)).albedo_color, Color.BLUE)


func test_las_ruedas_apoyan_en_el_suelo_y_caben_en_la_caja() -> void:
	var c: Car = _car(Color.RED)
	assert_eq(c.hubs.size(), 4)
	for h: Node3D in c.hubs:
		assert_almost_eq(h.position.y, Car.WHEEL_RADIUS, 0.01)
		assert_lt(absf(h.position.z), 2.2)


func test_al_avanzar_la_rueda_rueda_hacia_delante_y_solo_giran_las_de_delante() -> void:
	var c: Car = _car(Color.RED)
	c.speed = 1.0
	c._turn_wheels(1.0, 0.1)
	# el punto más alto de la rueda va hacia delante (-Z)
	assert_lt((c.hubs[2].basis * Vector3.UP).z, 0.0)
	assert_almost_eq((c.hubs[2].basis * Vector3.RIGHT).z, 0.0, 0.001, "las de detrás no giran")
	assert_lt((c.hubs[0].basis * Vector3.RIGHT).z, -0.1, "a la izquierda")
