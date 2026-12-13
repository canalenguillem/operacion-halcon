class_name Humanoid
extends Node3D
## Persona (jugador y soldados): el modelo de `assets/models/person.glb` con el esqueleto movido por
## código. Al andar, las piernas avanzan según la distancia recorrida; al apuntar, los brazos se
## colocan para que las manos lleguen al arma. El frente es -Z. Los pies están en y = 0.

const STRIDE: float = 2.4  # radianes de fase por metro andado
const MAX_SWING: float = 0.75
const FULL_SWING_SPEED: float = 4.0
const SCENE: PackedScene = preload("res://assets/models/person.glb")
const TEXTURES: String = "res://assets/textures/people/"
## Escala del modelo para que mida 1,78 m.
const HEIGHT: float = 1.78
const SIDES: Array[String] = ["l", "r"]
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]

var phase: float = 0.0
## Cuánto apunta, de 0 (brazos sueltos) a 1.
var aim: float = 0.0
var skeleton: Skeleton3D
var gun: Node3D
var _rifle: bool = false
var _bone: Dictionary = {}  # nombre → índice
var _rest: Array[Transform3D] = []  # reposo de cada hueso en el espacio del esqueleto
var _turn: Array[Basis] = []  # giro de cada hueso en el espacio del esqueleto, este fotograma
var _pos: Array[Vector3] = []
var _scale: float = 1.0

static var _mats: Dictionary = {}


## Ángulo de la pierna izquierda (la derecha va al revés). Parado: 0.
static func swing(at_phase: float, speed: float) -> float:
	return sin(at_phase) * MAX_SWING * clampf(speed / FULL_SWING_SPEED, 0.0, 1.0)


## `soldier`: uniforme, casco, mochila y fusil; si no, ropa de calle y pistola.
func build(soldier: bool) -> void:
	_rifle = soldier
	var body: Node3D = SCENE.instantiate() as Node3D
	body.rotation.y = PI  # el modelo mira a +Z
	add_child(body)
	skeleton = body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for c: Node in body.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = c as MeshInstance3D
		var part: String = str(mi.mesh.surface_get_material(0).resource_name).trim_prefix("P_")
		if soldier and part == "Hair":
			mi.visible = false
			continue
		mi.set_surface_override_material(0, _material(part, soldier))
		# los huesos se mueven sin avisar a la caja de la malla: se agranda para que no desaparezca
		mi.custom_aabb = AABB(Vector3(-1.2, -0.3, -1.2), Vector3(2.4, 2.6, 2.4))
	for i: int in skeleton.get_bone_count():
		_bone[skeleton.get_bone_name(i)] = i
		_rest.append(skeleton.get_bone_global_rest(i))
		_turn.append(_rest[i].basis)
		_pos.append(_rest[i].origin)
	var head_top: float = _rest[_bone["head"]].origin.y + 0.2
	_scale = HEIGHT / head_top
	body.scale = Vector3.ONE * _scale
	_curl_fingers()
	if soldier:
		_dress_soldier()
	gun = Node3D.new()
	add_child(gun)
	_build_gun()
	_pose(0.0)


static func _material(part: String, soldier: bool) -> StandardMaterial3D:
	var key := "%s|%s" % [part, soldier]
	if _mats.has(key):
		return _mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.roughness = 0.9
	m.metallic_specular = 0.3
	var file: String = "%s.jpg" % part.to_lower()
	match part:
		"Suit":
			file = "suit_army.jpg" if soldier else "suit.jpg"
			m.normal_enabled = true
			m.normal_texture = load(TEXTURES + "suit_normal.jpg") as Texture2D
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"Skin":
			m.roughness = 0.6
		"Shoes":
			if soldier:
				m.albedo_color = Color(0.16, 0.14, 0.12)
		"Eyes":
			file = "eye.jpg"
			m.roughness = 0.2
		"Hair":
			file = "hair.png"
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.4
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = load(TEXTURES + file) as Texture2D
	_mats[key] = m
	return m


## Casco y mochila, sujetos a sus huesos.
func _dress_soldier() -> void:
	var olive := Color(0.15, 0.18, 0.1)
	var helmet: Node3D = _attach("head")
	var dome := SphereMesh.new()
	dome.radius = 0.128
	dome.height = 0.15
	dome.is_hemisphere = true
	dome.radial_segments = 24
	dome.rings = 8
	# ladeado hacia atrás para dejar la frente libre
	var shell: MeshInstance3D = Build.mesh(helmet, dome, Vector3(0, 0.078, 0.008), olive, Vector3(-0.14, 0, 0))
	shell.scale = Vector3(0.94, 1.0, 1.1)
	var rim: MeshInstance3D = Build.cyl(helmet, 0.13, 0.018, Vector3(0, 0.078, 0.008), olive.darkened(0.25), Vector3(-0.14, 0, 0))
	rim.scale = Vector3(0.94, 1.0, 1.1)
	for s: float in [-1.0, 1.0]:
		Build.box(helmet, Vector3(0.008, 0.12, 0.018), Vector3(s * 0.08, 0.02, 0.03), olive.darkened(0.4))
	var pack: Node3D = _attach("spine_03")
	Build.box(pack, Vector3(0.28, 0.34, 0.12), Vector3(0, -0.02, -0.185), olive)
	Build.box(pack, Vector3(0.24, 0.14, 0.06), Vector3(0, -0.08, -0.27), olive.darkened(0.15))
	for s: float in [-1.0, 1.0]:
		Build.box(pack, Vector3(0.05, 0.32, 0.03), Vector3(s * 0.1, 0.02, 0.155), olive.darkened(0.2))


## Nodo que sigue al hueso, con los ejes del modelo (Y arriba, +Z delante) en la postura de reposo.
func _attach(bone: String) -> Node3D:
	var holder := BoneAttachment3D.new()
	holder.bone_name = bone
	skeleton.add_child(holder)
	var n := Node3D.new()
	n.basis = _rest[_bone[bone]].basis.inverse()
	holder.add_child(n)
	return n


## Cañón hacia -Z, con la empuñadura en el origen.
func _build_gun() -> void:
	var dark := Color(0.05, 0.05, 0.06)
	var grip := Color(0.12, 0.1, 0.09)
	if _rifle:
		Build.box(gun, Vector3(0.045, 0.08, 0.34), Vector3(0, 0.05, -0.1), dark)
		Build.box(gun, Vector3(0.05, 0.055, 0.22), Vector3(0, 0.05, -0.36), grip)
		Build.cyl(gun, 0.011, 0.24, Vector3(0, 0.06, -0.56), dark, Vector3(PI / 2.0, 0, 0))
		Build.box(gun, Vector3(0.04, 0.1, 0.22), Vector3(0, 0.03, 0.17), grip)
		Build.box(gun, Vector3(0.035, 0.17, 0.06), Vector3(0, -0.06, -0.16), dark, false, Vector3(0.25, 0, 0))
		Build.box(gun, Vector3(0.035, 0.1, 0.045), Vector3(0, -0.02, 0.01), grip, false, Vector3(-0.3, 0, 0))
		Build.box(gun, Vector3(0.02, 0.035, 0.1), Vector3(0, 0.11, -0.12), dark)
	else:
		Build.box(gun, Vector3(0.03, 0.035, 0.19), Vector3(0, 0.055, -0.06), dark)
		Build.box(gun, Vector3(0.028, 0.11, 0.045), Vector3(0, -0.005, 0.015), grip, false, Vector3(-0.2, 0, 0))


## Cierra un poco las manos: gira cada falange alrededor de la línea de los nudillos.
func _curl_fingers() -> void:
	for s: String in SIDES:
		var knuckles: Vector3 = (_rest[_bone["index_01_" + s]].origin - _rest[_bone["pinky_01_" + s]].origin).normalized()
		var sign_: float = 1.0 if s == "l" else -1.0
		for f: String in FINGERS:
			for k: int in 3:
				var i: int = _bone["%s_0%d_%s" % [f, k + 1, s]]
				var axis: Vector3 = (_rest[i].basis.inverse() * knuckles).normalized()
				skeleton.set_bone_pose_rotation(i, skeleton.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(axis, sign_ * -0.6))


## Llamar cada fotograma con la velocidad horizontal. Con `aiming` las manos llevan el arma al frente.
func animate(speed: float, dt: float, aiming: bool) -> void:
	phase = fmod(phase + speed * STRIDE * dt, TAU)
	aim = move_toward(aim, 1.0 if aiming else 0.0, 7.0 * dt)
	_pose(speed)


# ---------------------------------------------------------------- postura
# En el espacio del esqueleto: +Z delante, +X la izquierda de la persona.

func _pose(speed: float) -> void:
	var go: float = clampf(speed / FULL_SWING_SPEED, 0.0, 1.0)
	var run: float = smoothstep(3.0, 7.0, speed)
	var s: float = sin(phase)
	_place("Root", Basis.IDENTITY)
	_place("pelvis", Basis(Vector3.UP, -0.12 * s * go))
	# piernas: la izquierda va con `s` y la derecha al revés; la rodilla se dobla al traer la pierna delante
	var lowest: float = 1e9
	for side: String in SIDES:
		var d: float = 1.0 if side == "l" else -1.0
		var a: float = swing(phase if d > 0.0 else phase + PI, speed) * lerpf(0.62, 0.95, run) + 0.1 * run
		var lift: float = maxf(0.0, cos(phase) * d)
		var knee: float = 0.06 + go * (0.1 + lerpf(0.75, 1.55, run) * lift)
		_aim_bone("thigh_" + side, "calf_" + side, Vector3(d * 0.06, -cos(a), sin(a)))
		_aim_bone("calf_" + side, "foot_" + side, Vector3(d * 0.02, -cos(a - knee), sin(a - knee)))
		_place("foot_" + side, Basis(Vector3.RIGHT, (knee - a) * 0.55 * go))
		_place("ball_" + side, _turn[_bone["foot_" + side]] * _rest[_bone["foot_" + side]].basis.inverse())
		lowest = minf(lowest, _pos[_bone["foot_" + side]].y)
	# andando, el pie más bajo toca el suelo; corriendo hay un momento en el aire entre zancadas
	skeleton.position.y = (_rest[_bone["foot_l"]].origin.y - lowest) * lerpf(1.0, 0.3, run)
	# tronco: se inclina al correr, gira contra la cadera y, con el fusil, se pone de medio lado
	var lean: float = 0.04 * go + 0.16 * run * (1.0 - aim)
	var twist: float = 0.16 * s * go * (1.0 - aim)
	for k: int in 3:
		var part: float = (k + 1) / 3.0
		_place("spine_0%d" % (k + 1), Basis(Vector3.UP, twist * part) * Basis(Vector3.RIGHT, lean * part))
	_place("neck_01", Basis(Vector3.RIGHT, lean * 0.4))
	_place("head", Basis(Vector3.RIGHT, 0.1 * aim if _rifle else 0.0))
	for side: String in SIDES:
		_place("clavicle_" + side, _turn[_bone["spine_03"]] * _rest[_bone["spine_03"]].basis.inverse())
	_arms(s, go, run)


func _arms(s: float, go: float, run: float) -> void:
	var chest: Vector3 = _pos[_bone["neck_01"]]
	# dónde va la empuñadura al apuntar y, desde ella, la mano izquierda
	var grip: Vector3 = chest + (Vector3(-0.1, -0.1, 0.27) if _rifle else Vector3(-0.07, 0.0, 0.46))
	var support: Vector3 = grip + (Vector3(0.0, 0.0, 0.3) if _rifle else Vector3(0.025, -0.03, -0.01))
	for side: String in SIDES:
		var d: float = 1.0 if side == "l" else -1.0
		var upper: String = "upperarm_" + side
		var lower: String = "lowerarm_" + side
		var hand: String = "hand_" + side
		var a: float = -s * d * go * lerpf(0.4, 0.75, run) - 0.05
		var bend: float = 0.25 + go * lerpf(0.15, 1.2, run)
		var loose_u := Vector3(d * 0.2, -cos(a), sin(a)).normalized()
		var loose_l := Vector3(d * 0.06, -cos(a + bend), sin(a + bend)).normalized()
		_place_at(upper)
		var shoulder: Vector3 = _pos[_bone[upper]]
		var l1: float = _rest[_bone[upper]].origin.distance_to(_rest[_bone[lower]].origin)
		var l2: float = _rest[_bone[lower]].origin.distance_to(_rest[_bone[hand]].origin)
		var wrist: Vector3 = (support if side == "l" else grip) - Vector3(-d * 0.02, 0.02, 0.07)
		var elbow: Vector3 = _elbow(shoulder, wrist, l1, l2, Vector3(d * 0.6, -1.0, 0.0))
		var u: Vector3 = loose_u.slerp((elbow - shoulder).normalized(), aim)
		var l: Vector3 = loose_l.slerp((wrist - elbow).normalized(), aim)
		_aim_bone(upper, lower, u)
		_aim_bone(lower, hand, l)
		_aim_bone(hand, "middle_01_" + side, l.slerp(Vector3(-d * 0.15, 0.05, 1.0).normalized(), aim))
	# el arma, en la mano derecha: colgando sigue al antebrazo; apuntando, mira al frente
	var h: int = _bone["hand_r"]
	var along: Vector3 = (_turn[h] * _rest[h].basis.inverse() * (_rest[_bone["middle_01_r"]].origin - _rest[h].origin)).normalized()
	var hold: Vector3 = _pos[h] + along * 0.08
	var dir: Vector3 = along.slerp(Vector3(0, 0, 1), aim) if not _rifle else Vector3(0, 0, 1)
	var at: Vector3 = Vector3(-hold.x, hold.y + skeleton.position.y, -hold.z) * _scale
	gun.transform = Transform3D(Basis.looking_at(Vector3(-dir.x, dir.y, -dir.z), Vector3.UP if absf(dir.y) < 0.95 else Vector3.BACK), at)


## Codo de un brazo de dos tramos que va de `from` a `to`, doblado hacia `pole`.
static func _elbow(from: Vector3, to: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var d: Vector3 = to - from
	var dist: float = clampf(d.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.005)
	var dir: Vector3 = d.normalized()
	var x: float = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var side: Vector3 = (pole - dir * pole.dot(dir)).normalized()
	return from + dir * x + side * sqrt(maxf(0.0, l1 * l1 - x * x))


## Coloca el hueso en su sitio respecto a su padre (ya colocado), sin cambiar su giro de reposo.
func _place_at(bone: String) -> void:
	var i: int = _bone[bone]
	var p: int = skeleton.get_bone_parent(i)
	if p >= 0:
		_pos[i] = _pos[p] + _turn[p] * (_rest[p].affine_inverse() * _rest[i].origin)


## Gira el hueso `turn` (en el espacio del esqueleto) desde su postura de reposo.
func _place(bone: String, turn: Basis) -> void:
	var i: int = _bone[bone]
	_place_at(bone)
	_turn[i] = turn * _rest[i].basis
	var p: int = skeleton.get_bone_parent(i)
	var local: Basis = _turn[i] if p < 0 else _turn[p].inverse() * _turn[i]
	skeleton.set_bone_pose_rotation(i, local.get_rotation_quaternion())


## Gira el hueso lo justo para que apunte a `dir` hacia el hueso `toward`.
func _aim_bone(bone: String, toward: String, dir: Vector3) -> void:
	var rest_dir: Vector3 = (_rest[_bone[toward]].origin - _rest[_bone[bone]].origin).normalized()
	_place(bone, Basis(Quaternion(rest_dir, dir.normalized())))


## Punta del arma o mano en el espacio del muñeco (para pruebas).
func bone_position(bone: String) -> Vector3:
	var p: Vector3 = _pos[_bone[bone]]
	return Vector3(-p.x, p.y + skeleton.position.y, -p.z) * _scale
