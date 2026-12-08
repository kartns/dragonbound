# The rooms' KayKit furniture in the trees' wood (owner: "change the wood color (furniture) the same as we
# have in the trees"): the pack's one shared palette picture (dungeon_texture.png, 8 x 4 swatches, 128 px wide and 256 px tall)
# has its wood in two swatches, a light salmon (column 2 of the top row) and a darker red-brown (column 4).
# Each is repainted in the Cenji oaks' bark browns (their materials BarkLight and Bark), keeping every
# pixel's light and shade along the swatch's gradient; every other swatch (metal, cloth, bottles, food)
# stays. Reads the pack's original picture and writes assets/kaykit/room/dungeon_texture.png, which all the
# room glTF files share (kaykit_shelves.py uses it too).
# Run (system Python with Pillow):
#   python tools/nature_bake/kaykit_wood.py [<out png>] [--lift <k>]
import os, sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SRC = os.path.join(ROOT, "KayKit_Dungeon_Pack_1.1_FREE", "KayKit_Dungeon_Pack_1.1_FREE", "Assets", "gltf", "dungeon_texture.png")
OUT = os.path.join(HERE, "assets", "kaykit", "room", "dungeon_texture.png")
CELL_W, CELL_H = 128, 256
# swatch (column, row) -> the bark colour its middle becomes (sRGB of the oaks' linear material colours)
WOOD = {(2, 0): (137, 103, 72),  # BarkLight 0.255, 0.137, 0.065
        (4, 0): (118, 82, 55)}   # Bark 0.18, 0.085, 0.038
LIFT = 1.25  # 25% brighter than the bark (the owner's pick of two: the bark itself looked dark in the rooms)

args = [a for a in sys.argv[1:]]
if "--lift" in args:
    i = args.index("--lift")
    LIFT = float(args[i + 1])
    del args[i:i + 2]
if args:
    OUT = args[0]


def lum(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


im = Image.open(SRC).convert("RGBA")
px = im.load()
for (cx, cy), want in WOOD.items():
    x0, y0 = cx * CELL_W, cy * CELL_H
    mid = lum(px[x0 + CELL_W // 2, y0 + CELL_H // 2])
    for y in range(y0, y0 + CELL_H):
        for x in range(x0, x0 + CELL_W):
            r, g, b, a = px[x, y]
            k = lum((r, g, b)) / mid * LIFT
            px[x, y] = tuple(min(255, int(round(c * k))) for c in want) + (a,)
im.save(OUT)
print("wrote", OUT)
