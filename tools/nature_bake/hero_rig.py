"""Give a hero model (models/hero_*.blend) a skeleton and animations from Quaternius's Universal
Animation Library (CC0; the two downloads `Universal Animation Library[Standard]/` and
`Universal Animation Library 2[Standard]/` in the repo root, in .gitignore).

The hero files are rigid parts under empties (HeadPivot, LegPivotL/R, TailPivot). This script:
  1. builds an armature with the library's bone names (pelvis, spine_01..03, neck_01, Head,
     clavicle/upperarm/lowerarm/hand, thigh/calf/foot/ball), its joints placed on the hero's own
     chibi body (JOINTS, per hero), each bone's roll taken from the library's mannequin turned the
     shortest way onto the hero's bone, so a bone means the same thing on both;
  2. skins the parts: rigid parts to one bone (RIGID, or the nearest bone), the soft ones
     (sleeves, tunic, trousers, boots) by distance to the bones of their own side (SOFT);
  3. retargets each clip in CLIPS: every frame each hero bone takes the mannequin bone's absolute
     direction (world rotation), the hips also its movement, scaled to the hero's height; the
     fingers are left out (the hero wears mittens);
  4. exports godot/models/<out>.glb with the clips as glTF animations (Godot's AnimationPlayer).

Run (Blender 4.2+ or the bpy module):
  blender -b -P tools/nature_bake/hero_rig.py -- warrior [--sheet out.png]
  python tools/nature_bake/hero_rig.py -- warrior [--sheet out.png]
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
HERO = args[0] if args else "warrior"
SHEET = args[args.index("--sheet") + 1] if "--sheet" in args else ""
PREVIEW = args[args.index("--preview") + 1].split(",") if "--preview" in args else []  # library clips for the sheet
UAL = [os.path.join(ROOT, "Universal Animation Library[Standard]", "Unreal-Godot", "UAL1_Standard.glb"),
       os.path.join(ROOT, "Universal Animation Library 2[Standard]", "Unreal-Godot", "UAL2_Standard.glb")]
# KayKit Character Animations (CC0, Kay Lousberg; `KayKit_Character_Animations_1.1/` in the repo root, in
# .gitignore): its clips are named "kk:<clip>" here. Its rig has fewer bones; ours -> its (None: the
# bone keeps its rest turn against its parent).
KAYKIT_DIR = os.path.join(ROOT, "KayKit_Character_Animations_1.1", "Animations", "gltf", "Rig_Medium")
KAYKIT = [os.path.join(KAYKIT_DIR, "Rig_Medium_%s.glb" % n) for n in
          ("CombatMelee", "CombatRanged", "General", "MovementAdvanced", "MovementBasic", "Simulation", "Special", "Tools")]
KK_BONES = {"pelvis": "hips", "spine_01": "spine", "spine_03": "chest", "Head": "head"}
for _s in ("l", "r"):
    KK_BONES.update({"upperarm_" + _s: "upperarm." + _s, "lowerarm_" + _s: "lowerarm." + _s, "hand_" + _s: "hand." + _s,
                     "thigh_" + _s: "upperleg." + _s, "calf_" + _s: "lowerleg." + _s, "foot_" + _s: "foot." + _s,
                     "ball_" + _s: "toes." + _s})

# The clips the game uses, as (name in the game, clip in the library, damping). Loops end in
# "_Loop". Damping: bone -> share of the clip's turn kept (a jog twists and leans the upper body
# far more than looks right on a chibi with a big head).
CALM_TORSO = {"pelvis": 0.2, "spine_01": 0.25, "spine_02": 0.25, "spine_03": 0.25, "neck_01": 0.2, "Head": 0.2}
CALM_HEAD = {"neck_01": 0.4, "Head": 0.4}  # every clip: the big chibi head would look at its feet
MAP_CLIPS = [  # the map (every hero); "+" chains library clips one after another
    ("Idle_Loop", "Idle_Loop", {}),
    ("Walk_Loop", "Walk_Formal_Loop", {}),  # owner, 2026-12-16: try the formal walk (was Walk_Loop)
    ("Run_Loop", "Sprint_Loop", CALM_TORSO),  # owner, 2026-12-16: try the sprint (was Jog_Fwd_Loop)
    ("Talk_Loop", "Idle_Talking_Loop", {}),  # while a conversation is open
    ("Open", "Chest_Open", {}),  # opening a chest
    ("PickUp", "PickUp_Table", {}),  # picking up a gem or a material
    ("Pray", "Fixing_Kneeling", {}),  # kneeling at a shrine
]
# Battles, per hero: Battle_Idle loops; the others play once. "kk:" clips are KayKit's (hands that hold
# a weapon are turned so the source's weapon direction lands on the hero's, see _prepare). Options:
# mirror (the arms swap sides), free (no HOLD on the Mage's staff arm), move (share of the hips' travel).
BOOK_HOLD = {"upperarm_r": 0.12, "lowerarm_r": 0.12, "hand_r": 0.08}  # share of the clip's turn kept
BATTLE_CLIPS = {
    "warrior": [("Battle_Idle_Loop", "Sword_Idle", {}),
                ("Attack", "kk:Melee_1H_Attack_Chop", {}),  # a one-handed overhead chop
                ("Skill", "kk:Melee_Block", {}),  # Guard: the sword across in front
                ("Cheer", "kk:Cheering", {"mirror": 1}),  # Battle Cry: the free left fist in the air
                ("Throw", "kk:Throw", {"mirror": 1}),  # a binding stone, thrown with the free hand
                ("UseItem", "kk:Use_Item", {"mirror": 1})],  # drinking a potion
    # the library casts with the left hand, the Mage's staff hand: mirrored, he casts with the book
    # his battle stance: the book stays open in front of his chest, as modelled (the clip held it up and out)
    "mage": [("Battle_Idle_Loop", "Spell_Simple_Idle_Loop", {"mirror": 1, "hold": BOOK_HOLD}),
             ("Attack", "kk:Ranged_Magic_Shoot", {"mirror": 1, "free": 1}),  # the staff thrust at the foe
             ("Skill", "kk:Ranged_Magic_Raise", {"mirror": 1, "free": 1}),  # the staff raised, then pointed
             ("Throw", "kk:Throw", {}), ("UseItem", "kk:Use_Item", {})],
    "healer": [("Battle_Idle_Loop", "Idle_Shield_Loop", {}),
               ("Attack", "kk:Melee_1H_Attack_Chop", {}),
               ("Skill", "kk:Ranged_Magic_Raise", {}),  # the mace raised in a blessing (Mend, Prayer...)
               ("Throw", "kk:Throw", {}), ("UseItem", "kk:Use_Item", {})],
}
SHARED_BATTLE = [("Hit", "Hit_Chest", {}), ("Death", "Death01", {}),
                 ("Dodge", "kk:Dodge_Backward", {"move": 0.3})]  # a hop back when the foe misses him
# The story, per hero: the villager wakes up in his bed (lying on his back, he sits up and stands;
# the game holds its first frame while he sleeps)
STORY_CLIPS = {"villager": [("WakeUp", "LayToIdle", {})]}
CLIPS = MAP_CLIPS + BATTLE_CLIPS.get(HERO, []) + SHARED_BATTLE + STORY_CLIPS.get(HERO, [])

# Joints in metres (Blender: the hero faces -Y, +X is his left). Shared by the three heroes (the
# same young man); ARMS per hero, because each holds his arms differently.
BODY = {
    "pelvis": ((0, 0, 0.44), (0, 0, 0.50)),
    "spine_01": ((0, 0, 0.50), (0, 0, 0.555)),
    "spine_02": ((0, 0, 0.555), (0, 0, 0.61)),
    "spine_03": ((0, 0, 0.61), (0, 0, 0.665)),
    "neck_01": ((0, 0, 0.665), (0, 0, 0.72)),
    "Head": ((0, 0, 0.72), (0, 0, 0.95)),
    "thigh_l": ((0.075, 0, 0.44), (0.075, 0, 0.25)),
    "calf_l": ((0.075, 0, 0.25), (0.075, 0.005, 0.075)),
    "foot_l": ((0.075, 0.005, 0.075), (0.075, -0.07, 0.02)),
    "ball_l": ((0.075, -0.07, 0.02), (0.075, -0.105, 0.02)),
}
ARMS = {  # shoulder, elbow, wrist, hand tip; "r" is the hero's right hand (-X). The three heroes
    # share the same sleeves and gloves (the right hand raised, the left one down).
    "r": [(-0.12, 0, 0.635), (-0.20, -0.03, 0.515), (-0.14, -0.15, 0.575), (-0.125, -0.19, 0.60)],
    "l": [(0.12, 0, 0.635), (0.195, 0, 0.52), (0.20, -0.05, 0.445), (0.20, -0.065, 0.40)],
}
PARENT = {"pelvis": "root", "spine_01": "pelvis", "spine_02": "spine_01", "spine_03": "spine_02",
          "neck_01": "spine_03", "Head": "neck_01", "clavicle_l": "spine_03", "upperarm_l": "clavicle_l",
          "lowerarm_l": "upperarm_l", "hand_l": "lowerarm_l", "clavicle_r": "spine_03",
          "upperarm_r": "clavicle_r", "lowerarm_r": "upperarm_r", "hand_r": "lowerarm_r",
          "thigh_l": "pelvis", "calf_l": "thigh_l", "foot_l": "calf_l", "ball_l": "foot_l",
          "thigh_r": "pelvis", "calf_r": "thigh_r", "foot_r": "calf_r", "ball_r": "foot_r"}
ORDER = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head",
         "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l", "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r",
         "thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r", "foot_r", "ball_r"]

# Parts that move with one bone, by name or name prefix ("_s" = the bone on the part's own side,
# by its centre's x); the head's parts go with "Head", anything else with the nearest bone.
RIGID = {
    "HM_Belt": "pelvis", "HM_Buckle": "pelvis", "HM_Pouch": "pelvis", "HM_Pot": "pelvis", "HM_Cork": "pelvis",
    "HW_Plate": "spine_03", "HW_Scarf": "spine_03", "HM_Neck": "neck_01", "HW_HalfCape": "spine_03",
    "HM_Cape": "spine_03", "HM_Clasp": "spine_03", "HM_Collar": "spine_03", "HH_Gorget": "spine_03",
    "HW_Pauldron": "upperarm_s", "HH_Pauldron": "upperarm_s",
    # what the hands hold: the Warrior's sword, the Mage's book and staff, the Healer's mace and shield
    "HW_Sword": "hand_r", "HW_Guard": "hand_r", "HW_GripW": "hand_r", "HW_Pommel": "hand_r",
    "HM_Book": "hand_r", "HM_Page": "hand_r",
    "HM_Staff": "hand_l", "HM_Band": "hand_l", "HM_Crystal": "hand_l",
    "HH_Mace": "hand_r", "HH_Holy": "hand_r",
    "HH_Shield": "hand_l", "HH_Cross": "hand_l",
}
# Soft parts: weighted by distance among these bones (_s = the vertex's own side).
SOFT = {
    "HM_Sleeves": ["clavicle_s", "upperarm_s", "lowerarm_s", "spine_03"],
    "HM_Gloves": ["lowerarm_s", "hand_s"],
    "HW_Tunic": ["pelvis", "spine_01", "spine_02", "spine_03", "thigh_l", "thigh_r"],
    "HM_Coat": ["pelvis", "spine_01", "spine_02", "spine_03", "thigh_l", "thigh_r"],
    "HH_Tabard": ["pelvis", "spine_01", "spine_02", "spine_03", "thigh_l", "thigh_r"],
    "HM_PantsL": ["pelvis", "thigh_s", "calf_s"], "HM_PantsR": ["pelvis", "thigh_s", "calf_s"],
    "HM_BootsL": ["calf_s", "foot_s", "ball_s"], "HM_BootsR": ["calf_s", "foot_s", "ball_s"],
}
SOFT_BIAS = {"thigh_l": 2.2, "thigh_r": 2.2}  # distances to these count more (the tunic follows the body more)


def mirror(p):
    return (-p[0], p[1], p[2])


def joints(hero):
    j = dict(BODY)
    for b in ("thigh", "calf", "foot", "ball"):
        h, t = BODY[b + "_l"]
        j[b + "_r"] = (mirror(h), mirror(t))
    for s in ("l", "r"):
        a = ARMS[s]
        j["clavicle_" + s] = ((0.02 * (1 if s == "l" else -1), 0, a[0][2]), a[0])
        j["upperarm_" + s] = (a[0], a[1])
        j["lowerarm_" + s] = (a[1], a[2])
        j["hand_" + s] = (a[2], a[3])
    return j


def set_action(ob, act):
    ad = ob.animation_data or ob.animation_data_create()
    ad.action = act
    if act and hasattr(ad, "action_slot") and len(act.slots):
        ad.action_slot = act.slots[0]


def _import_armature(paths, prefix):
    """Import the files; keep the first armature, return it and its clips by name (renamed prefix + name,
    so the hero's clips can take the library's names)."""
    acts, src = {}, None
    for path in paths:
        if not os.path.exists(path):
            continue
        before, before_a = set(bpy.data.objects), set(bpy.data.actions)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        if src is None:
            src = next((o for o in new if o.type == "ARMATURE"), None)
        for o in new:
            if o is not src:
                bpy.data.objects.remove(o, do_unlink=True)
        for a in [a for a in bpy.data.actions if a not in before_a]:
            acts[a.name] = a
            a.name = prefix + a.name
    if src:
        set_action(src, None)
        src.data.pose_position = "POSE"
    return src, acts


def load_library():
    """Both sources: the Universal Animation Library (clips by their own name) and KayKit ("kk:<name>").
    Returns {clip key: (source, action)}; a source is a dict: arm, map (our bone -> its bone), k (hips scale)."""
    ual, ual_acts = _import_armature(UAL, "UAL_")
    srcs = {"ual": {"arm": ual, "map": {n: n for n in ORDER}, "calm": True}}
    clips = {n: (srcs["ual"], a) for n, a in ual_acts.items()}
    kk, kk_acts = _import_armature(KAYKIT, "KK_")
    if kk:
        srcs["kk"] = {"arm": kk, "map": KK_BONES, "calm": False,
                      "slots": {"hand_l": "handslot.l", "hand_r": "handslot.r"}}
        clips.update({"kk:" + n: (srcs["kk"], a) for n, a in kk_acts.items()})
    return srcs, clips


def build_rig(hero, src):  # src: the UAL mannequin, whose rolls the bones take
    j = joints(hero)
    arm = bpy.data.armatures.new("HeroRig")
    rig = bpy.data.objects.new("HeroRig", arm)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    root = arm.edit_bones.new("root")
    root.head, root.tail = (0, 0, 0), (0, 0, 0.1)
    for name in ORDER:
        eb = arm.edit_bones.new(name)
        eb.head, eb.tail = Vector(j[name][0]), Vector(j[name][1])
        # the mannequin's bone turned the shortest way onto ours: its Z axis gives our roll
        sm = src.data.bones[name].matrix_local.to_3x3()
        d = (eb.tail - eb.head).normalized()
        rot = sm.col[1].rotation_difference(d).to_matrix()
        eb.align_roll(rot @ sm.col[2])
    for name in ORDER:
        eb = arm.edit_bones[name]
        eb.parent = arm.edit_bones[PARENT[name]]
        eb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length


def skin(rig, meshes):
    bones = {b.name: (rig.matrix_world @ b.head_local, rig.matrix_world @ b.tail_local) for b in rig.data.bones}
    for ob in meshes:
        # bake the old empties' transforms and the outline modifiers into the mesh
        mw = ob.matrix_world.copy()
        ob.parent = None
        ob.matrix_world = mw
        bpy.context.view_layer.objects.active = ob
        for o in bpy.context.selected_objects:
            o.select_set(False)
        ob.select_set(True)
        for m in list(ob.modifiers):
            try:
                bpy.ops.object.modifier_apply(modifier=m.name)
            except RuntimeError:
                ob.modifiers.remove(m)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        ob.vertex_groups.clear()
        verts = ob.data.vertices
        centre = sum((v.co for v in verts), Vector()) / max(1, len(verts))
        side = "l" if centre.x > 0 else "r"
        name = ob.name.split(".")[0]
        soft = SOFT.get(name)
        if soft is None:
            bone = RIGID.get(name) or next((b for k, b in RIGID.items() if name.startswith(k)), None)
            if bone and bone.endswith("_s"):
                bone = bone[:-1] + side
            if bone is None:
                if ob.get("head_part"):
                    bone = "Head"
                else:
                    bone = min(ORDER, key=lambda b: seg_dist(centre, *bones[b]))
            vg = ob.vertex_groups.new(name=bone)
            vg.add([v.index for v in verts], 1.0, "REPLACE")
        else:
            groups = {}
            for v in verts:
                s = "l" if v.co.x > 0 else "r"
                cands = [c.replace("_s", "_" + s) if c.endswith("_s") else c for c in soft]
                ds = sorted((seg_dist(v.co, *bones[c]) * SOFT_BIAS.get(c, 1.0), c) for c in cands)
                (d0, b0), (d1, b1) = ds[0], ds[1]
                w0, w1 = 1.0 / (d0 + 0.004) ** 3, 1.0 / (d1 + 0.004) ** 3
                for b, w in ((b0, w0 / (w0 + w1)), (b1, w1 / (w0 + w1))):
                    if b not in groups:
                        groups[b] = ob.vertex_groups.new(name=b)
                    groups[b].add([v.index], w, "REPLACE")
        ob.parent = rig
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = rig


# Arm bones kept close to the pose the hero was modelled in (share of the clip's turn kept), per hero:
# the Mage's long staff would swing like a pendulum with a walking arm.
HOLD = {"mage": {"upperarm_l": 0.3, "lowerarm_l": 0.3, "hand_l": 0.2}}
# ... looser on the map, so the staff arm walks with him (owner, 2026-12-16: "the arms are not moving
# like the animation")
HOLD_MAP = {"mage": {"upperarm_l": 0.6, "lowerarm_l": 0.5, "hand_l": 0.3}}
MIRROR = Matrix.Diagonal((-1.0, 1.0, 1.0))  # left <-> right
# The free arm held a little away from the body on the map (degrees, per hero and arm; the Mage's book
# arm too, which hung hidden inside his coat): the clips' arms
# hang close to a slim body, and on the chibi hero's thick tunic the Warrior's off hand swung hidden
# inside it (owner: "the off hand miss movement"). The whole arm is turned out round the body's
# front-back axis, so its swing shows beside the tunic.
SPREAD = {"warrior": {"l": 20.0}, "villager": {"l": 20.0, "r": 20.0}, "mage": {"r": 20.0}}  # the villager holds nothing
# ... and its swing made wider while walking and running (how many times the clip's forward-back swing
# of the upper arm, about the arm's middle position SWING_MID radians behind straight down): on the
# short chibi arm with its bent elbow the clip's swing kept the hand by the belly, while the sword
# made the other arm's swing look big.
SWING = {"warrior": {"l": 1.0}, "villager": {"l": 1.0, "r": 1.0}, "mage": {"r": 1.0}}  # per arm: a share of the clip's own factor (SWING_CLIPS)
SWING_MID = 0.15
SWING_CLIPS = {"Walk_Loop": 1.9}  # the jog swings its arms far back already (more would lift them up behind)
SWING_MAX = 0.55  # radians at most added


def other_side(name):
    return name[:-2] + ("_r" if name.endswith("_l") else "_l") if name[-2:] in ("_l", "_r") else name

# The arms rest in a T-pose on the mannequin and hang down on the hero: they copy the mannequin's
# absolute directions (each hero bone's roll was set from the mannequin's, see build_rig).
ARM_BONES = ("clavicle", "upperarm", "lowerarm", "hand")


def _frame(a, b):
    """An orthonormal frame with a first, b (made square to a) second."""
    a = a.normalized()
    b = (b - a * a.dot(b)).normalized()
    return Matrix((a, b, a.cross(b))).transposed()


WEAPON = {"warrior": {"hand_r": "HW_Sword"}, "healer": {"hand_r": "HH_Mace"}, "mage": {"hand_l": "HM_Crystal"}}
WEAPON_TIPS = {}  # hand bone -> the far end of the weapon it holds (filled in main)


def _prepare(S, tb, ual=None):
    """Per source: the hips scale and, per arm bone, the turn R from its rest onto ours. For the UAL
    mannequin R is the shortest turn (build_rig took the rolls from it). Another source's arm bones are
    first turned the shortest way onto the mannequin's (both rest in a T-pose, palms down), then by the
    mannequin's R, so a hand's twist means the same on both and the hero's weapon points the right way."""
    src, sb, m = S["arm"], S["arm"].data.bones, S["map"]
    sw = src.matrix_world.to_3x3()
    S["k"] = tb["pelvis"].head_local.z / sb[m["pelvis"]].head_local.z  # the hero's hips are this much lower
    S["R"] = {}
    for name in ORDER:
        if name.startswith(ARM_BONES) and m.get(name):
            sy = (sw @ sb[m[name]].matrix_local.to_3x3()).col[1]
            if ual is None:
                d = (tb[name].tail_local - tb[name].head_local).normalized()
                S["R"][name] = sy.rotation_difference(d).to_matrix()
            else:
                uw = ual["arm"].matrix_world.to_3x3() @ ual["arm"].data.bones[name].matrix_local.to_3x3()
                S["R"][name] = ual["R"][name] @ sy.rotation_difference(uw.col[1]).to_matrix()
    # a hand holding a weapon: its slot (the way the source's weapons point) turned onto the hero's
    # weapon, so a chop swings the blade, not the wrist
    for name, tip in WEAPON_TIPS.items():
        slot = S.get("slots", {}).get(name)
        if slot and name in S["R"]:
            a1 = (sw @ sb[slot].matrix_local.to_3x3()).col[1].normalized()
            a2 = (sw @ sb[m[name]].matrix_local.to_3x3()).col[1]
            b1 = (tip - tb[name].head_local).normalized()
            b2 = tb[name].matrix_local.to_3x3().col[1]
            S["R"][name] = _frame(b1, b2) @ _frame(a1, a2).transposed()


def _pose_frame(rig, S, tb, damp, holds, frame, mirror=False, spread=None, swing=None):
    """Key one frame on the rig from the source's current pose (mirrored: left and right swapped).
    Arms copy the source bone's absolute direction (turned by R, its rest onto ours: the mannequins rest
    in a T-pose, the hero's arms hang); the body and legs copy its turn from its rest."""
    src, sb, smap = S["arm"], S["arm"].data.bones, S["map"]
    sw = src.matrix_world.to_3x3()

    # mirrored, only the arms swap sides: the body keeps the clip's stance
    def srot(n, mir=False):  # the source bone's world rotation now, and at rest
        m = (sw @ src.pose.bones[n].matrix.to_3x3()).normalized()
        return MIRROR @ m @ MIRROR if mir else m

    def srest(n, mir=False):
        m = sw @ sb[n].matrix_local.to_3x3()
        return MIRROR @ m @ MIRROR if mir else m

    pose = {}  # armature-space pose matrices of the rig, filled parent first
    extra = {}  # side -> the extra forward-back turn of that arm (swing), found on its upper arm
    for name in ORDER:
        is_arm = name.startswith(ARM_BONES)
        mir = mirror and is_arm
        sn = smap.get(other_side(name) if mir else name)  # the source bone it follows
        rest = tb[name].matrix_local
        par = tb[name].parent
        base = rest if name == "pelvis" else pose[par.name] @ (par.matrix_local.inverted() @ rest)
        if sn is None:  # no such bone in the source: keep the rest turn against the parent
            pose[name] = base
            basis = Matrix.Identity(4)
        else:
            s = src.pose.bones[sn]
            rot = srot(sn, mir)
            if name in damp and not is_arm:  # keep only part of the bone's own turn against its parent's
                sp = s.parent
                prot = srot(sp.name) if sp else Matrix.Identity(3)
                prest = srest(sp.name) if sp else Matrix.Identity(3)
                own = (prot @ prest.inverted() @ srest(sn)).to_quaternion()
                rot = own.slerp(rot.to_quaternion(), damp[name]).to_matrix()
            if not is_arm:
                # body and legs: both models stand the same way at rest, so the hero's bone turns as much
                # as the source's turns from its rest (the mannequins' rest spines and legs are not quite
                # upright, so copying the direction would tilt the hero)
                rot = rot @ srest(sn).inverted() @ rest.to_3x3()
            else:
                rot = rot @ srest(sn, mir).inverted() @ S["R"][name].inverted() @ rest.to_3x3()
                if spread and name[-1] in spread and not name.startswith("clavicle"):
                    side = 1.0 if tb["upperarm_" + name[-1]].tail_local.x > 0 else -1.0
                    rot = Matrix.Rotation(math.radians(-side * spread[name[-1]]), 3, "Y") @ rot
                if swing and name[-1] in swing and name[-1] != "k" and not name.startswith("clavicle"):
                    if name.startswith("upperarm"):
                        d = rot.col[1]
                        k = swing[name[-1]] * swing["k"] - 1.0
                        extra[name[-1]] = max(-SWING_MAX, min(SWING_MAX, k * (math.atan2(d.y, -d.z) - SWING_MID)))
                    rot = Matrix.Rotation(extra.get(name[-1], 0.0), 3, "X") @ rot
            if name == "pelvis":
                moved = (src.matrix_world @ s.head) - (src.matrix_world @ sb[sn].head_local)
                head = rest.translation + moved * S["k"] * damp.get("move", 1.0)
            else:
                head = base.translation
            want = Matrix.Translation(head) @ rot.to_4x4()
            basis = base.inverted() @ want
            if name in holds:  # only part of the way from the modelled pose
                q = Quaternion().slerp(basis.to_quaternion(), holds[name])
                basis = Matrix.Translation(basis.translation) @ q.to_matrix().to_4x4()
                want = base @ basis
            pose[name] = want
        pb = rig.pose.bones[name]
        pb.rotation_quaternion = basis.to_quaternion()
        pb.keyframe_insert("rotation_quaternion", frame=frame)
        if name == "pelvis":
            pb.location = basis.translation
            pb.keyframe_insert("location", frame=frame)


def retarget(rig, srcs, acts):
    """One action per clip on the rig, from either source."""
    scene = bpy.context.scene
    tb = rig.data.bones
    _prepare(srcs["ual"], tb)
    for key, S in srcs.items():
        if key != "ual":
            _prepare(S, tb, srcs["ual"])
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
    made = []
    for game_name, clip, damp in CLIPS:
        holding = ((game_name, clip, damp) in MAP_CLIPS or HERO == "mage") and not damp.get("free")
        mirror = bool(damp.get("mirror"))
        spread = SPREAD.get(HERO) if (game_name, clip, damp) in MAP_CLIPS or os.environ.get("RIG_SPREAD") else None
        swing = SWING.get(HERO)
        k = SWING_CLIPS.get(game_name, float(os.environ.get("RIG_SWING", 0)))
        swing = {**swing, "k": k} if swing and k else None
        parts = [acts[p] for p in clip.split("+")]
        calm = CALM_HEAD if parts[0][0]["calm"] else {}
        on_map = (game_name, clip, damp) in MAP_CLIPS
        hold = (HOLD_MAP if on_map else HOLD).get(HERO, HOLD.get(HERO, {}))
        holds = {**(hold if holding else {}), **damp.get("hold", {})}
        damp = {**calm, **{b: v for b, v in damp.items() if b not in ("mirror", "free", "hold")}}  # "move": share of the hips' travel kept
        act = bpy.data.actions.new(game_name)
        act.use_fake_user = True
        set_action(rig, act)
        out_f = 0
        for S, sa in parts:
            set_action(S["arm"], sa)
            f0, f1 = int(sa.frame_range[0]), int(round(sa.frame_range[1]))
            for f in range(f0, f1 + 1):
                scene.frame_set(f)
                _pose_frame(rig, S, tb, damp, holds, out_f, mirror, spread, swing)
                out_f += 1
            set_action(S["arm"], None)
        # keep it for the exporter as its own NLA strip
        track = rig.animation_data.nla_tracks.new()
        track.name = game_name
        track.strips.new(game_name, 0, act)
        set_action(rig, None)
        made.append(act)
    return made


def render_sheet(rig, path, clips, cols=int(os.environ.get("RIG_COLS", 6)), low=bool(PREVIEW)):
    """Frames of each clip in a row (front three-quarter view), for the owner to look at."""
    import numpy as np
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_backface_culling = True  # the outline shells face inward
    scene.render.film_transparent = False
    scene.render.resolution_x = scene.render.resolution_y = 220
    for m in bpy.data.materials:  # the sheet shows each material's base colour
        bsdf = m.node_tree.nodes.get("Principled BSDF") if m.use_nodes and m.node_tree else None
        if bsdf:
            m.diffuse_color = bsdf.inputs["Base Color"].default_value
    cam = bpy.data.objects.new("SheetCam", bpy.data.cameras.new("SheetCam"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 1.3
    # the map's angle (30 degrees down), or a low three-quarter view from the front for battle clips
    cam.rotation_euler = (math.radians(80), 0, math.radians(-40)) if low else (math.radians(60), 0, math.radians(-45))
    if os.environ.get("RIG_CAMZ"):  # look from another side (degrees round the hero)
        cam.rotation_euler.z = math.radians(float(os.environ["RIG_CAMZ"]))
    cam.location = Vector((0, 0, 0.5)) + cam.rotation_euler.to_matrix() @ Vector((0, 0, 4))
    scene.camera = cam
    tiles = []
    for act in clips:
        set_action(rig, act)
        f1 = int(act.frame_range[1])
        row = []
        for i in range(cols):
            scene.frame_set(round(i * f1 / cols))
            scene.render.filepath = path + ".tmp.png"
            bpy.ops.render.render(write_still=True)
            img = bpy.data.images.load(scene.render.filepath, check_existing=False)
            a = np.array(img.pixels[:]).reshape(img.size[1], img.size[0], 4)
            bpy.data.images.remove(img)
            row.append(a)
        tiles.append(np.concatenate(row, axis=1))
    set_action(rig, None)
    sheet = np.concatenate(tiles[::-1], axis=0)
    out = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0], alpha=True)
    out.pixels = sheet.ravel()
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()
    os.remove(path + ".tmp.png")


def main():
    bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, "models", "hero_%s.blend" % HERO))
    hero_root = [o for o in bpy.data.objects if o.parent is None and o.type == "EMPTY" and o.name.startswith("Hero")][0]
    meshes = [o for o in hero_root.children_recursive if o.type == "MESH"]
    head = bpy.data.objects.get("HeadPivot")
    for o in head.children_recursive if head else []:
        o["head_part"] = True
    srcs, acts = load_library()
    rig = build_rig(HERO, srcs["ual"]["arm"])
    skin(rig, meshes)
    for hand, part in WEAPON.get(HERO, {}).items():
        head = rig.data.bones[hand].head_local
        pts = [v.co for o in meshes if o.name.startswith(part) for v in o.data.vertices]
        if pts:
            WEAPON_TIPS[hand] = max(pts, key=lambda p: (p - head).length)
    for o in list(hero_root.children_recursive) + [hero_root]:
        if o.type == "EMPTY":
            bpy.data.objects.remove(o, do_unlink=True)
    rig.name = "Hero" + HERO.capitalize()
    if PREVIEW:
        opts = {o: 1 for o in os.environ.get("RIG_OPTS", "").split(",") if o}  # e.g. mirror,free
        CLIPS[:] = [(c, c, dict(opts)) for c in PREVIEW]
    elif os.environ.get("RIG_BATTLE_SHEET"):  # just this hero's battle clips, for a look
        CLIPS[:] = BATTLE_CLIPS.get(HERO, []) + SHARED_BATTLE
        PREVIEW.append("battle")
    made = retarget(rig, srcs, acts)
    for S in srcs.values():
        bpy.data.objects.remove(S["arm"], do_unlink=True)
    if os.environ.get("RIG_DEBUG"):
        for act in made:
            set_action(rig, act)
            for f in (0, 5, 11, 16):
                bpy.context.scene.frame_set(f)
                out = []
                for n in ("pelvis", "spine_02", "Head", "thigh_l"):
                    pb = rig.pose.bones[n]
                    d = (pb.matrix.to_3x3() @ rig.data.bones[n].matrix_local.to_3x3().inverted()).to_euler()
                    out.append(n + " " + ",".join("%d" % math.degrees(x) for x in d))
                print("DBG", act.name, f, " | ".join(out))
    if os.environ.get("RIG_ARMS"):
        for act in made:
            set_action(rig, act)
            for f in range(0, int(act.frame_range[1]) + 1, 4):
                bpy.context.scene.frame_set(f)
                out = []
                for n in ("upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r"):
                    pb = rig.pose.bones[n]
                    d = (pb.tail - pb.head).normalized()
                    out.append("%s %+.2f %+.2f %+.2f" % (n, d.x, d.y, d.z))
                print("ARM", act.name, f, " | ".join(out))
    if SHEET:
        render_sheet(rig, SHEET, made)
        return
    for o in bpy.context.selected_objects:
        o.select_set(False)
    rig.select_set(True)
    for o in rig.children:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "godot", "models", "hero_%s.glb" % HERO),
                              export_format="GLB", use_selection=True, export_animation_mode="NLA_TRACKS",
                              export_apply=True, export_cameras=False, export_lights=False)


main()
