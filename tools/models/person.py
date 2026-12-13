"""Monta el personaje de MakeHuman (cuerpo, pelo, ojos, chaqueta, vaqueros y zapatillas, todo CC0) con su
esqueleto y lo exporta sin texturas (las pone `Humanoid`).

Uso: blender -b -P tools/models/person.py -- carpeta_del_paquete salida.glb
Necesita la extensión MPFB y el paquete «MakeHuman system assets» descomprimido."""
import bpy, sys
from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService

D, out = sys.argv[sys.argv.index("--") + 1:][:2]
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
info = TargetService.get_default_macro_info_dict()
info["gender"], info["muscle"], info["weight"] = 1.0, 0.65, 0.5
body = HumanService.create_human(macro_detail_dict=info)
rig = HumanService.add_builtin_rig(body, "game_engine")
PARTS = [("Eyes", "eyes/low-poly/low-poly"), ("Hair", "hair/short02/short02"),
         ("Suit", "clothes/male_casualsuit05/male_casualsuit05"), ("Shoes", "clothes/shoes05/shoes05")]
meshes = {"Skin": body}
for name, path in PARTS:
    before = set(bpy.data.objects)
    HumanService.add_mhclo_asset(f"{D}/{path}.mhclo", body, asset_type=name if name in ("Eyes", "Hair") else "Clothes", subdiv_levels=0)
    meshes[name] = next(o for o in bpy.data.objects if o not in before and o.type == "MESH")
RATIO = {"Skin": 0.6, "Suit": 0.6, "Shoes": 0.35, "Hair": 1.0, "Eyes": 1.0}
done = []
for name, o in meshes.items():
    for m in o.modifiers:
        if m.type == "ARMATURE":
            m.show_viewport = False
    d = o.modifiers.new("menos", "DECIMATE")
    d.ratio = RATIO[name]
    bpy.context.view_layer.update()
    ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
    me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=bpy.context.evaluated_depsgraph_get())
    n = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(n)
    n.matrix_world = o.matrix_world.copy()
    bones = {b.name for b in rig.data.bones}
    if not n.vertex_groups:
        for g in o.vertex_groups:
            n.vertex_groups.new(name=g.name)
    for g in list(n.vertex_groups):
        if g.name not in bones:
            n.vertex_groups.remove(g)
    me.materials.clear()
    me.materials.append(bpy.data.materials.new("P_" + name))
    for p in me.polygons:
        p.material_index = 0
        p.use_smooth = True
    n.parent = rig
    n.modifiers.new("Armature", "ARMATURE").object = rig
    done.append(n)
    print("INFO", name, sum(len(p.vertices) - 2 for p in me.polygons), "grupos", len(n.vertex_groups), "uv", len(me.uv_layers))
for o in meshes.values():
    bpy.data.objects.remove(o)
bpy.ops.object.select_all(action="DESELECT")
for o in done + [rig]:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_animations=False, export_morph=False)
