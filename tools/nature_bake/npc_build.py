# Builds Dragonbound's villagers (owner: "change the NPCs" with the Modular Character Outfits - Fantasy
# pack, Quaternius, CC0; the heads are new chibi heads made here, the owner's choice, since the free pack has
# no heads). Each villager: one of the pack's four outfits (Peasant / Ranger, male / female, two colours),
# arms lowered from the T-pose, children scaled down, and a cartoon head built from simple shapes in the
# villager's own colours (world.json "pal": skin, hair, beard, hat, cap, band): face, eyes with two
# highlights, brows, mouth, ears, a hairstyle, beard and headwear.
# Run (the pack is in the repo root, not in git):
#   blender -b --python tools/nature_bake/npc_build.py -- "<pack>/Modular Character Outfits - Fantasy[Standard]" \
#       godot/data/world.json <out dir> [--sheet <png>] [--only id,id]
# With --export, every villager is written to <out dir> (tools/nature_bake/assets/npc/) as three still
# models, <id>_stand, <id>_stepA and <id>_stepB (a walking step with the left, then the right leg forward),
# the pose applied, one mesh, colour pictures only at 256 px in <out dir>/tex; bake.gd bakes them.
import bpy, bmesh, os, sys, math, json
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:]
PACK, WORLD, OUT = args[0], args[1], args[2]
SHEET = args[args.index("--sheet") + 1] if "--sheet" in args else ""
EXPORT = "--export" in args
ONLY = args[args.index("--only") + 1].split(",") if "--only" in args else []
OUTFITS = os.path.join(PACK, "Exports", "glTF (Godot-Unreal)", "Outfits")
TEXTURES = os.path.join(PACK, "Textures")
ALT = {"Peasant": "Peasant/T_Peasant_2_BaseColor.png", "Ranger": "Ranger/T_Ranger_3_BaseColor.png"}

# Chibi bodies like the hero's (owner: "tweak the bodies to seem like the hero one"): the pack's skeleton is
# shortened bone by bone (length along the bone, thickness across it), so the clothes keep their shapes:
# short thick legs, a short torso, short arms, narrower shoulders, big feet and hands.
CHIBI = {  # bone: (thickness, length)
    "thigh_l": (1.1, 0.5), "thigh_r": (1.1, 0.5), "calf_l": (1.1, 0.5), "calf_r": (1.1, 0.5),
    "foot_l": (1.0, 1.0), "foot_r": (1.0, 1.0),
    "pelvis": (1.0, 0.8), "spine_01": (0.95, 0.55), "spine_02": (0.95, 0.55), "spine_03": (0.95, 0.6),
    "neck_01": (1.0, 0.4), "clavicle_l": (1.0, 0.75), "clavicle_r": (1.0, 0.75),
    "upperarm_l": (1.15, 0.5), "upperarm_r": (1.15, 0.5), "lowerarm_l": (1.15, 0.5), "lowerarm_r": (1.15, 0.5),
    "hand_l": (0.9, 0.9), "hand_r": (0.9, 0.9),
}

R = 0.15  # head radius: a 30 cm head, chibi on a 1.75 m body (the owner picked chibi heads)

# The castle guards wear a whole suit of armour (owner: "add them to the guards of the castle"): "Solus the
# Knight" by ManNeko (manneko.itch.io/solustheknight, free; the author: use it in your game, no credit
# needed), its glTF download unpacked to "Solus the Knight/" in the repo root (not in git). Rigged, 2.6k
# polygons, a closed helmet, so it needs no head of ours. Its bones get the same chibi treatment
# (KNIGHT_CHIBI), with a bigger helmet (KNIGHT_HEAD), and the arms come down from its A-pose (KNIGHT_ARMS).
KNIGHT = os.path.join(os.path.dirname(os.path.abspath(WORLD)), "..", "..", "Solus the Knight", "Solus_the_knight.gltf")
KNIGHT_CHIBI = {
    "Rig_Upper_Leg_L": (1.1, 0.5), "Rig_Upper_Leg_R": (1.1, 0.5), "Rig_Lower_Leg_L": (1.1, 0.5), "Rig_Lower_Leg_R": (1.1, 0.5),
    "Rig_Foot_L": (1.0, 0.7), "Rig_Foot_R": (1.0, 0.7), "Rig_Toes_L": (1.0, 0.6), "Rig_Toes_R": (1.0, 0.6),  # shorter pointed shoes (listed, so no squashed shin is passed on)
    "Rig_Hips": (1.0, 0.8), "Rig_Spine": (0.95, 0.55), "Rig_Spine 1": (0.95, 0.55), "Rig_Chest": (0.95, 0.6),
    "Rig_Neck": (1.0, 0.4), "Rig_Shoulder_L": (1.0, 0.75), "Rig_Shoulder_R": (1.0, 0.75),
    "Rig_Upper_Arm_L": (1.15, 0.5), "Rig_Upper_Arm_R": (1.15, 0.5), "Rig_Lower_Arm_L": (1.15, 0.5), "Rig_Lower_Arm_R": (1.15, 0.5),
    "Rig_hand_L": (0.9, 0.9), "Rig_hand_R": (0.9, 0.9),
}
KNIGHT_HEAD = 1.45  # the helmet, bigger like the villagers' chibi heads
KNIGHT_ARMS = 38  # degrees the arms come down from the A-pose
KNIGHT_BONES = {"thigh_l": "Rig_Upper_Leg_L", "thigh_r": "Rig_Upper_Leg_R", "calf_l": "Rig_Lower_Leg_L",
                "calf_r": "Rig_Lower_Leg_R", "upperarm_l": "Rig_Upper_Arm_L", "upperarm_r": "Rig_Upper_Arm_R"}
KNIGHT_CLOTH = "#536e95"  # palette ROOF_BLUE, the castle's roofs and flags: the suit's dark cloth in "blue"

# Who wears what. outfit: pack outfit, alt: its second colour set; hair: style; face: eyes / brows / mouth.
LOOKS = {
    "elder":  dict(outfit="Male_Peasant", alt=True, hair="bald", beard="long", hat="soft", eyes="sleepy", brows="soft", mouth="smile", nose=True),
    "healer": dict(outfit="Female_Peasant", alt=False, hair="bun", eyes="round", brows="soft", mouth="smile", lashes=True),
    "shop":   dict(outfit="Male_Peasant", alt=False, hair="short", beard="moustache", hat="cap", eyes="round", brows="thick", mouth="grin", nose=True),
    "kira":   dict(outfit="Female_Ranger", alt=False, hair="ponytail", hat="band", eyes="round", brows="sharp", mouth="grin", lashes=True),
    "pip":    dict(outfit="Male_Peasant", alt=False, hair="messy", eyes="big", brows="soft", mouth="open", child=True),
    "smith":  dict(outfit="Male_Peasant", alt=True, hair="short", beard="full", hat="cap", eyes="narrow", brows="thick", mouth="flat", nose=True),
    "brann":  dict(outfit="Male_Ranger", alt=True, hair="bald", beard="full", hat="cap", eyes="sleepy", brows="thick", mouth="flat", nose=True),
    "selene": dict(outfit="Female_Ranger", alt=True, hair="long", hat="band", eyes="round", brows="soft", mouth="smile", lashes=True),
    "morwen": dict(outfit="Female_Ranger", alt=True, hair="long", hat="witch", eyes="narrow", brows="sharp", mouth="flat", lashes=True),
    "mira":   dict(outfit="Female_Peasant", alt=True, hair="long", eyes="round", brows="soft", mouth="smile", lashes=True),
    "bryn":   dict(outfit="Male_Peasant", alt=False, hair="short", hat="cap", eyes="round", brows="soft", mouth="smile", nose=True),
    "fen":    dict(outfit="Male_Peasant", alt=True, hair="bald", beard="full", hat="soft", eyes="sleepy", brows="soft", mouth="flat", nose=True),
    "guard1": dict(knight="steel"),  # the Solus knight, darker steel and castle-blue cloth (owner's pick of three)
    "guard2": dict(knight="steel"),
    "tam":    dict(outfit="Male_Peasant", alt=False, hair="messy", eyes="big", brows="soft", mouth="grin", child=True),
    "lia":    dict(outfit="Female_Peasant", alt=False, hair="pigtails", hat="band", eyes="big", brows="soft", mouth="smile", child=True, lashes=True),
    "hob":    dict(outfit="Male_Peasant", alt=False, hair="short", beard="full", hat="straw", eyes="round", brows="thick", mouth="grin", nose=True),
}


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


_mats = {}
def mat(name, hexcol, rough=0.8):
    key = (name, hexcol)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*srgb(hexcol), 1)
    b.inputs["Roughness"].default_value = rough
    _mats[key] = m
    return m


def obj_from_bm(name, bm, material, parent):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.data.materials.append(material)
    for p in o.data.polygons:
        p.use_smooth = True
    o.parent = parent
    return o


def sphere(name, size, at, material, parent, segs=24, rings=12):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(at), verts=bm.verts)
    return obj_from_bm(name, bm, material, parent)


def shell(name, radius, keep, material, parent, thick=0.012, squash=(1.0, 0.96, 1.0), centre=None):
    """A part of a sphere around the head (hair, beard, hats): the vertices where keep(n) is true for the
    unit direction n from the head's centre, given a little thickness."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=24, radius=radius)
    gone = [v for v in bm.verts if not keep(v.co.normalized())]
    bmesh.ops.delete(bm, geom=gone, context="VERTS")
    for v in bm.verts:
        v.co = Vector((v.co.x * squash[0], v.co.y * squash[1], v.co.z * squash[2]))
    bm.normal_update()
    # thickness: a second skin pushed inward, joined at the rim
    ret = bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=thick)
    c = centre or Vector((0, 0, 0))
    bmesh.ops.translate(bm, vec=c, verts=bm.verts)
    return obj_from_bm(name, bm, material, parent)


def lerp(a, b, t):
    return a + (b - a) * max(0.0, min(1.0, t))


def hair_cut(n, fringe, side, back):
    """True above the hairline: `fringe` (front), `side` and `back` are heights (n.z) of the cut."""
    if n.y < 0:
        cut = lerp(side, fringe, (-n.y) ** 0.7)
        if abs(n.x) < 0.35 and n.y < -0.6:  # a little dip in the middle of the fringe
            cut -= 0.06
    else:
        cut = lerp(side, back, n.y ** 0.8)
    return n.z > cut


def surface(head, x, z, lift=0.004):
    """The point on the head's front at (x, z) (head coordinates), its normal, lifted off the skin."""
    ok, loc, nor, _ = head.ray_cast(Vector((x, -1.0, z)), Vector((0, 1, 0)))
    if not ok:
        return Vector((x, -R, z)), Vector((0, -1, 0))
    return loc + nor * lift, nor


def decal(name, size, at, nor, material, parent, segs=16):
    """A flat oval on the skin (eyes, highlights), turned to face along the normal."""
    o = sphere(name, (size[0], 0.004, size[1]), (0, 0, 0), material, parent, segs, 8)
    o.matrix_parent_inverse = Matrix.Identity(4)
    rot = Vector((0, -1, 0)).rotation_difference(nor).to_matrix().to_4x4()
    o.matrix_basis = Matrix.Translation(at) @ rot
    return o


def build_head(name, look, pal):
    """The head with its origin at the bottom of the chin, facing -y."""
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    skin = mat("Skin_" + name, pal.get("skin", "#f1c27d"))
    hairc = pal.get("hair", "#3b2a1e")
    hair = mat("Hair_" + name, hairc, 0.6)
    dark = mat("Eye", "#231c26", 0.3)
    white = mat("Shine", "#ffffff", 0.2)
    cz = R * 0.98
    # the head: a ball, a little narrower at the jaw
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=18, radius=R)
    jaw = 0.9 if not look.get("child") else 0.95
    for v in bm.verts:
        if v.co.z < 0:
            t = -v.co.z / R
            v.co.x *= lerp(1.0, jaw, t)
            v.co.y *= lerp(0.96, 0.9, t)
        else:
            v.co.y *= 0.96
    bmesh.ops.translate(bm, vec=Vector((0, 0, cz)), verts=bm.verts)
    head = obj_from_bm(name + "_Head", bm, skin, root)
    bpy.context.view_layer.update()
    # ears
    for sx in (-1, 1):
        sphere(name + "_Ear", (0.022, 0.04, 0.05), (sx * R * 0.93, 0.01, cz - 0.01), skin, root, 12, 8)
    # eyes: dark ovals with two highlights
    es = {"round": (0.026, 0.034), "big": (0.031, 0.04), "narrow": (0.028, 0.016), "sleepy": (0.026, 0.012)}[look.get("eyes", "round")]
    ex, ez = 0.052, cz - 0.012
    for sx in (-1, 1):
        p, nor = surface(head, sx * ex, ez)
        decal(name + "_Eye", es, p, nor, dark, root)
        if es[1] > 0.02:
            p2, n2 = surface(head, sx * ex + 0.009, ez + es[1] * 0.35, 0.007)
            decal(name + "_ShineA", (0.009, 0.009), p2, n2, white, root, 10)
            p3, n3 = surface(head, sx * ex - 0.008, ez - es[1] * 0.4, 0.007)
            decal(name + "_ShineB", (0.005, 0.005), p3, n3, white, root, 8)
        else:
            p2, n2 = surface(head, sx * ex + 0.01, ez + 0.002, 0.007)
            decal(name + "_ShineA", (0.006, 0.006), p2, n2, white, root, 8)
        if look.get("lashes"):
            p4, n4 = surface(head, sx * (ex + es[0] * 0.95), ez + es[1] * 0.55, 0.006)
            o = decal(name + "_Lash", (0.012, 0.004), p4, n4, dark, root, 8)
            o.matrix_basis = o.matrix_basis @ Matrix.Rotation(math.radians(-25 * sx), 4, "Y")
    # brows
    bcol = mat("Brow_" + name, pal.get("beard", hairc) if look.get("hair") == "bald" else hairc, 0.6)
    bsz = {"soft": (0.026, 0.006), "thick": (0.03, 0.011), "sharp": (0.028, 0.008)}[look.get("brows", "soft")]
    tilt = {"soft": 8, "thick": 0, "sharp": -16}[look.get("brows", "soft")]
    for sx in (-1, 1):
        p, nor = surface(head, sx * ex, ez + 0.045, 0.006)
        o = decal(name + "_Brow", bsz, p, nor, bcol, root, 10)
        o.matrix_basis = o.matrix_basis @ Matrix.Rotation(math.radians(tilt * sx), 4, "Y")
    # nose: a small bump for the grown-ups
    if look.get("nose"):
        p, nor = surface(head, 0, cz - 0.045, 0.0)
        sphere(name + "_Nose", (0.014, 0.012, 0.012), p, skin, root, 10, 6)
    # mouth
    mz = cz - 0.075
    mouth = mat("Mouth", "#7a2f3a", 0.5)
    kind = look.get("mouth", "smile")
    if kind in ("smile", "grin"):
        w = 0.022 if kind == "smile" else 0.03
        bm = bmesh.new()
        bmesh.ops.create_circle(bm, segments=20, radius=w)
        # keep the lower half of the ring: a smile
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > -w * 0.15], context="VERTS")
        pts = sorted((v.co.copy() for v in bm.verts), key=lambda c: c.x)
        bm.free()
        for i, c in enumerate(pts):
            x, z = c.x, mz + c.y * 0.55 + w * 0.3
            p, nor = surface(head, x, z, 0.004)
            sphere(name + "_Mouth", (0.0045, 0.003, 0.0045 if kind == "smile" else 0.006), p, mouth, root, 8, 4)
    elif kind == "open":
        p, nor = surface(head, 0, mz, 0.003)
        decal(name + "_Mouth", (0.016, 0.014), p, nor, mouth, root, 12)
    else:
        p, nor = surface(head, 0, mz, 0.004)
        decal(name + "_Mouth", (0.018, 0.004), p, nor, mouth, root, 10)
    C = Vector((0, 0, cz))
    style = look.get("hair", "short")
    hat = look.get("hat")
    # hair
    if style == "short":
        shell(name + "_Hair", R * 1.07, lambda n: hair_cut(n, 0.45, 0.05, -0.35), hair, root, centre=C)
    elif style == "messy":
        shell(name + "_Hair", R * 1.08, lambda n: hair_cut(n, 0.38, 0.0, -0.4), hair, root, centre=C)
        for a in range(5):
            ang = math.radians(-60 + a * 30)
            sphere(name + "_Tuft", (0.035, 0.03, 0.03), C + Vector((math.sin(ang) * R * 0.8, -math.cos(ang) * R * 0.55, R * 0.72)), hair, root, 12, 8)
    elif style == "bald":
        shell(name + "_Hair", R * 1.05, lambda n: n.z < 0.3 and n.z > -0.35 and n.y > -0.2, mat("Hair_" + name, hairc, 0.6), root, centre=C)
    elif style in ("long", "bun", "ponytail", "pigtails"):
        shell(name + "_Hair", R * 1.08, lambda n: hair_cut(n, 0.42, -0.1 if style == "long" else 0.05, -0.45), hair, root, centre=C)
        if style == "long":  # the hair falls to the shoulders at the back and the sides
            sphere(name + "_HairBack", (R * 1.0, R * 0.55, R * 0.95), C + Vector((0, R * 0.45, -R * 0.75)), hair, root)
            for sx in (-1, 1):
                sphere(name + "_Lock", (R * 0.3, R * 0.35, R * 0.75), C + Vector((sx * R * 0.85, R * 0.05, -R * 0.55)), hair, root)
        elif style == "bun":
            sphere(name + "_Bun", (R * 0.42, R * 0.42, R * 0.42), C + Vector((0, R * 0.55, R * 0.8)), hair, root)
        elif style == "ponytail":
            sphere(name + "_Tail", (R * 0.3, R * 0.3, R * 0.3), C + Vector((0, R * 1.0, R * 0.35)), hair, root)
            sphere(name + "_Tail2", (R * 0.25, R * 0.3, R * 0.6), C + Vector((0, R * 1.2, -R * 0.35)), hair, root)
        else:  # two pigtails
            for sx in (-1, 1):
                o = sphere(name + "_Pig", (R * 0.26, R * 0.26, R * 0.55), C + Vector((sx * R * 1.0, R * 0.45, -R * 0.55)), hair, root)
                o.rotation_euler = (0, math.radians(-25 * sx), 0)
    if style in ("short", "long", "bun", "ponytail", "pigtails") and hat not in ("helmet", "cap"):
        # a fringe: soft locks along the front of the hairline, swept a little to one side
        for i, ax in enumerate((-0.75, -0.4, -0.05, 0.3)):
            n = Vector((ax * 0.55, -0.72, 0.42 - 0.05 * abs(ax))).normalized()
            o = sphere(name + "_Fringe", (R * 0.3, R * 0.16, R * 0.24), C + n * R * 1.03, hair, root, 12, 8)
            o.rotation_euler = (math.radians(-20), math.radians(-25 + i * 8), math.radians(ax * 30))
    # beard
    beard = look.get("beard")
    bc = mat("Beard_" + name, pal.get("beard", hairc), 0.7)
    if beard in ("full", "long"):
        def keep_beard(n):
            if n.y > 0.15 or n.z > -0.28:
                return False
            if abs(n.x) < 0.28 and -0.62 < n.z < -0.4 and n.y < -0.5:  # leave the mouth
                return False
            return True
        shell(name + "_Beard", R * 1.07, keep_beard, bc, root, thick=0.03, centre=C)
        # a round chin of beard, for volume
        sphere(name + "_BeardChin", (R * 0.55, R * 0.4, R * 0.42), C + Vector((0, -R * 0.55, -R * 0.82)), bc, root)
        if beard == "long":
            sphere(name + "_BeardLong", (R * 0.6, R * 0.35, R * 0.75), C + Vector((0, -R * 0.55, -R * 1.2)), bc, root)
    if beard in ("moustache", "full", "long"):
        for sx in (-1, 1):
            p, nor = surface(head, sx * 0.018, mz + 0.017, 0.006)
            o = sphere(name + "_Tache", (0.02, 0.009, 0.009), p, bc, root, 10, 6)
            o.rotation_euler = (0, math.radians(18 * sx), 0)
    # headwear
    if hat:
        hc = pal.get("hat", pal.get("cap", pal.get("band", "#6b4a2f")))
        hm = mat("Hat_" + name, hc, 0.7)
        if hat == "cap":
            shell(name + "_Cap", R * 1.12, lambda n: n.z > 0.3, hm, root, thick=0.015, centre=C)
            sphere(name + "_Brim", (R * 0.75, R * 0.55, 0.012), C + Vector((0, -R * 0.75, R * 0.33)), hm, root)
        elif hat == "helmet":
            shell(name + "_Helmet", R * 1.14, lambda n: n.z > 0.15, mat("Steel", hc, 0.35), root, thick=0.02, centre=C)
            sphere(name + "_Rim", (R * 1.16, R * 1.12, 0.018), C + Vector((0, 0, R * 0.17)), mat("Steel", hc, 0.35), root)
        elif hat == "band":
            bm2 = bmesh.new()
            bmesh.ops.create_cone(bm2, cap_ends=False, segments=32, radius1=R * 1.1, radius2=R * 1.1, depth=0.03)
            bmesh.ops.rotate(bm2, cent=Vector(), matrix=Matrix.Rotation(math.radians(-14), 3, "X"), verts=bm2.verts)
            bmesh.ops.translate(bm2, vec=C + Vector((0, 0, R * 0.45)), verts=bm2.verts)
            obj_from_bm(name + "_Band", bm2, mat("Band_" + name, pal.get("band", hc), 0.6), root)
        elif hat in ("soft", "straw", "witch"):
            brim = {"soft": 1.35, "straw": 1.8, "witch": 1.75}[hat]
            sphere(name + "_HatBrim", (R * brim, R * brim, 0.014), C + Vector((0, 0, R * 0.5)), hm, root, 32, 6)
            if hat == "witch":
                bm2 = bmesh.new()
                bmesh.ops.create_cone(bm2, cap_ends=True, segments=24, radius1=R * 0.95, radius2=0.01, depth=R * 2.4)
                bmesh.ops.rotate(bm2, cent=Vector(), matrix=Matrix.Rotation(math.radians(-12), 3, "X"), verts=bm2.verts)
                bmesh.ops.translate(bm2, vec=C + Vector((0, R * 0.15, R * 1.65)), verts=bm2.verts)
                obj_from_bm(name + "_HatTop", bm2, hm, root)
            else:
                shell(name + "_HatTop", R * 1.1, lambda n: n.z > 0.42, hm, root, thick=0.015,
                      squash=(1.0, 1.0, 1.35 if hat == "soft" else 1.0), centre=C)
    return root


def base_tex(m):
    """The image node with a material's colour picture (the pack mixes it with a vertex colour first)."""
    if not m or not m.node_tree:
        return None
    return next((n for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image
                 and ("BaseColor" in n.image.name or "Base_Color" in n.image.name or n.image.name.startswith("T_Skin"))), None)


_tinted = {}
def tint_skin(objs, skin_hex):
    """The pack's hands and arms (MI_Regular_*): their picture multiplied toward the villager's skin colour
    (a new picture per skin colour, so it exports to glTF as a plain colour picture)."""
    import numpy as np
    want = [int(skin_hex.lstrip("#")[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    for o in objs:
        if o.type != "MESH":
            continue
        for i, m in enumerate(o.data.materials):
            if not m or not m.name.startswith("MI_Regular"):
                continue
            m2 = m.copy()
            o.data.materials[i] = m2
            tex = base_tex(m2)
            if tex is None:
                continue
            src = tex.image
            key = (src.name, skin_hex)
            if key not in _tinted:
                w, h = src.size
                px = np.empty(w * h * 4, dtype=np.float32)
                src.pixels.foreach_get(px)
                px = px.reshape(h, w, 4)
                solid = px[..., 3] > 0.5
                avg = px[solid][:, :3].mean(axis=0) if solid.any() else np.array([0.62, 0.36, 0.25])
                px[..., :3] = np.clip(px[..., :3] * (np.array(want) / np.maximum(avg, 1e-3)), 0, 1)
                img = bpy.data.images.new("T_Skin_%s_%s" % (skin_hex.lstrip("#"), src.name.split(".")[0]), w, h, alpha=True)
                img.pixels.foreach_set(px.ravel())
                img.pack()
                _tinted[key] = img
            tex.image = _tinted[key]


_knight_tex = {}
def knight_texture(img, kind):
    """The suit's colour picture: as it is ("silver"), or its dark navy cloth (dark pixels a little bluer
    than grey) turned to the castle's blue ("blue"), keeping each pixel's light and shade."""
    import numpy as np
    if kind not in ("blue", "steel"):
        return img
    if kind in _knight_tex:
        return _knight_tex[kind]
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    rgb = px[:, :3]
    lum = rgb.mean(axis=1)  # (the picture's stored sRGB values)
    cloth = (lum > 0.02) & (lum < 0.3) & (rgb[:, 2] > rgb[:, 0] + 0.03)
    want = np.array([int(KNIGHT_CLOTH[i:i + 2], 16) / 255 for i in (1, 3, 5)], dtype=np.float32)
    ref = np.median(lum[cloth]) if cloth.any() else 0.03
    rgb[cloth] = np.clip(want[None, :] * (lum[cloth] / ref)[:, None], 0, 1)
    if kind == "steel":  # darker, cooler plate, so the white does not blow out in the game's light
        rgb[~cloth] = np.clip(rgb[~cloth] * np.array([0.68, 0.71, 0.76], dtype=np.float32), 0, 1)
    px[:, :3] = rgb
    out = bpy.data.images.new("T_Knight_%s_Base_Color" % kind, w, h, alpha=True)
    out.pixels.foreach_set(px.ravel())
    out.pack()
    _knight_tex[kind] = out
    return out


def build_knight(vid, look, x_off=0.0):
    """A castle guard: the Solus knight with chibi bones, a bigger helmet and lowered arms."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=KNIGHT)
    new = [o for o in bpy.data.objects if o not in before]
    for o in list(new):
        if o.type == "MESH" and o.name.startswith("Icosphere"):
            bpy.data.objects.remove(o)
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    if arm.animation_data:
        arm.animation_data.action = None
    for o in new:
        if o.type == "MESH":
            o.name = vid + "_Knight"  # (not thinned on export: it is already low-poly)
            for i, m in enumerate(o.data.materials):
                # a plain matte material with only the colour picture (the pack's is shiny metal)
                t = base_tex(m)
                m2 = bpy.data.materials.new("Knight_" + look["knight"])
                m2.use_nodes = True
                b = next(n for n in m2.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
                b.inputs["Roughness"].default_value = 0.7
                tx = m2.node_tree.nodes.new("ShaderNodeTexImage")
                tx.image = knight_texture(t.image, look["knight"])
                m2.node_tree.links.new(tx.outputs["Color"], b.inputs["Base Color"])
                o.data.materials[i] = m2
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    for bn, (th, ln) in KNIGHT_CHIBI.items():
        arm.data.bones[bn].inherit_scale = "NONE"
        arm.pose.bones[bn].scale = (th, ln, th)
    arm.data.bones["Rig_Head"].inherit_scale = "NONE"
    arm.pose.bones["Rig_Head"].scale = (KNIGHT_HEAD,) * 3
    bpy.context.view_layer.update()
    lowest = min((arm.matrix_world @ arm.pose.bones[b].tail).z for b in ("Rig_Lower_Leg_L", "Rig_Lower_Leg_R"))
    drop = lowest - (arm.matrix_world @ arm.data.bones["Rig_Lower_Leg_L"].tail_local).z
    for side, sgn in (("L", 1), ("R", -1)):
        pb = arm.pose.bones["Rig_Upper_Arm_" + side]
        hp = pb.head.copy()
        pb.matrix = Matrix.Translation(hp) @ Matrix.Rotation(math.radians(KNIGHT_ARMS * sgn), 4, "Y") @ Matrix.Translation(-hp) @ pb.matrix
        bpy.context.view_layer.update()
    root = bpy.data.objects.new("NPC_" + vid, None)
    bpy.context.scene.collection.objects.link(root)
    for o in [o for o in new if o.parent is None]:
        o.parent = root
        o.location.z -= drop
    root.location.x = x_off
    root["arm"] = arm.name
    root["bones"] = "knight"
    return root


def build_villager(vid, look, pal, x_off=0.0):
    if look.get("knight"):
        return build_knight(vid, look, x_off)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUTFITS, look["outfit"] + ".gltf"))
    new = [o for o in bpy.data.objects if o not in before]
    for o in list(new):
        if o.type == "MESH" and (o.name.startswith("Icosphere") or "Hood" in o.name):
            bpy.data.objects.remove(o)
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    # the second colour set of the outfit
    if look.get("alt"):
        kind = "Peasant" if "Peasant" in look["outfit"] else "Ranger"
        img = bpy.data.images.load(os.path.join(TEXTURES, ALT[kind]), check_existing=True)
        for o in new:
            if o.type != "MESH":
                continue
            for i, m in enumerate(o.data.materials):
                if m and m.name.startswith("MI_" + kind):
                    m2 = m.copy(); o.data.materials[i] = m2
                    for n in m2.node_tree.nodes:
                        if n.type == "TEX_IMAGE" and n.image and "BaseColor" in n.image.name:
                            n.image = img
    tint_skin(new, pal.get("skin", "#f1c27d"))
    # the hero's chibi proportions: each listed bone scaled on its own (not passed on to its children)
    for bn, (th, ln) in CHIBI.items():
        arm.data.bones[bn].inherit_scale = "NONE"
        arm.pose.bones[bn].scale = (th, ln, th)
    bpy.context.view_layer.update()
    # the feet on the ground again: the shortened legs lift nothing, the body comes down instead
    lowest = min((arm.matrix_world @ arm.pose.bones[b].tail).z for b in ("calf_l", "calf_r"))
    drop = lowest - (arm.matrix_world @ arm.data.bones["calf_l"].tail_local).z
    arm.pose.bones["root"].location = (0, 0, 0)
    # arms down by the sides
    for side, sgn in (("l", 1), ("r", -1)):
        pb = arm.pose.bones["upperarm_" + side]
        hp = pb.head.copy()  # the shoulder where it is now, after the chibi scaling
        pb.matrix = Matrix.Translation(hp) @ Matrix.Rotation(math.radians(72 * sgn), 4, "Y") @ Matrix.Translation(-hp) @ pb.matrix
        bpy.context.view_layer.update()
    neck = arm.pose.bones["Head"].head.copy()
    head = build_head(vid, look, pal)
    k = 0.72 if look.get("child") else 1.0
    hk = 0.85 if look.get("child") else 1.0
    # a neck under the head
    neck_o = sphere(vid + "_Neck", (0.045, 0.045, 0.07), (0, 0, 0), mat("Skin_" + vid, pal.get("skin", "#f1c27d")), None, 12, 8)
    neck_o.location = (neck.x, neck.y - 0.01, neck.z - 0.02)
    head.location = (neck.x, neck.y - 0.015, neck.z - 0.03)
    head.scale = (hk / k,) * 3
    for o in [o for o in new if o.parent is None] + [neck_o]:
        if o.parent is None:
            pass
    # everything under one root: scaled for children, moved along the sheet
    root = bpy.data.objects.new("NPC_" + vid, None)
    bpy.context.scene.collection.objects.link(root)
    for o in [o for o in new if o.parent is None] + [head, neck_o]:
        o.parent = root
        o.location.z -= drop
    root.scale = (k,) * 3
    root.location.x = x_off
    root["arm"] = arm.name
    return root


GAP = 0.62  # metres between villagers on the sheet


def render_sheet(path, roots, names):
    sc = bpy.context.scene
    n = len(roots)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = n * GAP + 0.4
    rot = Matrix.Rotation(math.radians(20), 4, "Z") @ Matrix.Rotation(math.radians(82), 4, "X")
    mid = Vector(((n - 1) * GAP / 2, 0, 0.62))
    cam.matrix_world = Matrix.Translation(mid) @ rot @ Matrix.Translation(Vector((0, 0, 12)))
    sc.camera = cam
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sc.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(40), math.radians(15), math.radians(-30))
    sun.data.energy = 3.5
    sc.world = bpy.data.worlds.new("W")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.45, 0.3, 1)
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE", "BLENDER_WORKBENCH"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            pass
    sc.render.resolution_x = int(220 * n)
    sc.render.resolution_y = int(sc.render.resolution_x * 1.45 / (n * GAP + 0.4))
    sc.render.film_transparent = False
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


# a walking step: thigh swing forward / back, the back knee bent, the arms swinging the other way (degrees
# around the body's side axis; negative swings forward, the villager faces -y)
STEPS = {
    "stand": {},
    "stepA": {"thigh_l": -26, "thigh_r": 20, "calf_r": 34, "upperarm_l": 16, "upperarm_r": -16},
    "stepB": {"thigh_r": -26, "thigh_l": 20, "calf_l": 34, "upperarm_r": 16, "upperarm_l": -16},
}
DECIMATE = 0.3  # the outfit meshes are thinned to this share of their triangles
TEX_PX = 256  # the villagers are about 45 px tall on the map: small pictures are plenty
KNIGHT_TEX_PX = 512  # the knight's one picture holds the whole suit with fine patterns: 256 turned them to noise
_ex_imgs, _ex_mats = {}, {}


def export_material(m, texdir):
    """A plain material for the export: the base colour (and its picture, made small), nothing else."""
    if m is None:
        return None
    if m.name in _ex_mats:
        return _ex_mats[m.name]
    tex = base_tex(m)
    img = tex.image if tex else None
    if img is None:
        _ex_mats[m.name] = m
        return m
    key = img.name
    if key not in _ex_imgs:
        import numpy as np
        tmp = img.copy()
        px_max = KNIGHT_TEX_PX if "Knight" in img.name else TEX_PX
        if max(tmp.size) > px_max:
            tmp.scale(px_max, px_max)
        w, h = tmp.size
        px = np.empty(w * h * 4, dtype=np.float32)
        tmp.pixels.foreach_get(px)
        bpy.data.images.remove(tmp)
        small = bpy.data.images.new("NPC" + img.name.split(".")[0].replace(" ", "_")[1:], w, h, alpha=True)
        small.pixels.foreach_set(px)
        small.filepath_raw = os.path.join(texdir, small.name + ".png")
        small.file_format = "PNG"
        small.save()
        _ex_imgs[key] = small
    nm = bpy.data.materials.new("V_" + _ex_imgs[key].name)
    nm.use_nodes = True
    nb = next(n for n in nm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    nb.inputs["Roughness"].default_value = 0.9
    tx = nm.node_tree.nodes.new("ShaderNodeTexImage")
    tx.image = _ex_imgs[key]
    nm.node_tree.links.new(tx.outputs["Color"], nb.inputs["Base Color"])
    _ex_mats[m.name] = nm
    return nm


def export_villager(vid, root, out_dir):
    arm = bpy.data.objects[root["arm"]]
    texdir = os.path.join(out_dir, "tex")
    os.makedirs(texdir, exist_ok=True)
    base = {pb.name: pb.matrix_basis.copy() for pb in arm.pose.bones}
    parts = [o for o in root.children_recursive if o.type == "MESH"]
    for frame, swing in STEPS.items():
        for pb in arm.pose.bones:
            pb.matrix_basis = base[pb.name]
        bpy.context.view_layer.update()
        for bn, deg in swing.items():  # parents first: the dict lists thighs and arms before calves
            pb = arm.pose.bones[KNIGHT_BONES[bn] if root.get("bones") == "knight" else bn]
            hp = pb.head.copy()
            pb.matrix = Matrix.Translation(hp) @ Matrix.Rotation(math.radians(deg), 4, "X") @ Matrix.Translation(-hp) @ pb.matrix
            bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        copies = []
        for o in parts:
            me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=False, depsgraph=dg)
            me.transform(o.matrix_world)
            for i, m in enumerate(me.materials):
                me.materials[i] = export_material(m, texdir)
            c = bpy.data.objects.new("tmp", me)
            bpy.context.scene.collection.objects.link(c)
            if not o.name.startswith(vid) and len(me.polygons) > 600:  # the pack's clothes are dense: at map size a third is plenty
                d = c.modifiers.new("dec", "DECIMATE")
                d.ratio = DECIMATE
                bpy.context.view_layer.objects.active = c
                bpy.ops.object.modifier_apply(modifier="dec")
            copies.append(c)
        bpy.ops.object.select_all(action="DESELECT")
        for c in copies:
            c.select_set(True)
        bpy.context.view_layer.objects.active = copies[0]
        bpy.ops.object.join()
        one = bpy.context.view_layer.objects.active
        one.name = "%s_%s" % (vid, frame)
        # the lowest point on the ground, the feet's middle at the origin
        zs = [v.co.z for v in one.data.vertices]
        one.data.transform(Matrix.Translation((-root.location.x, 0, -min(zs))))
        print("  %s: %d triangles, %.2f m tall" % (one.name, sum(len(p.vertices) - 2 for p in one.data.polygons), max(zs) - min(zs)))
        bpy.ops.object.select_all(action="DESELECT")
        one.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, one.name + ".gltf"), export_format="GLTF_SEPARATE",
                                  export_texture_dir="tex", use_selection=True, export_skins=False,
                                  export_animations=False, export_morph=False, export_cameras=False, export_lights=False,
                                  export_vertex_color="NONE")
        bpy.data.objects.remove(one)
    for pb in arm.pose.bones:
        pb.matrix_basis = base[pb.name]


bpy.ops.wm.read_homefile(use_empty=True)
world = json.load(open(WORLD, encoding="utf-8"))
pals = {n["id"]: n.get("pal", {}) for n in world["npcs"]}
order = [v for v in LOOKS if not ONLY or v in ONLY]
roots = []
for i, vid in enumerate(order):
    roots.append(build_villager(vid, LOOKS[vid], pals.get(vid, {}), i * GAP))
    if EXPORT:
        export_villager(vid, roots[-1], OUT)
if SHEET:
    render_sheet(SHEET, roots, order)
    bpy.ops.wm.save_as_mainfile(filepath=SHEET.replace(".png", ".blend"))
print("built", len(roots))
