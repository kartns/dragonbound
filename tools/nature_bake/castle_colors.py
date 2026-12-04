"""Makes the castle's colour map in the game's palette (godot/scripts/palette.gd) from the Kenney Castle
Kit's grey-stone colour set (variation-d): the cold blue-grey stone becomes a warm grey, the bright blue
roofs and flags a muted slate blue (ROOF_BLUE), the reds and oranges a little deeper (CRIMSON, wood).
Run with Python and Pillow from the repo root, then castle_build.py with the new picture:
    python tools/nature_bake/castle_colors.py kenney_castle-kit/Models/Textures/variation-d.png \
        tools/nature_bake/assets/kenney/colormap_emberhold.png
"""
import colorsys
import sys
from PIL import Image


def recolour(rgb):
    h, s, v = colorsys.rgb_to_hsv(*[c / 255 for c in rgb])
    if s < 0.02:
        return rgb  # white, black and pure greys stay
    if 0.55 <= h <= 0.75 and s < 0.30:  # the stone: warm grey
        h, s, v = 0.09, s * 0.55, v * 0.95
    elif 0.55 <= h <= 0.76:  # blue (and purple) roofs and flags: slate blue
        h, s, v = 0.60, s * 0.72, v * 0.76
    elif h >= 0.95 or h <= 0.035:  # red banners: crimson
        s, v = s * 0.85, v * 0.78
    elif h <= 0.14:  # wood, poles, orange: a little deeper
        s, v = s * 0.82, v * 0.86
    r, g, b = colorsys.hsv_to_rgb(h, s, v)
    return (round(r * 255), round(g * 255), round(b * 255))


src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB")
cache = {}
px = [cache.setdefault(p, recolour(p)) for p in im.getdata()]
res = Image.new("RGB", im.size)
res.putdata(px)
res.save(out)
print("saved", out)
