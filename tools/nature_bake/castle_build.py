# Builds Dragonbound's castle and town wall pieces from the Kenney Castle Kit (CC0, kenney.nl) and
# exports them to assets/kenney/*.glb for bake.gd. 1 kit cell = 1 map tile (4 m); heights x V (1.3), so
# the gate fits a 40 px person. The castle is centred on its 9 x 7 tile footprint (map x -> Blender +X,
# map y -> Blender -Y); its gate is in the middle of the front (+map y) wall.
# Run (the kit folder is in the repo root, not in git):
#   blender -b --python tools/nature_bake/castle_build.py -- "kenney_castle-kit/Models/GLB format" \
#       tools/nature_bake/assets/kenney tools/nature_bake/assets/kenney/colormap_emberhold.png
# The last argument is the colour map: the kit's grey-stone set (variation-d, the owner's choice) warmed to
# the game's palette by castle_colors.py.
import bpy, os, sys, math
from mathutils import Vector
args = sys.argv[sys.argv.index("--")+1:]
KIT, OUT_DIR, TEX = args[0], args[1], args[2]
V = 1.3
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit_stone  # the houses' stone on the kit's stone faces
STONE_TEX = os.path.join(OUT_DIR, "..", "village", "T_UnevenBrick_BaseColor.png")
def load(n):
    global lib
    if n in lib: return lib[n]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(KIT, n + ".glb"))
    objs = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in objs if o.type == 'MESH']
    for o in meshes:
        o.data.transform(o.matrix_world); o.matrix_world.identity()
    for o in objs:
        for c in o.users_collection: c.objects.unlink(o)
    lib[n] = [o.data for o in meshes]
    return lib[n]

lib = {}
sc = None
def fresh():
    global lib, sc
    bpy.ops.wm.read_homefile(use_empty=True)
    sc = bpy.context.scene
    lib = {}
    r = bpy.data.objects.new("Root", None); sc.collection.objects.link(r)
    return r

def finish(name):
    if TEX:
        img = bpy.data.images.load(TEX)
        for mat in bpy.data.materials:
            if not mat.use_nodes: continue
            for n in mat.node_tree.nodes:
                if n.type == 'TEX_IMAGE': n.image = img; n.interpolation = 'Closest'
    root.scale = (4, 4, 4 * V)
    bpy.context.view_layer.update()
    for o in list(sc.objects):
        if o.type == 'MESH':
            mw = o.matrix_world.copy(); o.parent = None; o.matrix_world = mw
    for o in sc.objects: o.select_set(o.type == 'MESH')
    bpy.context.view_layer.objects.active = next(o for o in sc.objects if o.type == 'MESH')
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    kit_stone.stone_texture(sc, STONE_TEX)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT_DIR, name + ".glb"), export_format='GLB', use_selection=True)

def put(n, i, j, z=0.0, rot=0, s=(1, 1, 1), off=(0, 0), cx=4, cy=3):
    for me in load(n):
        o = bpy.data.objects.new(n, me); sc.collection.objects.link(o)
        o.parent = root
        o.location = (i - cx + off[0], -(j - cy) + off[1], z)
        o.rotation_euler = (0, 0, math.radians(rot))
        o.scale = s

# ---------- the castle
root = fresh()
# --- the ring of walls (outer side gets the battlements)
W, D = 9, 7
for i in range(1, W - 1):
    if i != 4: put("wall", i, D - 1, rot=90)
    put("wall", i, 0, rot=-90)
for j in range(1, D - 1):
    put("wall", 0, j, rot=0)
    put("wall", W - 1, j, rot=180)
# --- the gatehouse in the middle of the front wall: a tall arch with a portcullis, battlements on top
GH = 1.45
put("tower-square-arch", 4, D - 1, rot=90, s=(1, 1, GH))
put("tower-square-top", 4, D - 1, z=1.01 * GH, rot=90)
put("metal-gate", 4, D - 1, rot=90, s=(1.25, 1.25, 1.25 * GH * 0.95), off=(0, -0.42))
for i in (2, 6):
    put("flag-banner-short", i, D - 1, z=0.35, rot=-90, off=(0, -0.52))
# --- corner towers: square with tall blue roofs at the back, round at the front
for (i, j) in ((0, 0), (W - 1, 0)):
    put("tower-square-base", i, j)
    put("tower-square-mid-windows", i, j, z=1.01)
    put("tower-square-top-roof-high", i, j, z=2.02)
    put("flag", i, j, z=3.3)
for (i, j) in ((0, D - 1), (W - 1, D - 1)):
    put("tower-base", i, j)
    put("tower-top", i, j, z=1.31)
# gate towers beside the gatehouse
for i in (3, 5):
    put("tower-square-base-color", i, D - 1)
    put("tower-square-mid-windows", i, D - 1, z=1.01)
    put("tower-square-top-roof", i, D - 1, z=2.02)
# --- the keep at the back of the courtyard
K = 2.0
put("tower-square-base", 4, 1.5, s=(K, K, 1))
put("tower-square-mid-windows", 4, 1.5, z=1.01, s=(K, K, 1))
put("tower-square-top-roof-high-windows", 4, 1.5, z=2.02, s=(K, K, 1))
put("flag-wide", 4, 1.5, z=3.4)
# side halls
put("tower-slant-roof", 2, 2, rot=0)
put("tower-slant-roof", 6, 2, rot=0)
# courtyard floor
bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 0, 0.01))
fl = bpy.context.active_object; fl.scale = (W - 1.2, D - 1.2, 1); fl.parent = root
m = bpy.data.materials.new("Yard"); m.use_nodes = True
next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[0].default_value = (0.62, 0.55, 0.45, 1)
fl.data.materials.append(m)
finish("Castle")

# ---------- the town wall: one tile, battlements on the outer (-x) side at turn 0
root = fresh()
put("wall", 0, 0, cx=0, cy=0)
finish("TownWall")

# ---------- the town's corner: a round tower like the castle's front corners
root = fresh()
put("tower-base", 0, 0, cx=0, cy=0)
put("tower-top", 0, 0, z=1.31, cx=0, cy=0)
finish("TownCorner")

# ---------- the towers on both sides of a town gate, like the castle's gate towers
root = fresh()
put("tower-square-base-color", 0, 0, cx=0, cy=0)
put("tower-square-top-roof", 0, 0, z=1.01, cx=0, cy=0)
put("flag", 0, 0, z=1.95, cx=0, cy=0)
finish("TownGateTower")

