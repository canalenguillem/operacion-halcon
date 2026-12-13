class_name TrainLogic
extends RefCounted
## Marcha de un tren por la línea, sin nodos (tests en `tests/test_train_logic.gd`).
## `s` es la posición del centro del tren a lo largo de la vía (metros desde el primer punto).
## Va y viene entre la primera y la última parada, parando centrado en cada andén; circula por la vía
## de su derecha (`lane`: +1 o -1, el signo del sentido de la marcha) y al salir de una cabecera se
## cambia de vía poco a poco, como por una escape.

var data: TrainData
## Centro de cada andén, de menor a mayor.
var stops: PackedFloat32Array
var s: float = 0.0
var speed: float = 0.0
## Sentido de la marcha: +1 hacia el final de la línea, -1 hacia el principio.
var dir: float = 1.0
## Segundos que le quedan parado.
var dwell: float = 0.0
## Vía por la que va: de -1 a +1 (en marcha normal, igual a `dir`).
var lane: float = 1.0


func _init(d: TrainData, stop_points: PackedFloat32Array, at_stop: int, going: float, wait: float) -> void:
	data = d
	stops = stop_points
	s = stops[at_stop]
	dir = going
	lane = going
	dwell = wait


## Longitud del tren (de testero a testero).
func length() -> float:
	return data.cars * data.car_length + (data.cars - 1) * data.car_gap


## La próxima parada en el sentido de la marcha (la que no se ha pasado todavía).
func next_stop() -> float:
	if dir > 0.0:
		for p: float in stops:
			if p > s + 0.01:
				return p
		return stops[-1]
	for i: int in range(stops.size() - 1, -1, -1):
		if stops[i] < s - 0.01:
			return stops[i]
	return stops[0]


func at_terminal() -> bool:
	return (dir > 0.0 and s >= stops[-1] - 0.01) or (dir < 0.0 and s <= stops[0] + 0.01)


func step(dt: float) -> void:
	if dwell > 0.0:
		dwell -= dt
		if dwell <= 0.0:
			dwell = 0.0
			if at_terminal():
				dir = -dir  # da la vuelta (y se cambia de vía al salir)
		return
	var target: float = next_stop()
	var dist: float = absf(target - s)
	# frena justo para parar en el andén: v² = 2·a·d
	var limit: float = sqrt(2.0 * data.deceleration * dist)
	speed = minf(minf(speed + data.acceleration * dt, data.max_speed), limit)
	var move: float = speed * dt
	if move >= dist or dist < 0.05:
		s = target
		speed = 0.0
		dwell = data.dwell
	else:
		s += dir * move
	# cambio de vía: hacia la de la derecha a lo largo de `crossover` metros
	lane = move_toward(lane, dir, 2.0 * move / data.crossover)


## Segundos (aproximados) hasta que la cabeza del tren llegue al punto `p` de la vía; INF si el tren
## no va hacia él.
func time_to(p: float) -> float:
	var front: float = s + dir * length() / 2.0
	var d: float = dir * (p - front)
	if d < 0.0:
		return INF
	var travel: float = d / speed if speed > 3.0 else sqrt(2.0 * d / data.acceleration)
	return dwell + travel


## ¿Ocupa el tren (con su margen) el punto `p` de la vía?
func covers(p: float) -> bool:
	return absf(p - s) <= length() / 2.0 + data.clear_margin


## ¿Tiene que estar cerrado un paso a nivel en `p` por este tren? Si lo ocupa o si llega en menos de
## `warn_time` segundos (a no ser que antes pare y dé la vuelta en una cabecera).
func closes(p: float) -> bool:
	if covers(p):
		return true
	if at_terminal() and dwell > 0.0:
		return false  # va a dar la vuelta: no viene
	return time_to(p) < data.warn_time
