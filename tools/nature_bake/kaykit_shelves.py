# The KayKit wall shelves with things on them (owner: "can you add items on the shelves?"): the pack's
# empty "shelves" (two planks, at z 1.20 and 2.70, 0.48 m deep, hanging on the wall plane at y 0) with
# its own bottles, plates, a candle and coins set on the planks, scaled to fit. Writes
# assets/kaykit/room/shelves_stocked.glb, which bake.gd bakes in place of the empty shelves.
# Run:
#   blender -b --python tools/nature_bake/kaykit_shelves.py -- <repo root>
import bpy, sys, os, math
from mathutils import Vector

ROOT = sys.argv[sys.argv.index("--") + 1]
PACK = os.path.join(ROOT, "KayKit_Dungeon_Pack_1.1_FREE")
OUT = os.path.join(ROOT, "tools", "nature_bake", "assets", "kaykit", "room", "shelves_stocked.glb")
Y = -0.49  # the planks' middle, front to back
# [model, x, plank height, turn (deg), scale]
ITEMS = [
    ["bottle_A_brown", -0.74, 1.20, 0, 0.45], ["bottle_B_green", -0.48, 1.20, 30, 0.45],
    ["plate_stack", 0.05, 1.20, 0, 0.42], ["candle", 0.62, 1.20, 0, 0.45],
    ["coin_stack_small", -0.55, 2.70, 0, 0.42], ["bottle_C_green", -0.08, 2.70, 0, 0.45],
    ["plate_food_B", 0.5, 2.70, 20, 0.42],
]


def find(name):
    for d, _, files in os.walk(PACK):
        if name + ".gltf" in files:
            return os.path.join(d, name + ".gltf")
    raise FileNotFoundError(name)


bpy.ops.wm.read_homefile(use_empty=True)
bpy.ops.import_scene.gltf(filepath=find("shelves"))
for name, x, z, turn, k in ITEMS:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=find(name))
    new = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in new if o.parent is None]
    for o in roots:
        o.scale = o.scale * k
        o.rotation_euler.z += math.radians(turn)
    bpy.context.view_layer.update()
    vs = [o.matrix_world @ v.co for o in new if o.type == 'MESH' for v in o.data.vertices]
    bc = Vector(((min(v.x for v in vs) + max(v.x for v in vs)) / 2, (min(v.y for v in vs) + max(v.y for v in vs)) / 2, min(v.z for v in vs)))
    for o in roots:
        o.location += Vector((x, Y, z)) - bc
# the pack's picture with the wood in the oaks' bark (kaykit_wood.py writes it; run that first)
BARK = os.path.join(ROOT, "tools", "nature_bake", "assets", "kaykit", "room", "dungeon_texture.png")
bark = bpy.data.images.load(BARK)  # (the importer packs the pack's own picture, so it is swapped in the materials)
for m in bpy.data.materials:
    if m.node_tree:
        for n in m.node_tree.nodes:
            if n.type == 'TEX_IMAGE' and n.image and n.image.name.startswith("dungeon_texture") and n.image != bark:
                n.image = bark
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, export_image_format='AUTO',
                          export_vertex_color='NONE')
print("## wrote", OUT, os.path.getsize(OUT))
