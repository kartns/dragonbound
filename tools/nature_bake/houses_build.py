# Builds Dragonbound's houses from the Medieval Village MegaKit by Quaternius (CC0, quaternius.com) and
# exports them to assets/village/ for bake.gd (owner: "remove the homes we have and make new ones with
# this pack"). The kit is modular (2 m wall modules, 3.12 m high); it is used at scale S = 2, so one wall
# module is one map tile and a door is about 46 px tall on the map, a little taller than a person.
# Map x -> Blender +X, map y -> Blender -Y (the front, where the door is); each house is centred on its
# footprint (2 x 2 or 3 x 2 tiles) and its door is on the front module of the tile x + 1 (door_tile()).
# Roofs: the kit's terracotta tiles, recoloured per house (ROOFS); only the colour pictures are kept,
# at 512 px, shared by all the houses (glTF files with separate textures).
# Run (the kit folder is in the repo root, not in git):
#   blender -b --python tools/nature_bake/houses_build.py -- "Medieval Village MegaKit[Standard]/glTF" \
#       tools/nature_bake/assets/village
import bpy, os, sys, math
import numpy as np
from mathutils import Vector
args = sys.argv[sys.argv.index("--") + 1:]
KIT, OUT = args[0], args[1]
S = 2.0
TEX_PX = 512
# the houses the game uses: design and roof colour (world.json "houses" name them in "model")
WANTED = ["TwoStorey_red", "TwoStorey_purple", "Cottage_green", "Cottage_brown", "Stonehouse_blue",
          "Stonehouse_brown", "Shop_red", "Forge_slate", "Timber_purple", "Timber_red"]
# roof colours: the game's palette (godot/scripts/palette.gd ROOF_*); the tiles are recoloured so their
# average is this colour, keeping each pixel's light and shade
ROOFS = {"red": "#b4553a", "blue": "#536e95", "green": "#6b8a4c", "slate": "#6f7682",
         "brown": "#7a5638", "purple": "#7d5470"}
lib, sc, root = {}, None, None

def load(n):
    if n in lib: return lib[n]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(KIT, n + ".gltf"))
    objs = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in objs if o.type == 'MESH']
    for o in meshes:
        o.data.transform(o.matrix_world); o.matrix_world.identity()
    for o in objs:
        for c in o.users_collection: c.objects.unlink(o)
    lib[n] = [o.data for o in meshes]
    return lib[n]

def fresh():
    global lib, sc, root
    bpy.ops.wm.read_homefile(use_empty=True)
    sc = bpy.context.scene
    lib = {}
    root = bpy.data.objects.new("House", None); sc.collection.objects.link(root)
    _simplified.clear()  # a fresh scene loads the wood picture again

def put(n, x, y, z=0.0, rot=0, s=(1, 1, 1)):
    for me in load(n):
        o = bpy.data.objects.new(n, me); sc.collection.objects.link(o)
        o.parent = root
        o.location = (x, y, z)
        o.rotation_euler = (0, 0, math.radians(rot))
        o.scale = s

def side(face, names, z=0.0, w=2, d=2):
    """One side of the house; modules ordered left to right as seen from outside."""
    n = len(names)
    for k, nm in enumerate(names):
        if nm is None: continue
        t = (k - (n - 1) / 2) * 2.0
        if face == "front": put(nm, t, -d, z, 0)
        elif face == "back": put(nm, -t, d, z, 180)
        elif face == "left": put(nm, -w, -t, z, -90)
        elif face == "right": put(nm, w, t, z, 90)

HOUSES = {}
def house(name):
    def deco(f):
        HOUSES[name] = f
        return f
    return deco

# window pieces that go into each wall with an opening
WIN = {"Wall_Plaster_Window_Wide_Round": "Window_Wide_Round1", "Wall_Plaster_Window_Wide_Flat": "Window_Wide_Flat1",
       "Wall_Plaster_Window_Thin_Round": "Window_Thin_Round1", "Wall_UnevenBrick_Window_Wide_Round": "Window_Wide_Round1",
       "Wall_UnevenBrick_Window_Wide_Flat": "Window_Wide_Flat1", "Wall_UnevenBrick_Window_Thin_Round": "Window_Thin_Round1"}
SHUT = {"Window_Wide_Round1": "WindowShutters_Wide_Round_Open", "Window_Wide_Flat1": "WindowShutters_Wide_Flat_Open",
        "Window_Thin_Round1": "WindowShutters_Thin_Round_Open"}
ROOF_Z = 0.62  # the kit's roofs are steep; flattened so a house is not taller than the castle

def walls(w, d, front, right, left, back, z=0.0, door=None, shutters=False, post="Corner_Exterior_Wood"):
    """w, d: half sizes in kit metres. door: (module index on the front, door piece)."""
    for face, names in (("front", front), ("right", right), ("left", left), ("back", back)):
        hw = w if face in ("front", "back") else d
        side(face, names, z, w, d)
        n = len(names)
        for k, nm in enumerate(names):
            if nm in WIN:
                t = (k - (n - 1) / 2) * 2.0
                pos = {"front": (t, -d, 0), "back": (-t, d, 180), "left": (-w, -t, -90), "right": (w, t, 90)}[face]
                put(WIN[nm], pos[0], pos[1], z, pos[2])
                if shutters:
                    put(SHUT[WIN[nm]], pos[0], pos[1], z, pos[2])
    if door:
        k, piece = door
        t = (k - (len(front) - 1) / 2) * 2.0
        put(piece, t - 0.55, -d, z)
    for (x, y) in ((-w, -d), (w, -d), (w, d), (-w, d)):
        put(post, x, y, z)

def roof(w, d, z, front_piece="Roof_Front_Brick4", size="4x4", along_x=False):
    # ridge along y (gable toward the front); along_x turns it so the long side faces the front
    rz = (1, 1, ROOF_Z)
    if along_x:
        put("Roof_RoundTiles_" + size, 0, 0, z, 90, rz)
        put(front_piece, -w, 0, z, -90, rz)
        put(front_piece, w, 0, z, 90, rz)
    else:
        put("Roof_RoundTiles_" + size, 0, 0, z, 0, rz)
        put(front_piece, 0, -d, z, 0, rz)
        put(front_piece, 0, d, z, 180, rz)

P = "Wall_Plaster_"
B = "Wall_UnevenBrick_"

# --- 2 x 2 tiles (two modules a side); the door on the right module of the front
@house("Cottage")       # white plaster, round windows with shutters
def _():
    walls(2, 2, [P + "Window_Wide_Round", P + "Door_Round"], [P + "Window_Wide_Round", P + "Straight"],
          [P + "Straight", P + "Straight"], [P + "Straight", P + "Straight"], door=(1, "Door_1_Round"), shutters=True)
    roof(2, 2, 3.12)

@house("Stonehouse")    # uneven grey stone
def _():
    walls(2, 2, [B + "Window_Wide_Flat", B + "Door_Flat"], [B + "Window_Wide_Flat", B + "Straight"],
          [B + "Straight", B + "Straight"], [B + "Straight", B + "Straight"], door=(1, "Door_4_Flat"),
          post="Corner_Exterior_Brick")
    roof(2, 2, 3.12)

@house("Timber")        # plaster with a wooden grid (timber frame)
def _():
    walls(2, 2, [P + "Window_Thin_Round", P + "Door_Flat"], [P + "WoodGrid", P + "Window_Thin_Round"],
          [P + "WoodGrid", P + "WoodGrid"], [P + "WoodGrid", P + "WoodGrid"], door=(1, "Door_2_Flat"))
    roof(2, 2, 3.12)

@house("TwoStorey")     # stone ground floor, plaster upper floor
def _():
    walls(2, 2, [B + "Window_Wide_Round", B + "Door_Round"], [B + "Window_Wide_Round", B + "Straight"],
          [B + "Straight", B + "Straight"], [B + "Straight", B + "Straight"], door=(1, "Door_8_Round"),
          post="Corner_Exterior_Brick")
    walls(2, 2, [P + "Window_Wide_Flat", P + "Window_Wide_Flat"], [P + "WoodGrid", P + "Window_Wide_Flat"],
          [P + "WoodGrid", P + "WoodGrid"], [P + "WoodGrid", P + "WoodGrid"], z=3.12, shutters=True)
    roof(2, 2, 6.24)

# --- 3 x 2 tiles (shop, forge): three modules wide, the door in the middle, the long side to the front
@house("Shop")
def _():
    walls(3, 2, [P + "Window_Wide_Round", P + "Door_Round", P + "Window_Wide_Round"], [P + "Window_Wide_Round", P + "Straight"],
          [P + "Straight", P + "Straight"], [P + "Straight", P + "Straight", P + "Straight"], door=(1, "Door_8_Round"), shutters=True)
    roof(3, 2, 3.12, size="4x6", along_x=True)

@house("Forge")
def _():
    walls(3, 2, [B + "Window_Wide_Flat", B + "Door_Flat", B + "Window_Wide_Flat"], [B + "Straight", B + "Window_Wide_Flat"],
          [B + "Straight", B + "Straight"], [B + "Straight", B + "Straight", B + "Straight"], door=(1, "Door_4_Flat"),
          post="Corner_Exterior_Brick")
    roof(3, 2, 3.12, size="4x6", along_x=True)
    put("Prop_Chimney2", 2.0, 1.0, 3.12)


# ---------- textures: colour pictures only, 512 px; the roof tiles recoloured
def _rgb_to_hsv(a):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mx = a.max(-1); mn = a.min(-1); df = mx - mn
    h = np.zeros_like(mx)
    m = df > 1e-6
    rc = np.where(m, (mx - r) / np.where(m, df, 1), 0); gc = np.where(m, (mx - g) / np.where(m, df, 1), 0)
    bc = np.where(m, (mx - b) / np.where(m, df, 1), 0)
    h = np.where(r == mx, bc - gc, np.where(g == mx, 2.0 + rc - bc, 4.0 + gc - rc))
    h = np.where(m, (h / 6.0) % 1.0, 0)
    s = np.where(mx > 1e-6, df / np.where(mx > 1e-6, mx, 1), 0)
    return h, s, mx

def _hsv_to_rgb(h, s, v):
    i = np.floor(h * 6.0); f = h * 6.0 - i; i = i.astype(int) % 6
    p = v * (1 - s); q = v * (1 - s * f); t = v * (1 - s * (1 - f))
    r = np.choose(i, [v, q, p, p, t, v]); g = np.choose(i, [t, v, v, q, p, p]); b = np.choose(i, [p, p, t, v, v, q])
    return np.stack([r, g, b], -1)

# ---------- simpler wood (owner: "the wood in the houses has too much detail ... make it simpler wood"):
# the kit's wood trim sheet (T_WoodTrim_BaseColor) is smoothed band by band, so beams, frames and doors
# are plain, even wood instead of busy grain
def _box(a, r, axis):
    # box blur of radius r along an axis, edges clamped
    pad = [(0, 0)] * a.ndim
    pad[axis] = (r + 1, r)
    p = np.pad(a, pad, mode="edge")
    c = np.cumsum(p, axis=axis)
    n = a.shape[axis]
    hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=axis)
    lo = np.take(c, np.arange(0, n), axis=axis)
    return (hi - lo) / (2 * r + 1)

def _blur(a, r):
    for _ in range(2):
        a = _box(_box(a, r, 0), r, 1)
    return a

# the wood trim sheet's bands (rows of a 512 px picture, top down) and how much to smooth each:
# [first row, last row, blur radius, how much of the old grain is kept, how much the band's own colour
#  differences are kept (blotches)]
WOOD_BANDS = [(0, 65, 10, 0.08, 0.4), (65, 128, 10, 0.08, 0.4), (128, 159, 8, 0.08, 0.4),   # light planks
              (159, 317, 10, 0.08, 0.4),                                                     # dark planks
              (317, 405, 3, 0.25, 1.0),                                                      # end-grain squares
              (405, 488, 6, 0.15, 0.6), (488, 512, 6, 0.15, 0.6)]                            # metal and grey strips
SEAMS = (65, 128)  # a thin dark line between the light planks, so they still read as planks

def simplify_wood(px):
    """px: H x W x 3 floats 0..1, top row first. Returns plain, even wood: the grain, streaks and rings
    smoothed away band by band (the bands stay sharp), a little calmer in colour."""
    h = px.shape[0]
    k = h / 512.0
    out = px.copy()
    for y0, y1, r, keep, blotch in WOOD_BANDS:
        a, b = int(round(y0 * k)), int(round(y1 * k))
        band = px[a:b]
        sm = _blur(band, max(1, int(round(r * k)))) * (1 - keep) + band * keep
        mean = sm.reshape(-1, 3).mean(0)
        out[a:b] = mean + (sm - mean) * blotch
    for y in SEAMS:
        s = int(round(y * k))
        out[max(0, s - 1):s + 1] *= 0.72
    # calmer: a little less saturated and darker (the game's toon light brightens it again)
    grey = out.mean(-1, keepdims=True)
    out = (grey + (out - grey) * 0.85) * 0.93
    return np.clip(out, 0, 1)

_simplified = set()

def simple_wood(img):
    if img.name in _simplified:
        return
    _simplified.add(img.name)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    top_down = px[::-1, :, :3]  # Blender keeps the bottom row first
    px[..., :3] = simplify_wood(top_down)[::-1]
    img.pixels[:] = px.ravel()
    img.update()

def small(img):
    if img.size[0] > TEX_PX:
        img.scale(TEX_PX, TEX_PX)

def roof_image(colour):
    name = "T_RoundTiles_" + colour
    if name in bpy.data.images:
        return bpy.data.images[name]
    src = bpy.data.images.load(os.path.join(KIT, "T_RoundTiles_BaseColor.png"))
    src.scale(TEX_PX, TEX_PX)
    px = np.array(src.pixels[:], dtype=np.float32).reshape(TEX_PX, TEX_PX, 4)
    h, s, v = _rgb_to_hsv(px[..., :3])
    hexc = ROOFS[colour].lstrip("#")
    target = np.array([int(hexc[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float32)
    th, ts, tv = (float(x) for x in _rgb_to_hsv(target.reshape(1, 1, 3)))
    tile = ((h < 30 / 256) | (h > 240 / 256)) & (s > 60 / 255)
    ms, mv = float(s[tile].mean()), float(v[tile].mean())
    h = np.where(tile, th, h)
    s = np.where(tile, np.clip(s / ms * ts, 0, 1), s)
    v = np.where(tile, np.clip(v / mv * tv, 0, 1), v)
    px[..., :3] = _hsv_to_rgb(h, s, v)
    img = bpy.data.images.new(name, TEX_PX, TEX_PX, alpha=True)
    img.pixels[:] = px.ravel()
    img.filepath_raw = os.path.join(OUT, name + ".png")
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(src)
    return img

def clean_materials(colour):
    for m in bpy.data.materials:
        if not m.use_nodes: continue
        nt = m.node_tree
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None: continue
        for l in list(nt.links):
            if l.to_node == bsdf and l.to_socket.name not in ("Base Color", "Alpha"):
                nt.links.remove(l)
        base = bsdf.inputs["Base Color"].links
        if base and base[0].from_node.type == "TEX_IMAGE":
            tn = base[0].from_node
            if m.name.startswith("MI_RoundTiles"):
                tn.image = roof_image(colour)
            elif tn.image:
                small(tn.image)
                if tn.image.name.startswith("T_WoodTrim_BaseColor"):
                    simple_wood(tn.image)

for want in WANTED:
    design, colour = want.split("_")
    fresh()
    HOUSES[design]()
    root.scale = (S, S, S)
    clean_materials(colour)
    bpy.context.view_layer.update()
    for o in list(sc.objects):
        if o.type == 'MESH':
            mw = o.matrix_world.copy(); o.parent = None; o.matrix_world = mw
    for o in sc.objects: o.select_set(o.type == 'MESH')
    bpy.context.view_layer.objects.active = next(o for o in sc.objects if o.type == 'MESH')
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, want + ".gltf"), export_format='GLTF_SEPARATE',
                              use_selection=True, export_image_format='AUTO')
    print("exported", want)
