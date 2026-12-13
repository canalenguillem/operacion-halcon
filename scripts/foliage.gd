class_name Foliage
extends RefCounted
## Copas de árbol: mallas de 1×1×1 m (se escalan por instancia) hechas de ramilletes recortados
## alrededor de un núcleo opaco, que evita que se vea a través de ellas.

## Qué mitad de `foliage.png` usa cada copa.
const LEAF: int = 0
const PINE: int = 1
const CARDS: int = 40
const CARD_SIZE: float = 0.46

static var _cache: Dictionary = {}
static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/foliage.gdshader")
		_mat.set_shader_parameter("leaves", load("res://assets/textures/foliage.png") as Texture2D)
	return _mat


## Copa redonda.
static func ball(kind: int) -> ArrayMesh:
	return _crown("ball%d" % kind, kind, func(t: float) -> Vector2:
		var y: float = 1.0 - 2.0 * t
		return Vector2(sqrt(1.0 - y * y), y) * 0.33)


## Copa en cono, con la punta arriba.
static func cone() -> ArrayMesh:
	return _crown("cone", PINE, func(t: float) -> Vector2:
		return Vector2(0.36 * sqrt(t), 0.4 - 0.75 * sqrt(t)))


## `profile` da, para t de 0 (arriba) a 1 (abajo), el radio y la altura a la que va cada ramillete.
static func _crown(key: String, kind: int, profile: Callable) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in CARDS:
		var ring: Vector2 = profile.call((i + 0.5) / CARDS) as Vector2
		var a: float = i * 2.39996  # ángulo áureo: reparto sin filas
		var center := Vector3(cos(a) * ring.x, ring.y, sin(a) * ring.x)
		var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.9, 0.9), -a + PI / 2.0 + rng.randf_range(-0.7, 0.7), rng.randf_range(-PI, PI)))
		var s: float = CARD_SIZE * rng.randf_range(0.8, 1.1) / 2.0
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var p: Vector3 = center + tilt * Vector3(c.x * s, c.y * s, 0.0)
			st.set_normal((p + Vector3(0, 0.15, 0)).normalized())
			st.set_uv(Vector2((c.x * 0.5 + 0.5 + kind) / 2.0, 0.5 - c.y * 0.5))
			st.add_vertex(p)
	# núcleo: la misma silueta, más pequeña (UV negativa: sin textura)
	var rows: int = 5
	var seg: int = 7
	for r: int in rows:
		var r0: Vector2 = profile.call(float(r) / rows) as Vector2
		var r1: Vector2 = profile.call(float(r + 1) / rows) as Vector2
		for k: int in seg:
			var a0: float = TAU * k / seg
			var a1: float = TAU * (k + 1) / seg
			var q: Array[Vector3] = [_on(r0, a0), _on(r0, a1), _on(r1, a1), _on(r0, a0), _on(r1, a1), _on(r1, a0)]
			for p: Vector3 in q:
				st.set_normal((p + Vector3(0, 0.1, 0)).normalized())
				st.set_uv(Vector2(-1, -1))
				st.add_vertex(p)
	var mesh: ArrayMesh = st.commit()
	_cache[key] = mesh
	return mesh


static func _on(ring: Vector2, angle: float) -> Vector3:
	return Vector3(cos(angle) * ring.x, ring.y, sin(angle) * ring.x) * 0.85
