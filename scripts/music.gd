class_name Music
extends Node
## Música de fondo: cambia de pista según el momento de la partida (`MusicLogic.Mood`)
## con un fundido cruzado. Las pistas están en `data/music.tres` (ver `docs/CREDITS.md`).

const SILENT_DB: float = -40.0

## Lo que sonaba al salir de la escena, para seguir por el mismo punto al reiniciar la misión.
static var _saved_mood: int = -1
static var _saved_track: String = ""
static var _saved_pos: float = 0.0

var data: MusicData = preload("res://data/music.tres")
var mood: int = -1
var _rng := RandomNumberGenerator.new()
var _players: Array[AudioStreamPlayer] = []
var _fades: Array[Tween] = [null, null]
var _current: int = 0
var _track: String = ""
var _last_index: int = -1
## Segundos que faltan para la siguiente pista de la radio (−1: no hay ninguna esperando).
var _wait: float = -1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for i: int in 2:
		var p := AudioStreamPlayer.new()
		p.bus = Sfx.BUS_MUSIC
		p.finished.connect(_on_finished.bind(p))
		add_child(p)
		_players.append(p)


func _exit_tree() -> void:
	_saved_mood = mood
	_saved_track = _track
	var p: AudioStreamPlayer = _players[_current]
	_saved_pos = p.get_playback_position() if p.playing else 0.0


func _process(dt: float) -> void:
	if _wait < 0.0:
		return
	_wait -= dt
	if _wait <= 0.0:
		_wait = -1.0
		_play_next(0.0)


## Pide un ambiente; si ya es el que suena, no hace nada.
func set_mood(m: MusicLogic.Mood) -> void:
	if m == mood:
		return
	var first: bool = mood == -1
	mood = m
	_last_index = -1
	_wait = -1.0
	if first and m == _saved_mood and _saved_track != "":  # misión reiniciada: sigue la misma pista
		_last_index = data.tracks(m).find(_saved_track)
		_start(_saved_track, _saved_pos, 0.0)
		return
	_play_next(0.0 if first else data.crossfade)


func _play_next(fade: float) -> void:
	var list: Array[String] = data.tracks(mood)
	if list.is_empty():
		_start("", 0.0, fade)
		return
	_last_index = MusicLogic.next_index(list.size(), _last_index, _rng)
	_start(list[_last_index], 0.0, fade)


## Funde lo que suena hacia el silencio y arranca `path` (vacío: solo silencio).
func _start(path: String, from: float, fade: float) -> void:
	var old: AudioStreamPlayer = _players[_current]
	_kill_fade(_current)
	if old.playing:
		if fade > 0.0:
			_fades[_current] = create_tween()
			_fades[_current].tween_property(old, "volume_db", SILENT_DB, fade)
			_fades[_current].tween_callback(old.stop)
		else:
			old.stop()
	_track = path
	if path == "":
		return
	_current = 1 - _current
	_kill_fade(_current)
	var p: AudioStreamPlayer = _players[_current]
	var stream: AudioStreamOggVorbis = load(path) as AudioStreamOggVorbis
	# una pista sola se repite sin cortes; si hay varias, al acabar se elige otra
	stream.loop = MusicLogic.repeats(mood) and data.tracks(mood).size() == 1
	p.stream = stream
	p.volume_db = SILENT_DB if fade > 0.0 else 0.0
	p.play(from)
	if fade > 0.0:
		_fades[_current] = create_tween()
		_fades[_current].tween_property(p, "volume_db", 0.0, fade)


func _kill_fade(i: int) -> void:
	if _fades[i] != null:
		_fades[i].kill()
		_fades[i] = null


func _on_finished(p: AudioStreamPlayer) -> void:
	if p != _players[_current] or not MusicLogic.repeats(mood):
		return
	_wait = data.city_gap if mood == MusicLogic.Mood.CITY else 0.0
	if _wait <= 0.0:
		_wait = -1.0
		_play_next(0.0)
