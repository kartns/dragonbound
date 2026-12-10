# Ambient life on the island (world: ambient.gd): a small sparrow and a butterfly, in the chunky
# flat-shaded low-poly look of the farm models. None of the packs we have has them, and the free
# animated ones found online could not be downloaded here, so they are made in this script.
# Each pose is its own model (bake.gd bakes every pose from four turns, like the villagers' strides):
#   AmbientBird_perch, _peck            sitting on the ground, head up / pecking
#   AmbientBird_flyA, _flyB, _flyC      wings up, level, down (a wing beat)
#   AmbientButterfly_A, _B, _C          wings open, half up, nearly closed
# The butterfly's wings are white with dark edges: the game tints each one (orange, yellow, blue...).
# Front (head) faces -Y, like every model here; feet at z = 0. Writes assets/ambient/*.glb.
# Run:
#   blender -b --python tools/nature_bake/ambient_build.py
#   (or with the bpy module: python tools/nature_bake/ambient_build.py)
import bpy, math, os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "assets", "ambient")

# linear colours, darker than they show (the bake's toon light brightens them)
C = {
    "Brown": (0.15, 0.075, 0.03), "Cap": (0.075, 0.035, 0.015), "Belly": (0.46, 0.34, 0.19),
    "Wing": (0.10, 0.05, 0.02), "WingBar": (0.42, 0.31, 0.17), "Beak": (0.45, 0.26, 0.02),
    "Eye": (0.005, 0.005, 0.005), "Leg": (0.22, 0.12, 0.06), "Cheek": (0.55, 0.50, 0.42),
    "BWing": (0.80, 0.80, 0.78), "BEdge": (0.02, 0.018, 0.02), "BBody": (0.03, 0.025, 0.03),
}
MATS = {}
PARTS = []


def mat(name):
    if name not in MATS:
        m = bpy.data.materials.new(name)
        bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = C[name] + (1.0,)
        bsdf.inputs["Roughness"].default_value = 1.0
        MATS[name] = m
    return MATS[name]


def _done(m, scale=(1, 1, 1)):
    ob = bpy.context.active_object
    ob.scale = scale
    ob.data.materials.append(mat(m))
    PARTS.append(ob)
    return ob


def ball(m, loc, r, scale=(1, 1, 1), rot=(0, 0, 0), sub=1):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r, location=loc, rotation=rot)
    return _done(m, scale)


def cone(m, loc, r, depth, rot=(0, 0, 0), n=5):
    bpy.ops.mesh.primitive_cone_add(vertices=n, radius1=r, radius2=0.0, depth=depth, location=loc, rotation=rot)
    return _done(m)


def cyl(m, loc, r, depth, rot=(0, 0, 0), n=5):
    bpy.ops.mesh.primitive_cylinder_add(vertices=n, radius=r, depth=depth, location=loc, rotation=rot)
    return _done(m)


def plate(m, pts, thick, loc, rot):
    """A flat shape (points in its own XY plane) given a little thickness, then turned and placed."""
    n = len(pts)
    verts = [(x, y, thick / 2) for x, y in pts] + [(x, y, -thick / 2) for x, y in pts]
    faces = [list(range(n)), list(range(2 * n - 1, n - 1, -1))]
    for i in range(n):
        j = (i + 1) % n
        faces.append([i, i + n, j + n, j])
    me = bpy.data.meshes.new(m)
    me.from_pydata(verts, [], faces)
    me.update()
    ob = bpy.data.objects.new(m, me)
    bpy.context.collection.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = rot
    ob.data.materials.append(mat(m))
    PARTS.append(ob)
    return ob


def export(name):
    for o in bpy.data.objects:
        o.select_set(False)
    for o in PARTS:
        o.select_set(True)
    bpy.context.view_layer.objects.active = PARTS[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for p in ob.data.polygons:
        p.use_smooth = False
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True)
    print("wrote", path)
    bpy.data.objects.remove(ob)
    PARTS.clear()


# ---------- the sparrow (about 1 m long here; bake.gd draws it a dozen pixels long)

WING = [(0.0, 0.16), (0.10, 0.20), (0.30, 0.12), (0.52, -0.02), (0.58, -0.16), (0.40, -0.22), (0.14, -0.20), (0.0, -0.10)]
TAIL = [(-0.09, 0.0), (0.09, 0.0), (0.13, -0.34), (0.0, -0.30), (-0.13, -0.34)]


def bird(pose):
    flying = pose.startswith("fly")
    z = 0.42 if not flying else 0.42  # the body's middle above the feet
    pitch = 0.0 if flying else -0.18  # sitting, the tail end is a little lower
    head_y, head_z = -0.36, z + 0.20
    if pose == "peck":
        head_y, head_z = -0.48, z - 0.02
    ball("Brown", (0, 0.02, z), 0.24, (0.82, 1.35, 0.85), (pitch, 0, 0), sub=2)  # body
    ball("Belly", (0, -0.05, z - 0.08), 0.2, (0.72, 1.1, 0.7), (pitch, 0, 0), sub=2)  # belly
    ball("Brown", (0, head_y, head_z), 0.17, (1, 1, 0.95), sub=2)  # head
    ball("Cap", (0, head_y + 0.02, head_z + 0.07), 0.13, (0.95, 1.05, 0.6), sub=2)  # dark cap
    for s in (-1, 1):
        ball("Cheek", (s * 0.11, head_y - 0.02, head_z - 0.02), 0.07, (0.6, 1, 0.9), sub=1)
        ball("Eye", (s * 0.135, head_y - 0.06, head_z + 0.03), 0.032, sub=1)
    tip = -0.2 if pose != "peck" else -0.14
    cone("Beak", (0, head_y - 0.2, head_z - 0.02 + (tip + 0.2)), 0.05, 0.14, (math.pi / 2 + (0.5 if pose == "peck" else 0.1), 0, 0))
    plate("Wing" if flying else "Brown", TAIL, 0.03, (0, 0.30, z + (0.02 if flying else 0.06)), (0.25 if flying else 0.45, 0, 0))
    if flying:
        a = {"flyA": 1.0, "flyB": 0.1, "flyC": -0.7}[pose]
        for s in (-1, 1):
            pts = [(s * x, y) for x, y in WING]
            if s < 0:
                pts.reverse()
            plate("Wing", pts, 0.03, (s * 0.12, -0.02, z + 0.08), (0, -s * a, 0))
            bar = [(s * x, y) for x, y in [(0.08, 0.0), (0.42, -0.06), (0.44, -0.11), (0.08, -0.06)]]
            if s < 0:
                bar.reverse()
            plate("WingBar", bar, 0.04, (s * 0.12, -0.02, z + 0.08), (0, -s * a, 0))
    else:
        for s in (-1, 1):  # folded wings along the sides, tips crossing over the tail
            ball("Wing", (s * 0.17, 0.08, z + 0.06), 0.2, (0.35, 1.2, 0.6), (pitch - 0.15, 0, s * 0.1), sub=2)
            ball("WingBar", (s * 0.2, -0.02, z + 0.06), 0.07, (0.3, 1.2, 0.5), (pitch, 0, s * 0.1), sub=1)
            cyl("Leg", (s * 0.08, -0.02, 0.1), 0.022, 0.22)
            for d in (-0.35, 0.0, 0.35):
                cyl("Leg", (s * 0.08 + math.sin(d) * 0.05, -0.02 - math.cos(d) * 0.05, 0.01), 0.018, 0.12, (math.pi / 2, 0, d))
    export("AmbientBird_" + pose)


# ---------- the butterfly (about 1 m across here)

FORE = [(0.0, 0.0), (0.18, -0.16), (0.44, -0.26), (0.50, -0.16), (0.42, 0.02), (0.10, 0.06)]
HIND = [(0.0, 0.02), (0.12, 0.06), (0.34, 0.10), (0.36, 0.26), (0.20, 0.34), (0.04, 0.18)]


def butterfly(pose):
    z = 0.25
    a = {"A": 0.15, "B": 0.75, "C": 1.35}[pose]  # how far the wings are raised
    cyl("BBody", (0, 0.02, z), 0.035, 0.36, (math.pi / 2, 0, 0), n=6)
    ball("BBody", (0, -0.18, z + 0.01), 0.05, sub=1)
    for s in (-1, 1):
        cyl("BBody", (s * 0.04, -0.28, z + 0.07), 0.008, 0.18, (math.pi / 2 - 0.6, 0, s * 0.35), n=4)  # antennae
        for shape, scale_edge in ((FORE, 0.82), (HIND, 0.8)):
            pts = [(s * x, y) for x, y in shape]
            if s < 0:
                pts.reverse()
            plate("BEdge", pts, 0.02, (s * 0.03, 0.0, z), (0, -s * a, 0))
            # the white of the wing, a little smaller, lying on the dark edge (raised so it shows on top)
            cx = sum(p[0] for p in pts) / len(pts)
            cy = sum(p[1] for p in pts) / len(pts)
            inner = [(cx + (x - cx) * scale_edge, cy + (y - cy) * scale_edge) for x, y in pts]
            w = plate("BWing", inner, 0.03, (s * 0.03, 0.0, z), (0, -s * a, 0))
    export("AmbientButterfly_" + pose)


bpy.ops.wm.read_homefile(use_empty=True)
os.makedirs(OUT, exist_ok=True)
for p in ["perch", "peck", "flyA", "flyB", "flyC"]:
    bird(p)
for p in ["A", "B", "C"]:
    butterfly(p)
