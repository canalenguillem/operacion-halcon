class_name Car
extends Vehicle
## Coche arcade. Los ajustes están en `data/car.tres`.

var data: CarData = preload("res://data/car.tres")
var color: Color = Color(0.8, 0.1, 0.1)
var model: Node3D
## Velocidad vertical (en el aire cae con la gravedad).
var _vy: float = 0.0


func _ready() -> void:
	hp = data.max_hp
	enter_range = data.enter_range
	floor_snap_length = data.floor_snap
	floor_max_angle = deg_to_rad(50.0)
	# caja de 2 × 1,3 × 4,4 m con los bajos achaflanados por los cuatro lados (0,3 m de alto en 0,6 m
	# delante y detrás, 0,25 m en 0,25 m a los lados): con el fondo plano, cualquier canto de pocos
	# centímetros (entre dos tableros de un puente, una junta del asfalto, el borde de una calle que
	# se solapa con otra en un cruce) lo paraba en seco; la cara inclinada cuenta como suelo y sube
	var sh := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			pts.append(Vector3(sx * 1.0, 0.65, sz * 2.2))
			pts.append(Vector3(sx * 1.0, -0.35, sz * 2.2))
			pts.append(Vector3(sx * 1.0, -0.4, sz * 1.6))
			pts.append(Vector3(sx * 0.75, -0.65, sz * 1.6))
	sh.points = pts
	Build.collider(self, sh, Vector3(0, 0.65, 0))
	model = Node3D.new()
	add_child(model)
	# perfiles laterales (alto, largo) extruidos a lo ancho del coche
	var side := Vector3(0, 0, PI / 2.0)
	var body := PackedVector2Array([Vector2(0.3, -2.2), Vector2(0.78, -2.16), Vector2(0.95, -0.85), Vector2(0.95, 1.95), Vector2(0.85, 2.2), Vector2(0.3, 2.2)])
	Build.extrude(model, body, 2.0, Vector3.ZERO, color, side)
	var cabin := PackedVector2Array([Vector2(0.95, -0.85), Vector2(1.4, -0.15), Vector2(1.4, 1.05), Vector2(0.95, 1.7)])
	Build.extrude(model, cabin, 1.72, Vector3.ZERO, Color(0.08, 0.12, 0.18), side)
	Build.box(model, Vector3(1.76, 0.06, 1.24), Vector3(0, 1.42, 0.45), color)
	var dark := Color(0.06, 0.06, 0.06)
	for sz: float in [-1.0, 1.0]:
		Build.box(model, Vector3(2.06, 0.2, 0.16), Vector3(0, 0.4, sz * 2.2), Color(0.12, 0.12, 0.13))
	Build.box(model, Vector3(1.0, 0.16, 0.06), Vector3(0, 0.62, -2.19), Color(0.1, 0.1, 0.1))
	var head := BoxMesh.new()
	head.size = Vector3(0.42, 0.16, 0.1)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.4, 1.4]:
			Build.cyl(model, 0.38, 0.3, Vector3(sx * 0.92, 0.38, sz), dark, Vector3(0, 0, PI / 2.0))
			Build.cyl(model, 0.2, 0.32, Vector3(sx * 0.92, 0.38, sz), Color(0.7, 0.7, 0.72), Vector3(0, 0, PI / 2.0))
		Build.box(model, Vector3(0.1, 0.1, 0.18), Vector3(sx * 1.02, 1.0, -0.75), color)
		Build.mesh(model, head, Vector3(sx * 0.68, 0.66, -2.17), Color(1, 1, 0.8), Vector3.ZERO, 2.0)
		Build.mesh(model, head, Vector3(sx * 0.68, 0.72, 2.19), Color(0.9, 0.05, 0.05), Vector3.ZERO, 1.5)


func can_exit() -> bool:
	return absf(speed) < data.exit_speed


func _physics_process(dt: float) -> void:
	var throttle: float = 0.0
	var steer: float = 0.0
	var handbrake: bool = false
	if controlled():
		throttle = Input.get_axis("back", "forward")
		steer = Input.get_axis("right", "left")
		handbrake = Input.is_action_pressed("jump")

	speed = CarLogic.next_speed(speed, throttle, handbrake, dt, data)
	rotate_y(CarLogic.turn_rate(speed, steer, data) * dt)
	var forward: Vector3 = -global_transform.basis.z
	var up: Vector3 = Vector3.UP
	if is_on_floor():
		# sigue la pendiente del suelo y se queda pegado a él
		up = get_floor_normal()
		velocity = CarLogic.along_slope(forward, up) * speed + Vector3(0, -1.0, 0)
		_vy = 0.0
	else:
		_vy -= data.gravity * dt
		velocity = forward * speed + Vector3(0, _vy, 0)
	move_and_slide()
	# la carrocería se inclina con la cuesta (el cuerpo de colisión sigue recto)
	var local_up: Vector3 = (global_transform.basis.inverse() * up).normalized()
	var want := Basis(Quaternion(Vector3.UP, local_up))
	model.basis = model.basis.slerp(want, clampf(data.tilt_speed * dt, 0.0, 1.0)).orthonormalized()
	resolve_bumps(forward, data.min_impact, data.impact_damage, data.run_over_speed)
	update_smoke(data.max_hp, Vector3(0, 1.0, -1.6))


func hurt(d: float) -> void:
	if dead:
		return
	hp -= d
	if hp <= 0.0:
		hp = 0.0
		dead = true
		speed = 0.0
		for c: Node in model.get_children():
			if c is MeshInstance3D:
				(c as MeshInstance3D).material_override = Build.mat(Color(0.08, 0.07, 0.06))
		main.effects.explosion(global_position + Vector3.UP, 7.0)
		if driver:
			main.driving.eject(data.eject_damage)
