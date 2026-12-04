# Makes the tall grass's blades thicker (owner: "make the leaves of grass a bit thicker"): every blade of
# the Cenji pack's PLANT_02_GrassMedium is one thin triangle; its two closest corners (the blade's wide
# end) are pushed apart from their middle by FACTOR, so each blade gets wider where it stands, without
# moving or growing it. Writes a new .glb next to the original for bake.gd.
# Run:
#   blender -b --python tools/nature_bake/grass_thick.py -- \
#       tools/nature_bake/assets/cenji/PLANT_02_GrassMedium.glb \
#       tools/nature_bake/assets/cenji/PLANT_02_GrassMedium_Thick.glb 2.6
import bpy, bmesh, sys

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT, FACTOR = args[0], args[1], float(args[2]) if len(args) > 2 else 2.6

bpy.ops.wm.read_homefile(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
for o in [o for o in bpy.data.objects if o.type == 'MESH']:
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for f in bm.faces:
        vs = list(f.verts)
        # the shortest edge of the triangle: the blade's wide end
        pairs = [(vs[i], vs[(i + 1) % len(vs)]) for i in range(len(vs))]
        a, b = min(pairs, key=lambda p: (p[0].co - p[1].co).length)
        mid = (a.co + b.co) / 2
        a.co = mid + (a.co - mid) * FACTOR
        b.co = mid + (b.co - mid) * FACTOR
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()
for o in bpy.data.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True)
print("wrote", OUT)
