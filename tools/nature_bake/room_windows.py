# The windows on the rooms' tall back walls (owner: "i want to replace the windows inside the rooms"):
# the Medieval Village MegaKit's own window frames (CC0, Quaternius), the same windows the houses have
# outside, so each room matches its house: WindowRound (Window_Wide_Round1, the ground floors of the
# Cottage and the TwoStorey houses) and WindowFlat (Window_Wide_Flat1, the TwoStorey upper floor). No
# shutters (they hang outside). The wood uses the houses' simpler wood picture (assets/village/
# T_WoodTrim_BaseColor.png, written by houses_build.py, so run that first) and the see-through glass
# becomes an opaque pale sky, the daylight seen through it. Kit scale (1.36 m wide), the window's front
# toward glTF +Z (tile +y at turn 0), centred on x, its bottom at z 0. Writes assets/village/room/
# <Name>.glb for bake.gd (kind "roomwall").
# Run:
#   blender -b --python tools/nature_bake/room_windows.py -- <repo root>
import bpy, sys, os
from mathutils import Vector

ROOT = sys.argv[sys.argv.index("--") + 1]
KIT = os.path.join(ROOT, "Medieval Village MegaKit[Standard]", "glTF")
VILLAGE = os.path.join(ROOT, "tools", "nature_bake", "assets", "village")
OUT = os.path.join(VILLAGE, "room")
MODELS = {"WindowRound": "Window_Wide_Round1", "WindowFlat": "Window_Wide_Flat1"}
SKY = (0.62, 0.80, 0.92, 1.0)  # the daylight behind the glass (the drawn windows' #bfe6ff, a little deeper)

for name, src in MODELS.items():
    bpy.ops.wm.read_homefile(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(KIT, src + ".gltf"))
    ms = [o for o in bpy.data.objects if o.type == 'MESH']
    for o in ms:
        o.data.transform(o.matrix_world)
        o.parent = None
        o.matrix_world.identity()
    for o in [o for o in bpy.data.objects if o.type != 'MESH']:
        bpy.data.objects.remove(o)
    wood = bpy.data.images.load(os.path.join(VILLAGE, "T_WoodTrim_BaseColor.png"))
    for o in ms:
        for s in o.material_slots:
            old = s.material.name
            m = bpy.data.materials.new("Window_" + ("Sky" if "Glass" in old else "Wood"))
            m.use_nodes = True
            bsdf = m.node_tree.nodes["Principled BSDF"]
            bsdf.inputs["Metallic"].default_value = 0.0
            bsdf.inputs["Roughness"].default_value = 0.9
            if "Glass" in old:
                bsdf.inputs["Base Color"].default_value = SKY
            else:
                t = m.node_tree.nodes.new("ShaderNodeTexImage")
                t.image = wood
                m.node_tree.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
            s.material = m
    # centre on x, bottom at z 0, the back (the wall plane) at y 0
    bpy.context.view_layer.update()
    vs = [v.co for o in ms for v in o.data.vertices]
    shift = Vector(((min(v.x for v in vs) + max(v.x for v in vs)) / 2, max(v.y for v in vs), min(v.z for v in vs)))
    for o in ms:
        o.location -= shift
    bpy.ops.object.select_all(action='DESELECT')
    for o in ms:
        o.select_set(True)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_image_format='AUTO', export_vertex_color='NONE')
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    print("## wrote", path, "size", tuple(round(c, 2) for c in (hi - lo)), "bytes", os.path.getsize(path))
