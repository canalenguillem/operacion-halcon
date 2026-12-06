class_name MusicLogic
extends RefCounted
## Lógica pura de la música, con tests en `tests/test_music_logic.gd`:
## qué ambiente toca según el momento de la partida y qué pista suena después.

enum Mood { MENU, CITY, BASE, ESCAPE, WIN, LOSE }


## Ambiente según el momento: menú principal, etapa de la misión o final.
static func mood_for(in_menu: bool, stage: MissionState.Stage, over: bool) -> Mood:
	if in_menu:
		return Mood.MENU
	if stage == MissionState.Stage.WON:
		return Mood.WIN
	if over:
		return Mood.LOSE
	match stage:
		MissionState.Stage.GET_JET:
			return Mood.BASE
		MissionState.Stage.ESCAPE:
			return Mood.ESCAPE
	return Mood.CITY


## Las músicas de final suenan una vez; las demás siguen sonando.
static func repeats(mood: Mood) -> bool:
	return mood != Mood.WIN and mood != Mood.LOSE


## Siguiente pista de una lista de `count`, al azar y sin repetir la última (`last`, -1 si no hay).
static func next_index(count: int, last: int, rng: RandomNumberGenerator) -> int:
	if count <= 1:
		return 0
	var i: int = rng.randi_range(0, count - 2)
	if last >= 0 and i >= last:
		i += 1
	return i
