# The farm in the north-west meadow: crops, hay and a scarecrow in the chunky low-poly look of the
# Cenji oaks and our own tall grass (none of the packs has crops). Flat-shaded parts in plain colours,
# darker than they show in the game (the bake's toon light brightens them). Writes assets/farm/Farm*.glb.
# Run:
#   blender -b --python tools/nature_bake/farm_build.py
import bpy, math, os, random

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "assets", "farm")

# linear colours
C = {
    "Wheat": (0.36, 0.22, 0.04), "WheatEar": (0.46, 0.30, 0.06), "WheatLeaf": (0.22, 0.24, 0.05),
    "Cabbage": (0.16, 0.30, 0.06), "CabbageDark": (0.07, 0.17, 0.04), "CabbageCore": (0.30, 0.42, 0.12),
    "Pumpkin": (0.42, 0.11, 0.015), "PumpkinDark": (0.30, 0.07, 0.01), "Stem": (0.10, 0.10, 0.03), "Leaf": (0.08, 0.18, 0.04),
    "Hay": (0.38, 0.26, 0.06), "HayEnd": (0.28, 0.17, 0.04), "Twine": (0.10, 0.05, 0.02),
    "Wood": (0.17, 0.09, 0.04), "Shirt": (0.06, 0.10, 0.20), "Patch": (0.32, 0.05, 0.03),
    "Sack": (0.38, 0.29, 0.15), "Face": (0.03, 0.02, 0.02), "Band": (0.20, 0.04, 0.02),
}
MATS = {}


def mat(name):
    if name not in MATS:
        m = bpy.data.materials.new(name)
        bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = C[name] + (1.0,)
        bsdf.inputs["Roughness"].default_value = 1.0
        MATS[name] = m
    return MATS[name]


PARTS = []


def _done(m, scale=(1, 1, 1)):
    ob = bpy.context.active_object
    ob.scale = scale
    ob.data.materials.append(mat(m))
    PARTS.append(ob)
    return ob


def cyl(m, loc, r, depth, n=6, rot=(0, 0, 0), r2=None, scale=(1, 1, 1)):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=n, radius=r, depth=depth, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=n, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot)
    return _done(m, scale)


def ball(m, loc, r, scale=(1, 1, 1), rot=(0, 0, 0), sub=1):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r, location=loc, rotation=rot)
    return _done(m, scale)


def box(m, loc, size, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    return _done(m, size)


def export(name):
    for o in bpy.data.objects:
        o.select_set(False)
    for o in PARTS:
        o.select_set(True)
    bpy.context.view_layer.objects.active = PARTS[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    for p in ob.data.polygons:
        p.use_smooth = False
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True)
    print("wrote", path)
    bpy.data.objects.remove(ob)
    PARTS.clear()


def tilt_to(dx, dy, ang):
    """Euler rotation tilting the +Z axis by ang toward (dx, dy)."""
    a = math.atan2(dy, dx)
    return (-math.sin(a) * ang, math.cos(a) * ang, 0)


def wheat():
    random.seed(3)
    for i in range(11):
        a = random.uniform(0, math.tau)
        d = random.uniform(0.0, 0.13)
        x, y = math.cos(a) * d, math.sin(a) * d
        h = random.uniform(0.7, 0.95)
        lean = random.uniform(0.05, 0.2)
        rot = tilt_to(math.cos(a), math.sin(a), lean)
        tx = x + math.sin(lean) * h * math.cos(a)
        ty = y + math.sin(lean) * h * math.sin(a)
        cyl("Wheat", ((x + tx) / 2, (y + ty) / 2, h / 2), 0.014, h, 4, rot)
        cyl("WheatEar", (tx, ty, h + 0.06), 0.04, 0.2, 6, rot, r2=0.012)
    for i in range(4):  # a few leaves low down
        a = i * math.tau / 4 + 0.5
        cyl("WheatLeaf", (math.cos(a) * 0.08, math.sin(a) * 0.08, 0.16), 0.035, 0.34, 3, tilt_to(math.cos(a), math.sin(a), 0.6), r2=0.004, scale=(1, 0.35, 1))
    export("FarmWheat")


def cabbage():
    ball("CabbageCore", (0, 0, 0.15), 0.15, (1, 1, 0.85))
    for i in range(6):
        a = i * math.tau / 6 + 0.3
        ball("Cabbage" if i % 2 else "CabbageDark", (math.cos(a) * 0.13, math.sin(a) * 0.13, 0.1), 0.15,
             (0.95, 0.75, 0.42), (0, -0.7, a))
    export("FarmCabbage")


def pumpkin():
    for i in range(8):
        a = i * math.tau / 8
        ball("Pumpkin" if i % 2 else "PumpkinDark", (math.cos(a) * 0.09, math.sin(a) * 0.09, 0.15), 0.16,
             (1.0, 0.55, 0.95), (0, 0, a), sub=2)
    cyl("Stem", (0.01, 0, 0.32), 0.028, 0.1, 5, (0.25, 0.15, 0))
    ball("Leaf", (0.27, 0.12, 0.03), 0.13, (1, 0.7, 0.18), (0, 0, 0.6))
    export("FarmPumpkin")


def hay_round():
    cyl("Hay", (0, 0, 0.55), 0.55, 0.85, 12, (0, math.pi / 2, 0))
    for s in (-1, 1):
        cyl("HayEnd", (s * 0.43, 0, 0.55), 0.47, 0.02, 12, (0, math.pi / 2, 0))
        cyl("Hay", (s * 0.44, 0, 0.55), 0.18, 0.02, 8, (0, math.pi / 2, 0))
    export("FarmHayRound")


def bale(x, y, z, rz=0.0):
    box("Hay", (x, y, z + 0.22), (1.0, 0.5, 0.44), (0, 0, rz))
    for t in (-0.25, 0.25):
        box("Twine", (x + t * math.cos(rz), y + t * math.sin(rz), z + 0.22), (0.03, 0.52, 0.46), (0, 0, rz))


def hay_stack():
    bale(0, -0.27, 0)
    bale(0.05, 0.27, 0, 0.05)
    bale(0.02, 0.0, 0.44, -0.08)
    export("FarmHayStack")


def scarecrow():
    box("Wood", (0, 0, 0.85), (0.08, 0.08, 1.7))
    box("Wood", (0, 0, 1.27), (1.1, 0.06, 0.06))
    cyl("Shirt", (0, 0, 1.12), 0.2, 0.5, 6, r2=0.15)
    box("Patch", (0.06, -0.17, 1.05), (0.1, 0.03, 0.1), (0.15, 0, 0.3))
    for s in (-1, 1):
        cyl("Shirt", (s * 0.3, 0, 1.27), 0.075, 0.42, 6, (0, math.pi / 2, 0))
        cyl("Hay", (s * 0.56, 0, 1.27), 0.07, 0.12, 6, (0, s * math.pi / 2, 0), r2=0.02)
    cyl("Hay", (0, 0, 0.84), 0.15, 0.1, 6, (math.pi, 0, 0), r2=0.03)  # straw under the shirt
    ball("Sack", (0, 0, 1.53), 0.15, (1, 1, 1.05), sub=2)
    for s in (-1, 1):
        box("Face", (s * 0.05, -0.135, 1.56), (0.035, 0.02, 0.035), (0, 0, 0.785))
    for i in range(4):
        box("Face", (-0.045 + i * 0.03, -0.14, 1.48 - abs(i - 1.5) * 0.008), (0.018, 0.02, 0.008))
    cyl("Hay", (0, 0, 1.66), 0.26, 0.03, 10)
    cyl("Hay", (0, 0, 1.74), 0.13, 0.15, 8, r2=0.1)
    cyl("Band", (0, 0, 1.69), 0.133, 0.035, 8)
    export("FarmScarecrow")


bpy.ops.wm.read_homefile(use_empty=True)
os.makedirs(OUT, exist_ok=True)
wheat()
cabbage()
pumpkin()
hay_round()
hay_stack()
scarecrow()
