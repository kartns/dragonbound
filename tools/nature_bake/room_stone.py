# Stone back walls for rooms (owner: "make the walls stone like the outside"): the village kit's uneven
# stone (assets/village/T_UnevenBrick_BaseColor.png, the stone on the houses outside) cut into the shape
# of one tall back-wall tile, for both walls of a room:
#   row  the wall along row 0 (its face runs down-right, toward +x), lit like world.gd's shade 0.05
#   col  the wall along column 0 (its face runs down-left, toward +y), shade 0.2
# The stone repeats every REPEAT tiles along the wall, so a wall tile uses picture <n> = index % VARIANTS
# and the stones run on from tile to tile. Pictures are 2x (64 x 200) and drawn at 32 x 100 by world.gd.
# Run (system Python with Pillow):
#   python tools/nature_bake/room_stone.py
import os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "assets", "village", "T_UnevenBrick_BaseColor.png")
OUT = os.path.join(HERE, "..", "..", "godot", "art", "rooms")
WALL_H = 84  # world.gd ROOM_WALL_H
REPEAT = 1.5  # tiles along the wall per repeat of the stone picture
VARIANTS = 3  # REPEAT 1.5 -> offsets 0, 2/3, 1/3 of a repeat
SS = 2  # supersampling
SHADE = {"row": 0.95, "col": 0.8}
WARM = (1.0, 0.97, 0.92)

src = Image.open(SRC).convert("RGB")
sw, sh = src.size
spx = src.load()
px_per_repeat = 32.0 * REPEAT  # screen px across the wall per repeat (one tile spans 32 px across)
os.makedirs(OUT, exist_ok=True)
for side, shade in SHADE.items():
    for n in range(VARIANTS):
        w, h = 32 * SS, (WALL_H + 16) * SS
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        p = im.load()
        for iy in range(h):
            for ix in range(w):
                x, y = (ix + 0.5) / SS, (iy + 0.5) / SS
                along = x if side == "row" else 32.0 - x  # px along the wall from its start
                top = along / 2.0  # the face's top edge drops 1 px for every 2 px along the wall
                v = y - top
                if v < 0 or v > WALL_H:
                    continue
                u = (n / VARIANTS * REPEAT * 32.0 + along) / px_per_repeat
                sx = int(u * sw) % sw
                sy = int(v / px_per_repeat * sh) % sh
                r, g, b = spx[sx, sy]
                p[ix, iy] = (int(r * shade * WARM[0]), int(g * shade * WARM[1]), int(b * shade * WARM[2]), 255)
        im.save(os.path.join(OUT, "stone_%s_%d.png" % (side, n)))
print("wrote", OUT)
