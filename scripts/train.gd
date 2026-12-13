class_name Train
extends Node3D
## Un tren de cercanías de tres coches que sigue la vía de `CityMap` (la marcha la lleva `TrainLogic`).
## Cada coche es un `AnimatableBody3D` (empuja lo que encuentra) con un `Area3D` algo mayor: lo que
## pilla con el tren en marcha (coches, el jugador) se lleva `hit_damage`.

const WIDTH: float = 2.9
const BODY_BOTTOM: float = 0.55
const BODY_TOP: float = 4.0
const WHITE: Color = Color(0.92, 0.92, 0.9)
const RED: Color = Color(0.8, 0.12, 0.12)
const BLUE: Color = Color(0.15, 0.3, 0.6)
const GLASS: Color = Color(0.12, 0.16, 0.2)
const DARK: Color = Color(0.18, 0.18, 0.2)

var map: CityMap
var logic: TrainLogic
var cars: Array[AnimatableBody3D] = []
var _hit_areas: Array[Area3D] = []


func setup(m: CityMap, d: TrainData, stops: PackedFloat32Array, at_stop: int, going: float, wait: float) -> void:
	map = m
	logic = TrainLogic.new(d, stops, at_stop, going, wait)
	for i: int in d.cars:
		var car := AnimatableBody3D.new()
		car.name = "Car%d" % i
		car.sync_to_physics = false
		car.collision_layer = Layers.WORLD
		car.collision_mask = 0
		var shape := BoxShape3D.new()
		shape.size = Vector3(WIDTH, BODY_TOP - BODY_BOTTOM, d.car_length)
		Build.collider(car, shape, Vector3(0, (BODY_TOP + BODY_BOTTOM) / 2.0, 0))
		_build_car(car, d, i == 0, i == d.cars - 1)
		var area := Area3D.new()
		area.collision_layer = 0
		area.collision_mask = Layers.PLAYER | Layers.VEHICLES | Layers.SOLDIERS
		var hit := BoxShape3D.new()
		hit.size = Vector3(WIDTH + 0.6, BODY_TOP - BODY_BOTTOM, d.car_length + 0.8)
		Build.collider(area, hit, Vector3(0, (BODY_TOP + BODY_BOTTOM) / 2.0, 0))
		car.add_child(area)
		add_child(car)
		cars.append(car)
		_hit_areas.append(area)
	_place()


## Avanza el tren y daña lo que pilla (lo llama `RailTraffic.tick`).
func tick(dt: float) -> void:
	logic.step(dt)
	_place()
	if logic.speed > logic.data.hit_speed:
		for area: Area3D in _hit_areas:
			for body: Node3D in area.get_overlapping_bodies():
				if body.has_method("hurt"):
					body.call("hurt", logic.data.hit_damage)


## Coloca cada coche entre sus dos bogies, en la vía por la que va el tren.
func _place() -> void:
	var d: TrainData = logic.data
	var pitch: float = d.car_length + d.car_gap
	for i: int in cars.size():
		var center: float = logic.s + (i - (cars.size() - 1) / 2.0) * pitch
		var a: Vector3 = _track_point(center - d.bogie_spacing / 2.0)
		var b: Vector3 = _track_point(center + d.bogie_spacing / 2.0)
		var mid: Vector3 = (a + b) / 2.0
		var fwd: Vector3 = (b - a).normalized()
		var basis := Basis.looking_at(fwd, Vector3.UP, true)  # +Z local hacia el final de la línea
		cars[i].global_transform = Transform3D(basis, mid)


## Punto de la vía por la que va el tren (a la derecha del sentido de la marcha) a `s` metros.
func _track_point(s: float) -> Vector3:
	var p: Vector3 = map.rail_point(s)
	var k: int = map.rail_segment(clampf(s, 0.0, map.rail_length()))
	var a: Vector3 = map.rail_pts[k]
	var b: Vector3 = map.rail_pts[k + 1]
	var left := Vector3(b.z - a.z, 0.0, -(b.x - a.x)).normalized()
	return p - left * logic.lane * RailwayBuilder.TRACK_OFFSET


## La caja de un coche con primitivas: bastidor y bogies, caja blanca con franjas, ventanas, puertas,
## techo; testeros con luna, faros y pilotos en los coches de los extremos; pantógrafo en el central.
func _build_car(car: Node3D, d: TrainData, first: bool, last: bool) -> void:
	var l: float = d.car_length
	var mid_h: float = (BODY_TOP + BODY_BOTTOM) / 2.0
	Build.box(car, Vector3(WIDTH, BODY_TOP - BODY_BOTTOM - 0.3, l), Vector3(0, mid_h - 0.15, 0), WHITE)
	Build.box(car, Vector3(WIDTH - 0.4, 0.35, l - 0.6), Vector3(0, BODY_TOP - 0.1, 0), Color(0.7, 0.7, 0.7))
	Build.box(car, Vector3(WIDTH - 0.3, 0.55, l - 2.0), Vector3(0, BODY_BOTTOM - 0.15, 0), DARK)
	for z: float in [-d.bogie_spacing / 2.0, d.bogie_spacing / 2.0]:
		Build.box(car, Vector3(2.3, 0.7, 3.0), Vector3(0, 0.35, z), Color(0.12, 0.12, 0.12))
	for side: float in [-1.0, 1.0]:
		var x: float = side * (WIDTH / 2.0 + 0.01)
		Build.box(car, Vector3(0.02, 0.28, l), Vector3(x, 1.35, 0), RED)
		Build.box(car, Vector3(0.02, 0.1, l), Vector3(x, 1.12, 0), BLUE)
		Build.box(car, Vector3(0.02, 0.95, l - 3.0), Vector3(x, 2.45, 0), GLASS)
		for z: float in [-l * 0.27, l * 0.27]:
			Build.box(car, Vector3(0.03, 2.2, 1.5), Vector3(x, 1.75, z), Color(0.55, 0.57, 0.6))
	if not first and not last:  # pantógrafo
		Build.box(car, Vector3(1.6, 0.08, 0.3), Vector3(0, BODY_TOP + 0.9, 0), DARK)
		Build.box(car, Vector3(0.08, 1.2, 0.08), Vector3(0, BODY_TOP + 0.4, 0), DARK, false, Vector3(0.6, 0, 0))
	if first:  # el primer coche (hacia el principio de la línea) lleva la cabina en -Z; el último, en +Z
		_build_cab(car, l, -1.0)
	if last:
		_build_cab(car, l, 1.0)


## Testero con cabina en el extremo `end` (+1: hacia +Z local).
func _build_cab(car: Node3D, l: float, end: float) -> void:
	var z: float = end * (l / 2.0 + 0.01)
	Build.box(car, Vector3(WIDTH - 0.5, 1.1, 0.03), Vector3(0, 2.6, z), GLASS)
	Build.box(car, Vector3(WIDTH, 0.35, 0.03), Vector3(0, 1.35, z), RED)
	for x: float in [-0.95, 0.95]:
		Build.sphere(car, 0.14, Vector3(x, 1.0, z), Color(1.0, 0.97, 0.85), 2.0)
		Build.sphere(car, 0.09, Vector3(x * 0.75, 1.0, z), Color(0.9, 0.1, 0.1), 1.5)
	Build.box(car, Vector3(WIDTH - 0.2, 0.4, 0.6), Vector3(0, BODY_BOTTOM - 0.05, z - end * 0.3), DARK)
