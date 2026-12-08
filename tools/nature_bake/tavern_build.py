# The tavern pieces in the rooms (owner: "replace the library and the fireplace with the assets from
# here", the soiTavern_fbx folder in the repo root; picked from a sheet): the pack's stone Fireplace with
# its chimney (Fireplace_Tube) on top, and its Cupboard (a dresser: plate shelves over two doors) in
# place of the bookshelf. The pack is realistic and very dark grey, so its colour pictures are warmed
# and brightened toward the game's palette (WARM, SAT; the owner's pick of the "warmed" sheet) and kept
# at 512 px; the normal and metal maps are dropped. Each model is centred on its footprint, feet at 0,
# its front toward glTF +Z (tile +y at turn 0), the cupboard with plates, cups and food on its shelves
# (ITEMS), and exported to assets/tavern/<Name>.glb for bake.gd.
# Run:
#   blender -b --python tools/nature_bake/tavern_build.py -- <repo root>
import bpy, sys, os, math
import numpy as np
from mathutils import Vector

ROOT = sys.argv[sys.argv.index("--") + 1]
PACK = os.path.join(ROOT, "soiTavern_fbx")
OUT = os.path.join(ROOT, "tools", "nature_bake", "assets", "tavern")
WARM = (2.3, 1.9, 1.5)  # multiplies the dark grey pictures toward warm wood and stone
SAT = 1.15
# The cupboard's wood in the oaks' bark, like the KayKit furniture (owner: "the wood color (furniture)
# the same as we have in the trees"; kaykit_wood.py): each pixel keeps its brightness against the
# picture's average, in this colour (sRGB). Darker than the KayKit target (171, 129, 90): the tavern
# pieces catch more light in the bake, and this one comes out like the chairs and tables (~163, 113, 76)
BARK = {"Cupboard": (128, 85, 58)}
SIZE = 512
CHIMNEY_Z = 2.0  # the chimney sits on the fireplace's top (the hearth is 2.02 m tall)
CHIMNEY_N = 3  # 1 m sections stacked, so it reaches the top of the room's back wall (84 px at 20 px/m)
MODELS = {
    "Fireplace": ["Fireplace/trn_Fireplace.fbx", "Fireplace/trn_Fireplace_Tube.fbx"],
    "Cupboard": ["Shelves/trn_Cupboard.fbx"],
}
# Things on the cupboard's shelves (owner: "can you add items on the shelves?"), in the centred model's
# metres (front toward -y): [file, (x, y, z of the bottom middle), tilt back (deg, around x), turn (deg,
# around z), scale]. Shelves at z 1.37, 1.67 and 1.97 (0.3 m apart, back at y 0.44), the counter at 1.04.
ITEMS = {
    "Cupboard": [
        # top shelf: three plates standing up, leaning on the back
        ["Plates/trn_Plate.fbx", (-0.32, 0.33, 1.97), 72, 0, 0.95],
        ["Plates/trn_Plate.fbx", (0.0, 0.33, 1.97), 72, 0, 0.95],
        ["Plates/trn_Plate.fbx", (0.32, 0.33, 1.97), 72, 0, 0.95],
        # middle shelf: a bowl and two cups
        ["Plates/trn_Bowl.fbx", (-0.3, 0.16, 1.67), 0, 0, 0.75],
        ["Cups/trn_CupCeramic.fbx", (0.02, 0.16, 1.67), 0, 30, 1.0],
        ["Cups/trn_CupMetal.fbx", (0.3, 0.16, 1.67), 0, -20, 0.9],
        # bottom shelf: a wheel of cheese, apples and a tomato
        ["Cheese/trn_Cheese.fbx", (-0.3, 0.05, 1.37), 0, 0, 0.4],
        ["Apple/trn_Apple.fbx", (0.02, 0.0, 1.37), 0, 0, 1.3],
        ["Apple/trn_Apple.fbx", (0.16, 0.08, 1.37), 0, 70, 1.3],
        ["Tomato/trn_Tomato.fbx", (0.34, 0.0, 1.37), 0, 0, 1.2],
        # the counter in front of the shelves: a jug and a long bottle
        ["Vessels/trn_Jug.fbx", (-0.42, -0.47, 1.04), 0, 20, 0.75],
        ["Vessels/trn_BottleLong.fbx", (0.45, -0.48, 1.04), 0, 0, 0.9],
    ],
}
ALBEDO = {"apple": "apple_red", "plates": "plates"}  # material names whose picture is named differently
ITEM_SIZE = 256  # the small things' pictures


def albedo_path(matname: str):
    key = matname.split(".")[0].replace("T_trn_", "").replace("trn_", "").lower()
    key = ALBEDO.get(key, key)
    for d, _, files in os.walk(PACK):
        for f in files:
            if f.lower().endswith("_albedotransparency.png"):
                if f.lower().replace("trn_", "").replace("_albedotransparency.png", "") == key:
                    return os.path.join(d, f)
    return None


def warmed(path: str, name: str, size: int = SIZE, bark=None):
    im = bpy.data.images.load(path)
    im.scale(size, size)
    px = np.empty(size * size * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    if bark:
        lum = px[:, :3] @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
        k = lum / max(float(lum.mean()), 1e-4)
        px[:, :3] = np.clip(k[:, None] * (np.array(bark, dtype=np.float32) / 255.0)[None, :], 0.0, 1.0)
    else:
        rgb = px[:, :3] * np.array(WARM, dtype=np.float32)
        g = rgb.mean(axis=1, keepdims=True)
        px[:, :3] = np.clip(g + (rgb - g) * SAT, 0.0, 1.0)
    px[:, 3] = 1.0
    out = bpy.data.images.new("Tavern_" + name, size, size)
    out.pixels.foreach_set(px.ravel())
    return out


for name, files in MODELS.items():
    bpy.ops.wm.read_homefile(use_empty=True)
    for f in files:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.fbx(filepath=os.path.join(PACK, f))
        new = [o for o in bpy.data.objects if o not in before]
        bpy.ops.object.select_all(action='DESELECT')
        for o in new:
            o.select_set(True)
        bpy.context.view_layer.objects.active = new[0]
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        if "Tube" in f:
            for o in new:
                o.location.z += CHIMNEY_Z
                for i in range(1, CHIMNEY_N):
                    c = o.copy()
                    c.data = o.data.copy()
                    c.location.z += i * 1.0
                    bpy.context.scene.collection.objects.link(c)
    # centre the model on its footprint, feet at 0
    bpy.context.view_layer.update()
    ms = [o for o in bpy.data.objects if o.type == 'MESH']
    vs = [o.matrix_world @ v.co for o in ms for v in o.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    shift = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    for o in ms:
        o.location -= shift
    big = set(bpy.data.objects)
    # the things on its shelves
    for f, at, tilt, turn, k in ITEMS.get(name, []):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.fbx(filepath=os.path.join(PACK, f))
        new = [o for o in bpy.data.objects if o not in before]
        for o in new:
            o.scale = o.scale * k
            o.rotation_euler = (math.radians(tilt), 0.0, math.radians(turn))
        bpy.context.view_layer.update()
        bpy.ops.object.select_all(action='DESELECT')
        for o in new:
            o.select_set(True)
        bpy.context.view_layer.objects.active = new[0]
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        vs = [o.matrix_world @ v.co for o in new if o.type == 'MESH' for v in o.data.vertices]
        bc = Vector(((min(v.x for v in vs) + max(v.x for v in vs)) / 2, (min(v.y for v in vs) + max(v.y for v in vs)) / 2, min(v.z for v in vs)))
        for o in new:
            o.location += Vector(at) - bc
    # plain materials: only the warmed colour picture
    done = {}
    for o in [o for o in bpy.data.objects if o.type == 'MESH']:
        for s in o.material_slots:
            key = s.material.name.split(".")[0]
            if key not in done:
                p = albedo_path(key)
                m = bpy.data.materials.new("Tavern_" + key.replace("trn_", ""))
                m.use_nodes = True
                bsdf = m.node_tree.nodes["Principled BSDF"]
                bsdf.inputs["Metallic"].default_value = 0.0
                bsdf.inputs["Roughness"].default_value = 0.9
                if p:
                    t = m.node_tree.nodes.new("ShaderNodeTexImage")
                    t.image = warmed(p, key.replace("T_trn_", "").replace("trn_", ""), SIZE if o in big else ITEM_SIZE,
                                     BARK.get(name) if o in big else None)
                    m.node_tree.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
                else:
                    print("no colour picture for", key)
                done[key] = m
            s.material = done[key]
    ms = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in ms:
        o.select_set(True)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_image_format='AUTO', export_vertex_color='NONE')
    print("## wrote", path, "size", tuple(round(c, 2) for c in (hi - lo)), "bytes", os.path.getsize(path))
