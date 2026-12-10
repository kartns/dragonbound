# The story's meteor (owner: "an NPC that found something that just fell from the Sky ... a meteor that
# crack opens and 3 eggs appears ... There you choose your beast"): a dark, glowing-cracked rock in a
# scorched crater, the same rock split open, and the three eggs (one per starter: Emberpup's ember
# red, Shadepaw's night purple with a gold moon, Galefinch's sky blue with white feathers).
# Flat-shaded low-poly like the farm and the Cenji rocks. Writes assets/meteor/*.glb.
# Run (Blender, or the bpy module):
#   python3.13 tools/nature_bake/meteor_build.py
import bpy, bmesh, math, os, random
from mathutils import Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "assets", "meteor")

# linear colours (the bake's toon light brightens them)
C = {
    "Rock": (0.035, 0.03, 0.035), "RockLight": (0.07, 0.06, 0.065), "Glow": (0.9, 0.16, 0.01),
    "Core": (0.95, 0.30, 0.02), "Scorch": (0.05, 0.035, 0.025), "Dirt": (0.20, 0.12, 0.06),
    "DirtLight": (0.30, 0.19, 0.09),
    "EggFire": (0.62, 0.16, 0.03), "EggFireSpot": (0.06, 0.04, 0.05), "EggFireBand": (0.95, 0.45, 0.05),
    "EggDark": (0.05, 0.035, 0.08), "EggDarkSpot": (0.18, 0.08, 0.20), "EggMoon": (1.0, 0.62, 0.05),
    "EggWind": (0.22, 0.30, 0.62), "EggWindSpot": (0.85, 0.88, 0.95), "EggWindBand": (0.30, 0.22, 0.55),
}
FRONT = (0.707, -0.707)  # the side toward the viewer at the bake's turn 0
GLOW = {}  # emission bakes to white in the toon light: plain bright colours instead
MATS = {}
PARTS = []


def mat(name):
    if name not in MATS:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = C[name] + (1.0,)
        bsdf.inputs["Roughness"].default_value = 1.0
        if name in GLOW:
            bsdf.inputs["Emission Color"].default_value = C[name] + (1.0,)
            bsdf.inputs["Emission Strength"].default_value = GLOW[name]
        MATS[name] = m
    return MATS[name]


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)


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
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True)
    print("wrote", path)
    bpy.data.objects.remove(ob)
    PARTS.clear()


def add(ob, m):
    ob.data.materials.append(mat(m))
    PARTS.append(ob)
    return ob


def lumpy_rock(r, seed, sub=2, amp=0.22):
    """A rough rock: an icosphere pushed in and out by noise; a few faces glow (the cracks)."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r)
    ob = bpy.context.active_object
    off = Vector((seed * 3.1, seed * 1.7, seed * 2.3))
    for v in ob.data.vertices:
        n = noise.noise(v.co * (1.6 / r) + off)
        v.co *= 1.0 + amp * n
    ob.data.materials.append(mat("Rock"))
    ob.data.materials.append(mat("RockLight"))
    ob.data.materials.append(mat("Glow"))
    rnd = random.Random(seed)
    for p in ob.data.polygons:
        k = rnd.random()
        p.material_index = 2 if k < 0.12 else (1 if k < 0.45 else 0)
    PARTS.append(ob)
    return ob


def crater(r=1.7):
    # scorched ground, then a ring of thrown-up dirt and a few clods
    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=r * 0.92, depth=0.04, location=(0, 0, 0.02))
    add(bpy.context.active_object, "Scorch")
    rnd = random.Random(7)
    n = 13
    for i in range(n):
        a = i / n * math.tau + rnd.uniform(-0.1, 0.1)
        rr = r * rnd.uniform(0.9, 1.05)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=rnd.uniform(0.32, 0.45),
                                              location=(math.cos(a) * rr, math.sin(a) * rr, 0.02))
        ob = bpy.context.active_object
        ob.scale = (1.3, 0.9, rnd.uniform(0.35, 0.5))
        ob.rotation_euler = (0, 0, a)
        add(ob, "Dirt" if i % 3 else "DirtLight")
    for i in range(5):
        a = rnd.uniform(0, math.tau)
        rr = r * rnd.uniform(1.15, 1.4)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.14, location=(math.cos(a) * rr, math.sin(a) * rr, 0.05))
        add(bpy.context.active_object, "Dirt")


def meteor_closed():
    clear()
    crater()
    ob = lumpy_rock(0.85, 3)
    ob.location = (0, 0, 0.55)
    ob.scale = (1.0, 0.95, 0.85)
    export("MeteorClosed")


def meteor_open():
    """The rock split into four shell pieces fallen outward, a glowing core in the middle."""
    clear()
    crater()
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.75, depth=0.08, location=(0, 0, 0.06))
    add(bpy.context.active_object, "Core")
    # shell pieces: half-domes, each a quarter of the rock, tipped outward; the front one (toward the
    # viewer, -x -y at the bake's turn 0 ... kept low) leaves the middle open
    # FRONT is 315 degrees: no piece there, so the middle (and the eggs) can be seen
    for i, a in enumerate([math.radians(d) for d in (45, 135, 225)]):
        ob = lumpy_rock(0.7, 11 + i, sub=2, amp=0.18)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        # keep only the outer quarter: cut away everything on the inner side
        d = Vector((math.cos(a), math.sin(a), 0))
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=d * 0.18, plane_no=d, clear_inner=True)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, -0.05), plane_no=(0, 0, 1), clear_inner=True)
        bm.to_mesh(ob.data)
        bm.free()
        # the broken face inside glows
        ob.data.update()
        tip = 0.75 if i != 1 else 0.4  # the side pieces fall flatter than the back one
        ob.rotation_euler = (-math.sin(a) * -tip, math.cos(a) * tip, 0)
        ob.location = (math.cos(a) * 0.55, math.sin(a) * 0.55, 0.05)
        ob.scale = (1.0, 1.0, 0.9)
    export("MeteorOpen")


def egg(name, base, spot, band=None, moon=False):
    """An egg about 0.8 m tall: a sphere stretched up and narrowed at the top, spots or bands."""
    clear()
    bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.34)
    ob = bpy.context.active_object
    for v in ob.data.vertices:
        z = v.co.z / 0.34
        k = 1.0 - 0.18 * max(0.0, z)
        v.co.x *= k
        v.co.y *= k
        v.co.z = v.co.z * 1.25 + 0.42
    add(ob, base)
    rnd = random.Random(hash(name) % 1000)
    if band:
        bpy.ops.mesh.primitive_torus_add(major_radius=0.33, minor_radius=0.035, major_segments=16, minor_segments=5, location=(0, 0, 0.42))
        ob = bpy.context.active_object
        ob.scale = (1.0, 1.0, 0.8)
        add(ob, band)
    for i in range(9):
        z = rnd.uniform(-0.6, 0.75)
        a = rnd.uniform(0, math.tau)
        rr = 0.34 * math.sqrt(max(0.05, 1 - z * z)) * (1.0 - 0.18 * max(0.0, z))
        p = Vector((math.cos(a) * rr, math.sin(a) * rr, z * 0.34 * 1.25 + 0.42))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=rnd.uniform(0.045, 0.08), location=p)
        s = bpy.context.active_object
        s.scale = (1.0, 1.0, 0.45)
        s.rotation_euler = Vector((0, 0, 1)).rotation_difference(Vector((p.x, p.y, (p.z - 0.42) * 0.6))).to_euler()
        add(s, spot)
    if moon:
        # a gold crescent on the front (toward the viewer: -x -y)
        for k, (r, off) in enumerate([(0.11, 0.0)]):
            bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=r, depth=0.03)
            m = bpy.context.active_object
            d = Vector((FRONT[0], FRONT[1], 0))
            m.location = d * 0.33 + Vector((0, 0, 0.52))
            m.rotation_euler = Vector((0, 0, 1)).rotation_difference(d).to_euler()
            add(m, "EggMoon")
            bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.1, depth=0.03)
            c = bpy.context.active_object
            t = Vector((-d.y, d.x, 0))  # sideways along the egg's surface: the cover leaves a crescent
            c.location = d * 0.352 + Vector((0, 0, 0.555)) + t * 0.045
            c.rotation_euler = m.rotation_euler
            add(c, base)
    export(name)


meteor_closed()
meteor_open()
egg("EggFire", "EggFire", "EggFireSpot", band="EggFireBand")
egg("EggDark", "EggDark", "EggDarkSpot", moon=True)
egg("EggWind", "EggWind", "EggWindSpot", band="EggWindBand")
