extends GutTest


func test_parado_no_balancea() -> void:
	assert_eq(Humanoid.swing(1.0, 0.0), 0.0)


func test_el_balanceo_crece_con_la_velocidad_y_tiene_tope() -> void:
	var slow: float = Humanoid.swing(PI / 2.0, 1.0)
	var fast: float = Humanoid.swing(PI / 2.0, 4.0)
	assert_gt(fast, slow)
	assert_almost_eq(Humanoid.swing(PI / 2.0, 40.0), Humanoid.MAX_SWING, 0.001)


func test_el_balanceo_cambia_de_signo_en_media_zancada() -> void:
	assert_almost_eq(Humanoid.swing(0.7, 3.0), -Humanoid.swing(0.7 + PI, 3.0), 0.001)


func _person(soldier: bool) -> Humanoid:
	var h := Humanoid.new()
	add_child_autofree(h)
	h.build(soldier)
	return h


func test_andar_lleva_un_pie_delante_y_otro_detras() -> void:
	var h: Humanoid = _person(false)
	while h.phase < PI / 2.0:
		h.animate(4.0, 1.0 / 60.0, false)
	assert_lt(h.bone_position("foot_l").z, -0.15, "el izquierdo, delante (-Z)")
	assert_gt(h.bone_position("foot_r").z, 0.1, "el derecho, detrás")


func test_andando_el_pie_mas_bajo_toca_el_suelo() -> void:
	var h: Humanoid = _person(false)
	var ankle: float = h.bone_position("foot_l").y
	for i: int in 40:
		h.animate(3.0, 1.0 / 60.0, false)
		assert_almost_eq(minf(h.bone_position("foot_l").y, h.bone_position("foot_r").y), ankle, 0.02)


func test_apuntar_sube_las_dos_manos_al_frente() -> void:
	for soldier: bool in [false, true]:
		var h: Humanoid = _person(soldier)
		for i: int in 30:
			h.animate(0.0, 1.0 / 60.0, true)
		for hand: String in ["hand_l", "hand_r"]:
			assert_gt(h.bone_position(hand).y, 1.1, hand)
			assert_lt(h.bone_position(hand).z, -0.1, hand)
