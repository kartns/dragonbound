# The big white tree in Emberhold (owner: "a new big white tree in the middle", picked from a sheet:
# the Cenji pack's HERO_01_AncientTree with brown bark and white leaves). The pack's leaf colours (Leaf,
# LeafDark, LeafLight) are turned into three warm whites; the bark keeps its colour. Writes a new .glb for
# bake.gd.
# Run:
#   blender -b --python tools/nature_bake/white_tree.py -- \
#       <pack>/GLB/HERO_01_AncientTree.glb tools/nature_bake/assets/cenji/HERO_01_AncientTree_White.glb
import bpy, sys

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]
LEAF = {"Leaf": "#c4bfb2", "LeafDark": "#9c9789", "LeafLight": "#dcd8cc"}  # toned down: the game's light blows brighter whites out


def lin(h):
    c = [int(h.lstrip("#")[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (1.0,)


bpy.ops.wm.read_homefile(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
for m in bpy.data.materials:
    base = m.name.split("| ")[-1].split(".")[0]
    if base in LEAF and m.node_tree:
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = lin(LEAF[base])
for o in bpy.data.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True)
print("wrote", OUT)
