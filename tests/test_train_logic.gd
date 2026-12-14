extends GutTest
## Marcha del tren y cierre de los pasos a nivel (`TrainLogic`).

var data: TrainData = preload("res://data/train.tres")
var stops := PackedFloat32Array([100.0, 1100.0, 2100.0])


func _run(t: TrainLogic, seconds: float, dt: float = 0.1) -> void:
	var left: float = seconds
	while left > 0.0:
		t.step(dt)
		left -= dt


func test_sale_tras_su_espera_y_acelera_sin_pasar_de_la_maxima() -> void:
	var t := TrainLogic.new(data, stops, 0, 1.0, 3.0)
	_run(t, 2.0)
	assert_eq(t.s, 100.0, "aún parado")
	_run(t, 60.0)
	assert_gt(t.s, 100.0)
	assert_lte(t.speed, data.max_speed)


func test_para_centrado_en_el_anden_siguiente() -> void:
	var t := TrainLogic.new(data, stops, 0, 1.0, 0.0)
	var stopped_at: float = -1.0
	for i: int in 3000:
		t.step(0.05)
		if t.dwell > 0.0:
			stopped_at = t.s
			break
	assert_almost_eq(stopped_at, 1100.0, 0.01)
	assert_eq(t.speed, 0.0)


func test_da_la_vuelta_en_la_cabecera_y_cambia_de_via_al_salir() -> void:
	var t := TrainLogic.new(data, stops, 2, 1.0, 1.0)
	assert_true(t.at_terminal())
	_run(t, 1.5)
	assert_eq(t.dir, -1.0, "da la vuelta")
	assert_gt(t.lane, 0.9, "aún en la vía por la que llegó")
	_run(t, 60.0)
	assert_eq(t.lane, -1.0, "ya en la de su derecha")


func test_va_y_viene_sin_salirse_de_la_linea() -> void:
	var t := TrainLogic.new(data, stops, 0, 1.0, 0.0)
	for i: int in 20000:
		t.step(0.1)
		assert_true(t.s >= 100.0 - 0.01 and t.s <= 2100.0 + 0.01)
	assert_true(t.s > 100.0 or t.dwell > 0.0)


func test_el_paso_a_nivel_se_cierra_antes_de_que_llegue_y_se_abre_al_pasar() -> void:
	var t := TrainLogic.new(data, stops, 0, 1.0, 0.0)
	var crossing: float = 600.0
	var closed_before: bool = false
	var reopened: bool = false
	for i: int in 3000:
		t.step(0.05)
		var front: float = t.s + t.length() / 2.0
		if front >= crossing - 1.0 and front < crossing and t.closes(crossing):
			closed_before = true
		if t.s - t.length() / 2.0 > crossing + data.clear_margin + 1.0:
			reopened = not t.closes(crossing)
			break
	assert_true(closed_before, "cerrado al llegar la cabeza")
	assert_true(reopened, "abierto cuando ha pasado")


func test_un_tren_que_se_aleja_no_cierra_el_paso() -> void:
	var t := TrainLogic.new(data, stops, 1, 1.0, 0.0)
	_run(t, 20.0)
	assert_false(t.closes(900.0))


func test_un_tren_parado_en_la_cabecera_antes_de_dar_la_vuelta_no_cierra_lo_que_tiene_delante() -> void:
	var t := TrainLogic.new(data, stops, 2, 1.0, 10.0)
	assert_false(t.closes(2200.0))
