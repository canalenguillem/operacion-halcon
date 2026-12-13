class_name MeshMerger
extends RefCounted
## Junta en pocas mallas las piezas sueltas hechas con `Build.box`/`cyl`/`sphere` (puentes, pasos
## elevados, pilas del viaducto, la base…): cada pieza era una llamada de dibujo (y otra para las
## sombras) y se dibujaba desde cualquier distancia. Solo junta las de color liso (sin textura, sin
## brillo y opacas); las demás, y las ramas de `skip` (lo que se mueve o cambia de color), se quedan
## como están. El color de cada pieza pasa a sus vértices. Las colisiones (`StaticBody3D` hijos de una
## pieza) se quedan en su sitio.

## Piezas juntadas en la última llamada (para los tests).
static var last_merged: int = 0


## Junta las piezas de `root` (y de sus hijos, salvo las ramas de `skip`) en mallas de trozos de
## `chunk` metros, hijas de `root`, que se dejan de dibujar a `range_end` (0: siempre se dibujan).
static func merge(root: Node3D, skip: Array[Node], chunk: float, range_end: float) -> int:
	var found: Array = []  # [MeshInstance3D, Transform3D respecto a root, Color]
	_collect(root, Transform3D.IDENTITY, skip, found, true)
	var tools: Dictionary = {}
	for f: Array in found:
		var mi: MeshInstance3D = f[0]
		var xf: Transform3D = f[1]
		var color: Color = f[2]
		var key := Vector2i(floori(xf.origin.x / chunk), floori(xf.origin.z / chunk))
		if not tools.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[key] = st
		_append(tools[key] as SurfaceTool, mi.mesh, xf, color)
		# las colisiones de la pieza pasan a su padre, en el mismo sitio
		for c: Node in mi.get_children():
			var body: Node3D = c as Node3D
			mi.remove_child(c)
			if body != null:
				body.transform = mi.transform * body.transform
			mi.get_parent().add_child(c)
		mi.get_parent().remove_child(mi)
		mi.free()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.85
	for key: Vector2i in tools:
		var out := MeshInstance3D.new()
		out.name = "Merged_%d_%d" % [key.x, key.y]
		out.mesh = (tools[key] as SurfaceTool).commit()
		out.material_override = mat
		if range_end > 0.0:
			out.visibility_range_end = range_end
			out.visibility_range_end_margin = 50.0
		root.add_child(out)
	last_merged = found.size()
	return found.size()


static func _collect(node: Node, xf: Transform3D, skip: Array[Node], found: Array, is_root: bool) -> void:
	for c: Node in node.get_children():
		if c in skip:
			continue
		var n3: Node3D = c as Node3D
		if n3 == null:
			continue
		var cxf: Transform3D = xf * n3.transform
		var mi: MeshInstance3D = c as MeshInstance3D
		if mi != null:
			var color: Variant = _plain_color(mi)
			if color != null and _only_bodies(mi):
				found.append([mi, cxf, color])
			continue
		_collect(c, cxf, skip, found, false)


## Color de una pieza que se puede juntar, o null si no se puede.
static func _plain_color(mi: MeshInstance3D) -> Variant:
	# solo las piezas sin nombre: las que lo tienen (el relieve, el agua, CityFlat…) son mallas propias
	if not str(mi.name).begins_with("@") or not mi.visible or mi.mesh == null or mi.mesh.get_surface_count() != 1:
		return null
	if not (mi.mesh is PrimitiveMesh or mi.mesh is ArrayMesh):
		return null
	if mi.visibility_range_end > 0.0 or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return null
	var m: StandardMaterial3D = mi.material_override as StandardMaterial3D
	if m == null or m.albedo_texture != null or m.emission_enabled or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
			or m.vertex_color_use_as_albedo or m.albedo_color.a < 1.0:
		return null
	return m.albedo_color


static func _only_bodies(mi: MeshInstance3D) -> bool:
	for c: Node in mi.get_children():
		if not c is StaticBody3D:
			return false
	return true


static func _append(st: SurfaceTool, mesh: Mesh, xf: Transform3D, color: Color) -> void:
	var arrays: Array = (mesh as PrimitiveMesh).get_mesh_arrays() if mesh is PrimitiveMesh else (mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var nb: Basis = xf.basis.inverse().transposed()
	var order: PackedInt32Array = indices
	if order.is_empty():
		order.resize(verts.size())
		for i: int in verts.size():
			order[i] = i
	for i: int in order:
		st.set_color(color)
		if not normals.is_empty():
			st.set_normal((nb * normals[i]).normalized())
		st.add_vertex(xf * verts[i])
