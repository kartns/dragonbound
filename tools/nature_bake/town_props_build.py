# Town props that no pack has, put together in Blender for Emberhold's streets (VISUAL_IDEAS.md 5):
#   MarketStall  - a wooden stall with a striped canopy, the KayKit long table with goods under it
#   Anvil        - a dark iron anvil on a tree-stump block
#   WashingLine  - two posts, a rope and laundry hanging from it
#   FlowerBox    - a wooden planter with Cenji flowers
# Plain colours (the oaks' bark for the wood, the palette's crimson and parchment for the cloth), so the
# toon light gives them the same flat look as the rest. Writes assets/town/<Name>.glb.
# Run:
#   blender -b --python tools/nature_bake/town_props_build.py
import bpy, math, os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "assets", "town")
KAYKIT = os.path.join(HERE, "assets", "town")  # the KayKit table, with the KayKit texture in the oaks' bark
CENJI = os.path.join(HERE, "assets", "cenji")
os.makedirs(OUT, exist_ok=True)

BARK = (0.255, 0.137, 0.065, 1)
BARK_DARK = (0.18, 0.085, 0.038, 1)
IRON = (0.07, 0.07, 0.08, 1)
CRIMSON = (0.39, 0.042, 0.032, 1)  # palette CRIMSON #a83a32, linear
CREAM = (0.86, 0.77, 0.55, 1)
ROPE = (0.55, 0.45, 0.3, 1)
CLOTHES = [(0.86, 0.77, 0.55, 1), (0.1, 0.16, 0.3, 1), (0.39, 0.042, 0.032, 1), (0.85, 0.85, 0.8, 1)]


def reset():
    bpy.ops.wm.read_homefile(use_empty=True)


def mat(name, col):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_backface_culling = False
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = col
    b.inputs["Roughness"].default_value = 1.0
    return m


def box(name, size, loc, col, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    o.data.materials.append(mat(str(col), col))
    bpy.ops.object.transform_apply(scale=True)
    return o


def cyl(name, r, h, loc, col, verts=8, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=h, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(mat(str(col), col))
    return o


def import_glb(path, loc=(0, 0, 0), scale=1.0, rot_z=0.0):
    before = set(bpy.data.objects)
    if path.endswith(".gltf") or path.endswith(".glb"):
        bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.parent is None:
            o.location = loc
            o.scale = (scale, scale, scale)
            o.rotation_euler[2] = rot_z
    return new


def export(name):
    for o in bpy.data.objects:
        o.select_set(o.type == "MESH" or o.type == "EMPTY")
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_image_format="AUTO")
    print("wrote", path)


def market_stall():
    reset()
    w, d = 2.4, 1.2  # metres, along x and y
    # the table with its goods (KayKit), and crates beside it
    import_glb(os.path.join(KAYKIT, "table_long_decorated_A.gltf"), (0, 0.1, 0), 0.62)
    # four posts, the back ones taller so the canopy slopes toward the front (-y)
    for sx in (-1, 1):
        cyl("PostF", 0.05, 1.9, (sx * w / 2, -d / 2, 0.95), BARK)
        cyl("PostB", 0.05, 2.3, (sx * w / 2, d / 2, 1.15), BARK)
    # striped canopy: 6 strips from the back post tops to the front post tops, hanging a little over
    n = 6
    slope = math.atan2(0.4, d)
    for i in range(n):
        x = -w / 2 - 0.1 + (w + 0.2) * (i + 0.5) / n
        box("Canopy", ((w + 0.2) / n, d + 0.4, 0.04), (x, 0, 2.1), CRIMSON if i % 2 == 0 else CREAM, (-slope, 0, 0))
    # a scalloped valance along the front
    for i in range(n * 2):
        x = -w / 2 - 0.1 + (w + 0.2) * (i + 0.5) / (n * 2)
        box("Valance", ((w + 0.2) / (n * 2) * 0.9, 0.03, 0.18), (x, -d / 2 - 0.2, 1.8), CRIMSON if (i // 2) % 2 == 0 else CREAM)
    export("MarketStall")


def anvil():
    reset()
    cyl("Block", 0.32, 0.55, (0, 0, 0.275), BARK, 10)
    cyl("BlockTop", 0.3, 0.02, (0, 0, 0.555), (0.42, 0.28, 0.15, 1), 10)
    box("Foot", (0.5, 0.3, 0.08), (0, 0, 0.6), IRON)
    box("Waist", (0.26, 0.18, 0.2), (0, 0, 0.74), IRON)
    box("Face", (0.62, 0.26, 0.14), (0.04, 0, 0.9), IRON)
    # the horn: a tapered cone pointing along -x
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.11, radius2=0.01, depth=0.34, location=(-0.42, 0, 0.9), rotation=(0, -math.pi / 2, 0))
    h = bpy.context.active_object
    h.data.materials.append(mat(str(IRON), IRON))
    # a hammer lying on it
    box("HammerHead", (0.08, 0.16, 0.08), (0.15, 0.02, 1.01), IRON)
    cyl("HammerHandle", 0.02, 0.4, (0.15, -0.2, 1.0), BARK, 6, (math.pi / 2, 0, 0))
    export("Anvil")


def washing_line():
    reset()
    span = 3.0
    for sx in (-1, 1):
        cyl("Post", 0.05, 1.9, (sx * span / 2, 0, 0.95), BARK)
        box("Arm", (0.06, 0.4, 0.05), (sx * span / 2, 0, 1.85), BARK)
    # the rope sags a little: short segments along a curve
    seg = 12
    pts = []
    for i in range(seg + 1):
        x = -span / 2 + span * i / seg
        z = 1.82 - 0.18 * (1 - (2 * i / seg - 1) ** 2)
        pts.append((x, z))
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        ln = math.hypot(x1 - x0, z1 - z0)
        cyl("Rope", 0.012, ln, ((x0 + x1) / 2, 0, (z0 + z1) / 2), ROPE, 5, (0, math.pi / 2 - math.atan2(z1 - z0, x1 - x0), 0))
    # laundry: sheets and shirts hanging from the rope
    items = [(-0.95, 0.55, 0.7, 0), (-0.25, 0.45, 0.5, 1), (0.35, 0.5, 0.75, 2), (0.95, 0.4, 0.45, 3)]
    for x, wd, ht, c in items:
        t = (x + span / 2) / span
        z = 1.82 - 0.18 * (1 - (2 * t - 1) ** 2)
        box("Cloth", (wd, 0.02, ht), (x, 0, z - ht / 2), CLOTHES[c])
    export("WashingLine")


def flower_box():
    reset()
    box("Box", (1.0, 0.36, 0.28), (0, 0, 0.14), BARK)
    box("Rim", (1.04, 0.4, 0.04), (0, 0, 0.29), BARK_DARK)
    box("Soil", (0.94, 0.3, 0.02), (0, 0, 0.27), (0.12, 0.07, 0.04, 1))
    for i, n in enumerate(["FLOWER_02_YellowCluster", "FLOWER_05_RedWildflower", "FLOWER_01_WhiteCluster", "FLOWER_05_RedWildflower"]):
        import_glb(os.path.join(CENJI, n + ".glb"), (-0.36 + i * 0.24, 0, 0.27), 0.55, i * 1.3)
    export("FlowerBox")


market_stall()
anvil()
washing_line()
flower_box()
