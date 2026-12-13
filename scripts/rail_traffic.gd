class_name RailTraffic
extends Node
## El servicio de cercanías: dos trenes (`Train`) que van y vienen por toda la línea en sentidos
## contrarios (así cada uno va por su vía y no se cruzan en la misma), y las barreras y luces de los
## pasos a nivel, que se cierran cuando se acerca un tren.

const DATA: TrainData = preload("res://data/train.tres")
const LIGHT_ON: Color = Color(1.0, 0.12, 0.08)
const LIGHT_OFF: Color = Color(0.35, 0.05, 0.05)
## Ángulo de la barrera subida (grados) y medio periodo del parpadeo (segundos).
const GATE_UP: float = 80.0
const BLINK: float = 0.5

var main: Main
var trains: Array[Train] = []
## Si cada paso a nivel tiene que estar cerrado ahora.
var closed: Array[bool] = []
var _blink: float = 0.0


func setup() -> void:
	var map: CityMap = main.world.map
	if map.rail_stations.size() < 2:
		return
	var stops := PackedFloat32Array()
	for st: Dictionary in map.rail_stations:
		stops.append(float(st["s"]))
	# uno sale de Villalba y otro del aeropuerto (donde empieza la misión), con unos segundos de diferencia
	for spec: Array in [[0, 1.0, 6.0], [stops.size() - 1, -1.0, 12.0]]:
		var t := Train.new()
		t.name = "Train%d" % trains.size()
		add_child(t)
		t.setup(map, DATA, stops, int(spec[0]), float(spec[1]), float(spec[2]))
		trains.append(t)
	closed.resize(map.rail_crossings.size())
	closed.fill(false)


func tick(dt: float) -> void:
	var map: CityMap = main.world.map
	for t: Train in trains:
		t.tick(dt)
	for c: int in map.rail_crossings.size():
		var p: float = float(map.rail_crossings[c]["s"])
		var any: bool = false
		for t: Train in trains:
			any = any or t.logic.closes(p)
		closed[c] = any
	var railway: RailwayBuilder = main.world.railway
	if railway == null:
		return
	_blink = fmod(_blink + dt, BLINK * 2.0)
	var step: float = deg_to_rad(DATA.gate_speed) * dt
	for g: int in railway.gates.size():
		var shut: bool = closed[railway.gate_crossing[g]]
		var pivot: Node3D = railway.gates[g]
		pivot.rotation.z = move_toward(pivot.rotation.z, 0.0 if shut else deg_to_rad(GATE_UP), step)
		# las dos luces de cada poste, alternas mientras el paso está cerrado o cerrándose
		var down: bool = shut or pivot.rotation.z < deg_to_rad(GATE_UP) - 0.01
		for i: int in 2:
			var lit: bool = down and ((_blink < BLINK) == (i == 0))
			railway.gate_lights[g * 2 + i].material_override = Build.mat(LIGHT_ON, 3.0) if lit else Build.mat(LIGHT_OFF)
