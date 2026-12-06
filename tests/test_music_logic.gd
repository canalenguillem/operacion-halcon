extends GutTest
## Música: qué ambiente toca en cada momento y orden de las pistas (lógica pura).

const S := MissionState.Stage
const M := MusicLogic.Mood


func test_el_menu_manda_sobre_todo() -> void:
	assert_eq(MusicLogic.mood_for(true, S.ESCAPE, false), M.MENU)


func test_cada_etapa_tiene_su_ambiente() -> void:
	assert_eq(MusicLogic.mood_for(false, S.GET_CAR, false), M.CITY)
	assert_eq(MusicLogic.mood_for(false, S.GO_BASE, false), M.CITY)
	assert_eq(MusicLogic.mood_for(false, S.GET_JET, false), M.BASE)
	assert_eq(MusicLogic.mood_for(false, S.ESCAPE, false), M.ESCAPE)


func test_ganar_y_perder() -> void:
	assert_eq(MusicLogic.mood_for(false, S.WON, true), M.WIN)
	assert_eq(MusicLogic.mood_for(false, S.ESCAPE, true), M.LOSE)
	assert_eq(MusicLogic.mood_for(false, S.GET_CAR, true), M.LOSE)


func test_los_finales_no_se_repiten() -> void:
	assert_false(MusicLogic.repeats(M.WIN))
	assert_false(MusicLogic.repeats(M.LOSE))
	assert_true(MusicLogic.repeats(M.CITY))


func test_la_radio_no_repite_la_ultima_pista_y_las_usa_todas() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var seen: Dictionary[int, bool] = {}
	var last: int = -1
	for i: int in 200:
		var n: int = MusicLogic.next_index(5, last, rng)
		assert_between(n, 0, 4)
		assert_ne(n, last)
		seen[n] = true
		last = n
	assert_eq(seen.size(), 5)


func test_una_sola_pista_siempre_es_la_misma() -> void:
	var rng := RandomNumberGenerator.new()
	assert_eq(MusicLogic.next_index(1, 0, rng), 0)
	assert_eq(MusicLogic.next_index(0, -1, rng), 0)


func test_existen_todas_las_pistas_de_musica() -> void:
	var data: MusicData = load("res://data/music.tres") as MusicData
	assert_false(data.city.is_empty(), "la ciudad necesita música")
	for path: String in data.all_tracks():
		assert_true(ResourceLoader.exists(path), "falta " + path)
