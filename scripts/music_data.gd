class_name MusicData
extends Resource
## Pistas de música de cada momento y cómo se enlazan. Se edita en `data/music.tres`.
## Con una sola pista, esa pista se repite en bucle; con varias, van sonando al azar sin repetir.

@export_file("*.ogg") var menu: Array[String] = []
## La «radio» de la ciudad: mientras se busca el coche y se va a la base.
@export_file("*.ogg") var city: Array[String] = []
## Dentro de la base, buscando el caza.
@export_file("*.ogg") var base: Array[String] = []
## Huida en el caza.
@export_file("*.ogg") var escape: Array[String] = []
## Suenan una vez al ganar o al perder.
@export_file("*.ogg") var win: Array[String] = []
@export_file("*.ogg") var lose: Array[String] = []
## Segundos del fundido cruzado al cambiar de momento.
@export var crossfade: float = 2.0
## Segundos de silencio entre dos pistas de la radio de la ciudad.
@export var city_gap: float = 4.0


func tracks(mood: MusicLogic.Mood) -> Array[String]:
	match mood:
		MusicLogic.Mood.MENU:
			return menu
		MusicLogic.Mood.CITY:
			return city
		MusicLogic.Mood.BASE:
			return base
		MusicLogic.Mood.ESCAPE:
			return escape
		MusicLogic.Mood.WIN:
			return win
	return lose


func all_tracks() -> Array[String]:
	var out: Array[String] = []
	for list: Array[String] in [menu, city, base, escape, win, lose]:
		out.append_array(list)
	return out
