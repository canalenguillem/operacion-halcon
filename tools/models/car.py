"""Aligera el coche de Khronos/Eric Chadwick: quita logos, texturas e interiores que no se ven y lo
deja en dos mallas, Body y Wheel, con pocos materiales. Uso: blender -b --factory-startup -P tools/models/car.py -- original.glb assets/models/car.glb"""
import bpy, sys, mathutils
src, out = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
DROP = ("Pedal", "Emblem", "Engine", "Floormats", "Wipers", "License", "DoorL0", "DoorR0", "HoodInterior", "SteeringHandle",
        "SteeringWheel03", "Axles", "SteeringDashColumn", "DashMid")
GROUP = {"Paint 1 Carmine": "Paint", "Paint 2 Carmine": "Trim", "Glass": "Glass", "Headlight": "Headlight", "Brakelight": "Brakelight",
         "Signallight": "Brakelight", "Interior 3 Carmine": "Seats", "Rim1": "Metal", "Rim2": "Metal", "Disc": "Metal", "Mirror": "Metal", "Hardware": "Metal",
         "Tireside": "Rubber", "Tiretread": "Rubber"}
RATIO = {"BodyHood": 0.45, "BodyRearPanelsColor1": 0.45, "BodyPanelsColor2": 0.35, "BodyPillars": 0.6, "WheelRearLRim": 0.3, "WheelRearLBrakePad": 0.12}
mats = {}
def mat(name):
    if name not in mats:
        mats[name] = bpy.data.materials.new("M_" + name)
    return mats[name]
meshes = [o for o in bpy.data.objects if o.type == "MESH"]
wheel_at = bpy.data.objects["WheelRearL"].matrix_world.translation.copy()
def under(o, name):
    while o:
        if o.name == name: return True
        o = o.parent
    return False
keep = {"Body": [], "Wheel": []}
for o in meshes:
    wheel = any(under(o, w) for w in ("WheelFrontL", "WheelFrontR", "WheelRearL", "WheelRearR"))
    if (wheel and not under(o, "WheelRearL")) or any(d in o.name for d in DROP): continue
    keep["Wheel" if wheel else "Body"].append(o)
world = {o: o.matrix_world.copy() for k in keep.values() for o in k}
for k, objs in keep.items():
    for o in objs:
        o.parent = None; o.matrix_world = world[o]
        o.data = o.data.copy()
        ratio = RATIO.get(o.name, 0.5 if o.name.startswith("Interior") else 0.8)
        for i, m in enumerate(o.data.materials):
            o.data.materials[i] = mat(GROUP.get(m.name if m else "", "Dark"))
        d = o.modifiers.new("d", "DECIMATE"); d.ratio = ratio
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.convert(target="MESH"); bpy.ops.object.join()
    j = bpy.context.object; bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if k == "Wheel":
        j.data.transform(mathutils.Matrix.Translation(-wheel_at))
    j.name = k; j.data.name = k
    # un solo hueco por material
    names = [m.name for m in j.data.materials]; uniq = list(dict.fromkeys(names))
    idx = [uniq.index(names[p.material_index]) for p in j.data.polygons]
    j.data.materials.clear()
    for n in uniq: j.data.materials.append(bpy.data.materials[n])
    for p, i in zip(j.data.polygons, idx): p.material_index = i
    # sin las variantes de color del original: el exportador las prefiere a los materiales puestos aquí
    for prop in ("gltf2_variant_mesh_data", "gltf2_variant_default_materials"):
        if hasattr(j.data, prop):
            getattr(j.data, prop).clear()
    while j.data.uv_layers: j.data.uv_layers.remove(j.data.uv_layers[0])
    print("INFO", k, sum(len(p.vertices) - 2 for p in j.data.polygons), uniq, [round(v, 2) for v in j.dimensions], "eje", [round(v, 3) for v in wheel_at])
for o in list(bpy.data.objects):
    if o.name not in ("Body", "Wheel"): bpy.data.objects.remove(o)
# el juego mira a -Z: medio giro
b = bpy.data.objects["Body"]; b.data.transform(mathutils.Matrix.Rotation(3.14159265, 4, "Z"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_texcoords=False, export_animations=False)
