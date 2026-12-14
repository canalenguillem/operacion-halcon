class_name Car
extends Vehicle
## Coche arcade. Los ajustes están en `data/car.tres`.

const SCENE: PackedScene = preload("res://assets/models/car.glb")
## Centra la carrocería en la caja de colisión.
const BODY_OFFSET: float = 0.22
## Centro de cada rueda en el modelo: las dos primeras son las de delante.
const WHEELS: Array[Vector3] = [Vector3(-0.98, 0.385, -1.49), Vector3(0.98, 0.385, -1.49), Vector3(-0.98, 0.385, 1.31), Vector3(0.98, 0.385, 1.31)]
const WHEEL_RADIUS: float = 0.385
const WHEEL_STEER: float = 0.5
## Metros por encima y por debajo del coche en los que se busca el suelo de cada rueda.
const GROUND_PROBE: float = 1.2

var data: CarData = preload("res://data/car.tres")
var color: Color = Color(0.8, 0.1, 0.1)
var model: Node3D
## Ejes de las ruedas: giran al rodar y los de delante, además, con la dirección.
var hubs: Array[Node3D] = []
var _roll: float = 0.0
var _steer: float = 0.0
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
	_build_model()


## Carrocería y ruedas de `assets/models/car.glb`, con la pintura del color del coche.
func _build_model() -> void:
	var scene: Node3D = SCENE.instantiate() as Node3D
	var body: MeshInstance3D = scene.find_child("Body", true, false) as MeshInstance3D
	var wheel: MeshInstance3D = scene.find_child("Wheel", true, false) as MeshInstance3D
	var shell := MeshInstance3D.new()
	shell.mesh = body.mesh
	shell.position.z = BODY_OFFSET
	model.add_child(shell)
	_paint(shell)
	for at: Vector3 in WHEELS:
		var hub := Node3D.new()
		hub.position = at + Vector3(0, 0, BODY_OFFSET)
		model.add_child(hub)
		var w := MeshInstance3D.new()
		w.mesh = wheel.mesh
		w.rotation.y = 0.0 if at.x > 0.0 else PI  # la llanta, hacia fuera
		hub.add_child(w)
		_paint(w)
		hubs.append(hub)
	scene.free()


func _paint(mi: MeshInstance3D) -> void:
	for k: int in mi.mesh.get_surface_count():
		var part: String = str(mi.mesh.surface_get_material(k).resource_name).trim_prefix("M_")
		mi.set_surface_override_material(k, _material(part, color))


static var _mats: Dictionary = {}


static func _material(part: String, paint: Color) -> StandardMaterial3D:
	var key: String = part if part != "Paint" else "Paint|" + paint.to_html()
	if _mats.has(key):
		return _mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.roughness = 0.6
	match part:
		"Paint":
			m.albedo_color = paint
			m.metallic = 0.35
			m.roughness = 0.32
			m.clearcoat_enabled = true
			m.clearcoat = 1.0
			m.clearcoat_roughness = 0.04
		"Trim":
			m.albedo_color = Color(0.03, 0.03, 0.035)
			m.roughness = 0.25
		"Glass":
			m.albedo_color = Color(0.02, 0.03, 0.04, 0.72)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.04
			m.metallic_specular = 0.9
		"Metal":
			m.albedo_color = Color(0.55, 0.56, 0.58)
			m.metallic = 0.9
			m.roughness = 0.3
		"Rubber":
			m.albedo_color = Color(0.025, 0.025, 0.027)
			m.roughness = 0.95
		"Seats":
			m.albedo_color = Color(0.25, 0.06, 0.05)
		"Headlight":
			m.albedo_color = Color(1, 1, 0.92)
			m.emission_enabled = true
			m.emission = Color(1, 1, 0.9)
			m.emission_energy_multiplier = 2.5
		"Brakelight":
			m.albedo_color = Color(0.6, 0.02, 0.02)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.04, 0.03)
			m.emission_energy_multiplier = 1.8
		_:
			m.albedo_color = Color(0.035, 0.035, 0.04)
	_mats[key] = m
	return m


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
	_settle(dt)
	_turn_wheels(steer, dt)
	resolve_bumps(forward, data.min_impact, data.impact_damage, data.run_over_speed)
	update_smoke(data.max_hp, Vector3(0, 1.0, -1.6))


## Apoya la carrocería en el suelo que hay bajo las cuatro ruedas (el cuerpo de colisión sigue recto).
## No vale la normal del contacto: es la de un solo punto, y en un cambio de rasante enterraba el morro.
func _settle(dt: float) -> void:
	var want := Transform3D.IDENTITY
	if is_on_floor():
		var ground: PackedFloat32Array = PackedFloat32Array()
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		for at: Vector3 in WHEELS:
			var p: Vector3 = global_transform * Vector3(at.x, 0, at.z + BODY_OFFSET)
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * GROUND_PROBE, p + Vector3.DOWN * GROUND_PROBE, Layers.WORLD)
			var hit: Dictionary = space.intersect_ray(q)
			ground.append((hit["position"] as Vector3).y - global_position.y if not hit.is_empty() else NAN)
		want = CarLogic.rest_pose(ground, WHEELS[2].z - WHEELS[0].z, WHEELS[1].x - WHEELS[0].x, (WHEELS[0].z + WHEELS[2].z) / 2.0 + BODY_OFFSET)
	var k: float = clampf(data.tilt_speed * dt, 0.0, 1.0)
	model.basis = model.basis.slerp(want.basis, k).orthonormalized()
	model.position = model.position.lerp(want.origin, k)


func _turn_wheels(steer: float, dt: float) -> void:
	_roll = fmod(_roll + speed / WHEEL_RADIUS * dt, TAU)
	_steer = move_toward(_steer, steer * WHEEL_STEER, 3.0 * dt)
	for k: int in hubs.size():
		hubs[k].basis = Basis(Vector3.UP, _steer if k < 2 else 0.0) * Basis(Vector3.RIGHT, -_roll)


func hurt(d: float) -> void:
	if dead:
		return
	hp -= d
	if hp <= 0.0:
		hp = 0.0
		dead = true
		speed = 0.0
		for c: Node in model.find_children("*", "MeshInstance3D", true, false):
			(c as MeshInstance3D).material_override = Build.mat(Color(0.08, 0.07, 0.06))
		main.effects.explosion(global_position + Vector3.UP, 7.0)
		if driver:
			main.driving.eject(data.eject_damage)
