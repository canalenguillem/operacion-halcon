extends GutTest


func test_cada_fachada_tiene_sus_texturas() -> void:
	for kind: String in Build.FACADES:
		var m: ShaderMaterial = Build.facade_mat(kind) as ShaderMaterial
		assert_not_null(m.get_shader_parameter("color_tex"), kind)
		assert_not_null(m.get_shader_parameter("detail_tex"), kind)


func test_los_tipos_de_edificio_usan_fachadas_que_existen() -> void:
	for kind: String in BuildingsBuilder.FACADE:
		var facade: String = str(BuildingsBuilder.FACADE[kind])
		assert_true(facade == "plain" or Build.FACADES.has(facade), "%s usa %s" % [kind, facade])


func test_las_texturas_llevan_mipmaps() -> void:
	for file: String in ["asphalt_color", "paving_color", "grass_color", "facade_glass_color"]:
		assert_true(Build.texture(file).get_image().has_mipmaps(), file)


func test_las_piezas_sueltas_no_usan_cajas_unidad() -> void:
	var m: ShaderMaterial = Build.facade_part_mat("glass", Color.WHITE) as ShaderMaterial
	assert_false(m.get_shader_parameter("unit_box") as bool)


func test_las_copas_caben_en_su_caja() -> void:
	for mesh: ArrayMesh in [Foliage.ball(Foliage.LEAF), Foliage.ball(Foliage.PINE), Foliage.cone()]:
		var box: AABB = mesh.get_aabb()
		assert_gt(box.size.y, 0.7)
		assert_lt(maxf(box.size.x, maxf(box.size.y, box.size.z)), 1.4)


func test_locales_carteles_y_toldos_tienen_material() -> void:
	for kind: String in ["shop", "ad", "awning"]:
		assert_not_null(Build.street_mat(kind).shader, kind)
