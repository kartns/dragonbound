# The tall grass (VISUAL_IDEAS.md 4; owner's pick "B" of four): a chunky low-poly clump that fits the
# Cenji oaks, instead of the pack's fine, straw-coloured grass. Ten blades, an inner ring standing up
# and an outer ring leaning out low; each blade is a V in cross-section (its two halves face different
# ways, so the toon light gives it two tones, like the oak leaves), with a rounded tip (pointed tips
# looked like spikes, owner) arching outward. The oaks' leaf greens, warmed a little toward the meadow
# (they came out cool and minty in the game's light). Writes assets/cenji/GrassClump_Arch.glb.
# Run:
#   blender -b --python tools/nature_bake/grass_build.py
import bpy, bmesh, math, os, random

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "assets", "cenji", "GrassClump_Arch.glb")
COLOURS = [("LeafDark", (0.07, 0.16, 0.05, 1.0)), ("Leaf", (0.15, 0.30, 0.08, 1.0)), ("LeafLight", (0.27, 0.40, 0.10, 1.0))]
# A blade's outline: (t from foot 0 to tip 1, half width as a share of its width), rounded at the tip.
ROUND = [(0.0, 0.9), (0.5, 1.0), (0.8, 0.85), (0.93, 0.55), (1.0, 0.0)]
# (angle round the clump, foot's distance from the middle, height, half width, lean, bend at the tip), in metres and radians
INNER = [(i * math.tau / 4 + 0.4, 0.03, 0.62, 0.075, 0.22, 0.55) for i in range(4)]
OUTER = [(i * math.tau / 6, 0.1, 0.42, 0.07, 0.55, 0.7) for i in range(6)]


def material(name, col):
    m = bpy.data.materials.new(name)
    m.use_backface_culling = False
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = 1.0
    return m


def blade(bm, a, r0, h, w, tilt, bend, crease, mat_i):
    out = (math.cos(a), math.sin(a))
    side = (-out[1], out[0])

    def at(t, s, c):
        # t: 0 at the foot .. 1 at the tip; s: across; c: how far the crease pushes out
        lean = math.sin(tilt) * h * t + bend * h * t * t
        d = r0 + lean + c
        z = math.cos(tilt) * h * t - 0.35 * bend * h * t * t
        return (out[0] * d + side[0] * s, out[1] * d + side[1] * s, z)

    rows = []
    for t, hw in ROUND:
        if hw <= 0.0:
            rows.append([bm.verts.new(at(t, 0, 0))])
        else:
            rows.append([bm.verts.new(at(t, -w * hw, 0)), bm.verts.new(at(t, 0, crease * hw)), bm.verts.new(at(t, w * hw, 0))])
    for r0_, r1 in zip(rows, rows[1:]):
        if len(r1) == 1:
            faces = [(r0_[0], r0_[1], r1[0]), (r0_[1], r0_[2], r1[0])]
        else:
            faces = [(r0_[0], r0_[1], r1[1], r1[0]), (r0_[1], r0_[2], r1[2], r1[1])]
        for vs in faces:
            f = bm.faces.new(vs)
            f.material_index = mat_i
            f.smooth = False


bpy.ops.wm.read_homefile(use_empty=True)
random.seed(7)
me = bpy.data.meshes.new("GrassClump_Arch")
ob = bpy.data.objects.new("GrassClump_Arch", me)
bpy.context.scene.collection.objects.link(ob)
for n, c in COLOURS:
    me.materials.append(material(n, c))
bm = bmesh.new()
for a, r0, h, w, tilt, bend in INNER + OUTER:
    a += random.uniform(-0.25, 0.25)
    h *= random.uniform(0.85, 1.15)
    mat_i = random.choice([1, 1, 2]) if h > 0.45 else random.choice([0, 1])
    blade(bm, a, r0, h, w, tilt, bend, w * 0.55, mat_i)
bm.to_mesh(me)
bm.free()
ob.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True)
print("wrote", OUT)
