"""Make models/hero_villager.blend: the hero in plain villager clothes, before his blessing (the story's
opening, 2026-12-10, owner: "the hero has no class and wear villager cloths"). It starts from the
Warrior file (the same young man) and takes away the sword, the brass plate and shoulder plate, the
half-cape and the scarf; the tunic becomes a faded green homespun shirt, the trousers brown, and the
gloves bare hands. Then rig it like the others: python tools/nature_bake/hero_rig.py -- villager

Run (Blender 5.3 or the bpy 5.3 module): python3.13 tools/nature_bake/hero_villager.py
"""
import os

import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DROP = ("HW_Sword", "HW_Guard", "HW_GripW", "HW_Pommel", "HW_Plate", "HW_Pauldron", "HW_HalfCape", "HW_Scarf")
COLOURS = {  # material -> base colour (sRGB hex)
    "HM_Coat": "8a9468",      # faded green homespun shirt
    "HM_CoatDark": "6b7350",  # its darker hem and inside
    "HM_Pants": "6a5038",     # brown trousers
}


def srgb(h):
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1.0]


def set_colour(mat, hexc):
    bsdf = mat.node_tree.nodes.get("Principled BSDF") if mat.use_nodes else None
    if bsdf:
        bsdf.inputs["Base Color"].default_value = srgb(hexc)
    mat.diffuse_color = srgb(hexc)


bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, "models", "hero_warrior.blend"))
for o in list(bpy.data.objects):
    if o.name.startswith(DROP):
        bpy.data.objects.remove(o, do_unlink=True)
for name, hexc in COLOURS.items():
    m = bpy.data.materials.get(name)
    if m:
        set_colour(m, hexc)
# bare hands: the gloves get their own copy of the skin material
gloves = bpy.data.objects["HM_Gloves"]
skin = bpy.data.materials["HM_Skin"]
for i, m in enumerate(gloves.data.materials):
    if m and m.name == "HM_Leather":
        gloves.data.materials[i] = skin
root = bpy.data.objects["HeroWarrior"]
root.name = "HeroVillager"
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "models", "hero_villager.blend"))
print("saved hero_villager.blend")
