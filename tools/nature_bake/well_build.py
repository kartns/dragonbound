# Builds the town well from parts of the packs the game already uses and exports it to assets/well/ for
# bake.gd (owner: "do we have components to create a proper well and remove the old one?"):
#   - the stone ring: the Kenney Castle Kit's round tower base, cut short, in the castle's colours
#     (colormap_emberhold) and with the castle's stone (kit_stone.py: textured dark stone, plain white top);
#   - the water: a disc in the palette's WATER_DEEP;
#   - posts, the winch beam and the roof: the Medieval Village MegaKit's wooden corner post, log and roofs
#     (its simpler wood and roof tiles, from assets/village/, so run houses_build.py first);
#   - the bucket: the KayKit Dungeon Pack's small barrel, on a rope.
# Sizes are in map metres (a tile is 4 m, a person about 4 m tall on the map); the well is centred on its
# tile, its open side (the bucket) toward the viewer.
# Run (the packs are in the repo root, not in git):
#   blender -b --python tools/nature_bake/well_build.py -- <repo root> tools/nature_bake/assets/well
import bpy, os, sys, math
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit_stone

args = sys.argv[sys.argv.index("--") + 1:]
ROOT, OUT = args[0], args[1]
# the game uses the tiled one (owner's pick of the three); pass names to export others
ONLY = args[2].split(",") if len(args) > 2 and args[2] else ["WellTiled"]
KENNEY = os.path.join(ROOT, "kenney_castle-kit", "Models", "GLB format")
VILLAGE = os.path.join(ROOT, "Medieval Village MegaKit[Standard]", "glTF")
KAYKIT = os.path.join(ROOT, "KayKit_Dungeon_Pack_1.1_FREE", "KayKit_Dungeon_Pack_1.1_FREE", "Assets", "gltf")
ASSETS = os.path.join(ROOT, "tools", "nature_bake", "assets")
CMAP = os.path.join(ASSETS, "kenney", "colormap_emberhold.png")
STONE_TEX = os.path.join(ASSETS, "village", "T_UnevenBrick_BaseColor.png")
WATER = (0.247, 0.525, 0.690)  # palette.gd WATER_DEEP (sRGB)


def lin(rgb):
    """sRGB 0..1 to the linear colour Blender's material inputs take."""
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb)

lib, sc = {}, None


def fresh():
    global lib, sc
    bpy.ops.wm.read_homefile(use_empty=True)
    sc = bpy.context.scene
    lib = {}


def load(path):
    """The meshes of a model, moved so their box is centred on x and y with the bottom at z 0; returns
    (meshes, size)."""
    if path in lib:
        return lib[path]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    objs = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in objs if o.type == 'MESH']
    for o in meshes:
        o.data.transform(o.matrix_world); o.matrix_world.identity()
    lo = Vector((1e9,) * 3); hi = Vector((-1e9,) * 3)
    for o in meshes:
        for v in o.data.vertices:
            lo = Vector(map(min, lo, v.co)); hi = Vector(map(max, hi, v.co))
    shift = Vector((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z))
    for o in meshes:
        o.data.transform(__import__("mathutils").Matrix.Translation(shift))
    for o in objs:
        for c in o.users_collection: c.objects.unlink(o)
    lib[path] = ([o.data for o in meshes], hi - lo)
    return lib[path]


def put(path, at, size=None, scale=None, rot=(0, 0, 0)):
    """A part with its box bottom-centre at `at`, scaled to `size` (x, y, z in metres, before turning) or by
    `scale`; rot in degrees."""
    meshes, dims = load(path)
    if size is not None:
        sc_ = tuple(size[i] / dims[i] if dims[i] > 1e-6 else 1.0 for i in range(3))
    else:
        sc_ = scale if isinstance(scale, tuple) else (scale or 1.0,) * 3
    out = []
    for me in meshes:
        o = bpy.data.objects.new(os.path.basename(path), me); sc.collection.objects.link(o)
        o.location = at
        o.rotation_euler = tuple(math.radians(r) for r in rot)
        o.scale = sc_
        out.append(o)
    return out


def V(n): return os.path.join(VILLAGE, n + ".gltf")
def K(n): return os.path.join(KENNEY, n + ".glb")
def KK(n): return os.path.join(KAYKIT, n + ".gltf")


def flat_material(name, rgb):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*lin(rgb), 1.0)
    b.inputs["Roughness"].default_value = 1.0
    return m


def disc(name, r, z, rgb):
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=r, depth=0.04, location=(0, 0, z))
    o = bpy.context.active_object; o.name = name
    o.data.materials.append(flat_material(name, rgb))
    return o


def rope(x, y, z0, z1):
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.035, depth=z1 - z0, location=(x, y, (z0 + z1) / 2))
    o = bpy.context.active_object; o.name = "Rope"
    o.data.materials.append(flat_material("Rope", (0.55, 0.45, 0.3)))


RIM_R, RIM_H = 1.35, 1.25  # the stone ring: 2.7 m across, 1.25 m high
POST_X, POST_H = 1.15, 3.7  # the two posts stand on the ring's left and right


def ring_and_frame(roof_wood=False):
    # the stone ring (the castle's round tower base, short) with water just under its top
    put(K("tower-base"), (0, 0, 0), size=(RIM_R * 2, RIM_R * 2, RIM_H))
    disc("Water", RIM_R * 0.74, RIM_H + 0.01, WATER)
    # two posts and the winch beam across them, a rope and the bucket hanging over the water
    for sx in (-1, 1):
        put(V("Corner_Exterior_Wood"), (sx * POST_X, 0, 0), size=(0.32, 0.32, POST_H))
    put(V("Roof_Log"), (0, 0, POST_H - 0.75), size=(0.34, POST_X * 2 + 0.6, 0.3), rot=(0, 0, 90))
    rope(0, 0, 2.1, POST_H - 0.6)
    put(KK("barrel_small"), (0, 0, 1.55), size=(0.55, 0.55, 0.6))


def gable(piece, width, depth, rise, z, gap=0.0, rises_to_minus_y=False):
    """Two roof slopes meeting at a ridge along x, over the posts. The wooden slope rises toward +y, the
    tiled one toward -y; `gap` moves each half from the ridge (negative: overlap)."""
    for side in (1, -1):
        turn = (180 if side > 0 else 0) if not rises_to_minus_y else (0 if side > 0 else 180)
        put(piece, (0, side * (depth / 2 + gap), z), size=(width, depth, rise), rot=(0, 0, turn))


WELLS = {}


def well(name):
    def deco(f):
        WELLS[name] = f
        return f
    return deco


@well("WellTiled")  # 1: a small roof of the houses' round tiles (the one in the game)
def _():
    ring_and_frame()
    gable(V("Roof_RoundTile_2x1"), 3.6, 1.55, 1.25, POST_H - 0.35, gap=-0.05, rises_to_minus_y=True)


@well("WellWooden")  # 2: a roof of wooden boards
def _():
    ring_and_frame()
    gable(V("Roof_Wooden_2x1"), 3.4, 1.5, 1.0, POST_H - 0.3)


@well("WellOpen")  # 3: no roof, just the winch
def _():
    ring_and_frame()


def recolour_kenney():
    img = bpy.data.images.load(CMAP)
    for m in bpy.data.materials:
        if not m.use_nodes: continue
        for n in m.node_tree.nodes:
            if n.type == 'TEX_IMAGE' and n.image and n.image.name.startswith("colormap"):
                n.image = img; n.interpolation = 'Closest'


def colour_only():
    """Like the houses: only the colour pictures, at 512 px (no normal or roughness maps)."""
    for m in bpy.data.materials:
        if not m.use_nodes: continue
        nt = m.node_tree
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None: continue
        for l in list(nt.links):
            if l.to_node == bsdf and l.to_socket.name not in ("Base Color", "Alpha"):
                nt.links.remove(l)
    for img in bpy.data.images:
        if img.size[0] > 512:
            img.scale(512, 512)


def finish(name):
    colour_only()
    recolour_kenney()
    bpy.context.view_layer.update()
    for o in sc.objects: o.select_set(o.type == 'MESH')
    bpy.context.view_layer.objects.active = next(o for o in sc.objects if o.type == 'MESH')
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    kit_stone.stone_texture(sc, STONE_TEX)


def roof_tiles(colour):
    """The houses' recoloured roof tiles (assets/village/T_RoundTiles_<colour>.png) on the tiled roof."""
    path = os.path.join(ASSETS, "village", "T_RoundTiles_%s.png" % colour)
    if not os.path.exists(path): return
    img = bpy.data.images.load(path)
    for m in bpy.data.materials:
        if m.name.startswith("MI_RoundTiles") and m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == 'TEX_IMAGE' and n.image and "RoundTiles_BaseColor" in n.image.name:
                    n.image = img


def simple_wood():
    path = os.path.join(ASSETS, "village", "T_WoodTrim_BaseColor.png")
    if not os.path.exists(path): return
    img = bpy.data.images.load(path)
    for m in bpy.data.materials:
        if m.name.startswith("MI_WoodTrim") and m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == 'TEX_IMAGE' and n.image and "WoodTrim_BaseColor" in n.image.name:
                    n.image = img


os.makedirs(OUT, exist_ok=True)
for name, build in WELLS.items():
    if ONLY and name not in ONLY: continue
    fresh()
    build()
    roof_tiles("red")
    simple_wood()
    finish(name)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format='GLB', use_selection=True)
    print("exported", name)
