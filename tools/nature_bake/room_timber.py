# Half-timbered back walls for rooms (owner: "make the inside to match" the outside, for Old Fen's
# bedroom, the upper floor of his TwoStorey house: plaster between wooden posts and beams over a band of
# grey brick). Made like room_stone.py: the village kit's pictures (assets/village/T_Plaster_BaseColor,
# T_Brick_BaseColor, and the light planks of the simplified T_WoodTrim_BaseColor written by
# houses_build.py) cut into the shape of one tall back-wall tile, for both walls of a room:
#   row  the wall along row 0 (its face runs down-right, toward +x), lit like world.gd's shade 0.05
#   col  the wall along column 0 (its face runs down-left, toward +y), shade 0.2
# A post stands on every tile edge (half of it on each tile), a beam runs along the top and a sill beam
# over the brick band at the bottom (STYLE "brick"); STYLE "plain" leaves out the brick (plaster down to
# the skirting). The plaster takes the room's wall colour (WALL, interiors.json "wall"). The brick and the
# plaster repeat every REPEAT tiles along the wall, so a wall tile uses picture <n> = index % VARIANTS.
# Pictures are 2x (64 x 200) and drawn at 32 x 100 by world.gd (_room_stone), as <name>_<side>_<n>.png:
# a room with "walls": "<name>" in interiors.json uses that set, so each plaster colour gets its own name.
# Run (system Python with Pillow and numpy):
#   python tools/nature_bake/room_timber.py [brick|plain] [<wall colour hex>] [<name>] [<out dir>]
# The rooms now:
#   python tools/nature_bake/room_timber.py brick "#d8cbb2" timber          (Old Fen's bedroom)
#   python tools/nature_bake/room_timber.py brick "#e1ecd6" timber_clinic   (Healer Nyra's clinic)
import os
import sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
VIL = os.path.join(HERE, "assets", "village")
args = [a for a in sys.argv[1:]]
STYLE = args[0] if len(args) > 0 else "brick"
WALL = args[1] if len(args) > 1 else "#d8cbb2"  # fen_up's "wall"
NAME = args[2] if len(args) > 2 else "timber"
OUT = args[3] if len(args) > 3 else os.path.join(HERE, "..", "..", "godot", "art", "rooms")
WALL_H = 84  # world.gd ROOM_WALL_H
REPEAT = 1.5  # tiles along the wall per repeat of the brick and plaster pictures
VARIANTS = 3
SS = 2
SHADE = {"row": 0.95, "col": 0.8}
WARM = np.array([1.0, 0.97, 0.92])
POST = 3.0  # half a post's width, screen px across the wall (a post is 6 px wide on the tile edge)
TOP = (0.0, 8.0)  # the top beam, px down from the top of the face
SILL = (52.0, 58.0)  # the sill beam over the brick band
PLAIN_FLOOR = 77.0  # "plain": the skirting world.gd draws starts here


def load(name):
    return np.asarray(Image.open(os.path.join(VIL, name)).convert("RGB")).astype(float) / 255.0


plaster = load("T_Plaster_BaseColor.png")
brick = load("T_Brick_BaseColor.png")
wood = load("T_WoodTrim_BaseColor.png")
h = wood.shape[0]
planks = wood[: int(h * 65 / 512)]  # one light plank (the beams outside)
# the plaster in the room's colour, its light and shade kept a little softer
want = np.array([int(WALL[i:i + 2], 16) for i in (1, 3, 5)]) / 255.0
lum = plaster.mean(-1, keepdims=True)
plaster = np.clip(want * (1 + (lum / lum.mean() - 1) * 0.7), 0, 1)


def sample(tex, u, v):
    th, tw = tex.shape[:2]
    return tex[int(v * th) % th, int(u * tw) % tw]


os.makedirs(OUT, exist_ok=True)
px_per_repeat = 32.0 * REPEAT
for side, shade in SHADE.items():
    for n in range(VARIANTS):
        w, hh = 32 * SS, (WALL_H + 16) * SS
        im = np.zeros((hh, w, 4))
        for iy in range(hh):
            for ix in range(w):
                x, y = (ix + 0.5) / SS, (iy + 0.5) / SS
                along = x if side == "row" else 32.0 - x
                v = y - along / 2.0
                if v < 0 or v > WALL_H:
                    continue
                u = (n / VARIANTS * REPEAT * 32.0 + along) / px_per_repeat
                edge = min(along, 32.0 - along)  # px from the nearer tile edge
                if edge < POST:  # a post: the plank's grain runs up it
                    across = (POST + edge) if along < 16 else (POST - edge)  # 0 .. 2 POST across the post
                    c = sample(planks, v / 40.0, across / (2 * POST) * 0.98)
                    if POST - edge < 0.6:
                        c = c * 0.7  # its dark edge against the plaster
                elif TOP[0] <= v < TOP[1] or SILL[0] <= v < SILL[1]:  # a beam
                    b0, b1 = TOP if v < TOP[1] else SILL
                    c = sample(planks, along / 40.0, (v - b0) / (b1 - b0) * 0.98)
                    if v - b0 < 0.6 or b1 - v < 0.6:
                        c = c * 0.7
                elif v >= SILL[1] and STYLE == "brick":
                    c = sample(brick, u, (v - SILL[1]) / px_per_repeat)
                else:
                    c = sample(plaster, u, v / px_per_repeat)
                im[iy, ix, :3] = np.clip(c * shade * WARM, 0, 1)
                im[iy, ix, 3] = 1.0
        Image.fromarray((im * 255).astype(np.uint8)).save(os.path.join(OUT, "%s_%s_%d.png" % (NAME, side, n)))
print("wrote", NAME, STYLE, WALL, OUT)
