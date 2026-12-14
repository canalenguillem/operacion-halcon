class_name TrainData
extends Resource
## Ajustes del tren de cercanías. Se editan en `data/train.tres`. Velocidades en m/s.

@export_group("Marcha")
## 80 km/h.
@export var max_speed: float = 22.0
@export var acceleration: float = 0.9
@export var deceleration: float = 1.1
## Segundos parado en cada estación.
@export var dwell: float = 20.0
## Metros que tarda en pasar de una vía a la otra al salir de una cabecera.
@export var crossover: float = 70.0

@export_group("Coches")
@export var cars: int = 3
@export var car_length: float = 21.5
@export var car_gap: float = 1.0
## Distancia entre los dos bogies de cada coche.
@export var bogie_spacing: float = 15.0

@export_group("Pasos a nivel")
## Segundos antes de que llegue el tren en que se bajan las barreras.
@export var warn_time: float = 14.0
## Metros de más, a cada lado del tren, que las barreras siguen bajadas.
@export var clear_margin: float = 8.0
## Grados por segundo que gira la barrera.
@export var gate_speed: float = 45.0

@export_group("Atropello")
## Por encima de esta velocidad, lo que pilla el tren se lleva este daño (coches y jugador).
@export var hit_speed: float = 2.0
@export var hit_damage: float = 999.0
