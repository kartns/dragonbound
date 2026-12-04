"""The Kenney Castle Kit's stone, retextured like the houses (shared by castle_build.py and well_build.py,
which run in Blender): every face drawn in a stone colour of the kit's colour map gets the Medieval Village
MegaKit's uneven stone, recoloured to the kit's dark stone tone; the light (white) stone stays plain."""
import bpy, os, colorsys
import numpy as np

# The stone walls get the houses' stone (owner: "the texture of the houses is far better than the castle
# walls ... make the texture of the castle wall the same"): the Medieval Village MegaKit's uneven stone, in
# the 512 px copy the houses use, repeating every STONE_M metres, chosen by
# eye so the stones look the same size as on the houses (4.1 m looked smaller, 6.2 m bigger).
# The picture: assets/village/T_UnevenBrick_BaseColor.png, written by houses_build.py (run it first).
STONE_M = 5.0
# The kit's stone comes in two tones (owner: "the original had 2 colours"): a darker grey (the walls' lower
# parts, the towers' bases and tops) and a light warm grey (the upper walls, battlements, arches). Each
# keeps its tone: the stone picture is recoloured to it (keeping the stones' light and shade), and a face
# gets the light or the dark stone by the brightness of its colour in the colour map.
STONE_SPLIT = 0.62  # colour-map brightness between the two tones
# the two tones: the average colour of the castle's darker and lighter stone faces in the colour map
# (fixed, so the castle and every town wall piece match)
STONE_TONES = {"Dark": (0.539, 0.513, 0.482), "Light": (0.793, 0.756, 0.712)}
# which tones get the stone texture: only the dark one (owner: keep the white part just white, without
# the texture); the light faces keep the kit's plain colour
STONE_TEXTURED = ("Dark",)
def _is_stone(rgb):
    """The colour map's stone swatches (warm grey after castle_colors.py; cold grey before), not the
    roofs, flags, wood, metal or the dark window holes."""
    h, s, v = colorsys.rgb_to_hsv(*rgb)
    return v > 0.38 and 0.02 <= s < 0.30 and (h < 0.16 or 0.55 <= h <= 0.75)

def _stone_image(src, name, tone):
    """The stone picture recoloured to `tone` (an RGB 0..1): each pixel is the tone times its brightness
    relative to the picture's average, so the stones and joints stay but the colour is the kit's."""
    w, h = src.size
    px = np.array(src.pixels[:], dtype=np.float32).reshape(h, w, 4)
    lum = px[..., :3] @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    rel = 1.0 + (lum / lum.mean() - 1.0) * 0.9
    px[..., :3] = np.clip(np.array(tone, dtype=np.float32) * rel[..., None], 0, 1)
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels[:] = px.ravel()
    img.filepath_raw = os.path.join(bpy.app.tempdir, name + ".png")
    img.file_format = "PNG"
    img.save()
    return img

def _stone_material(name, img):
    mat = bpy.data.materials.new(name); mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 1.0
    tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = img
    nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    return mat

def stone_texture(sc, stone_tex):
    """Every face drawn in a stone colour gets the houses' stone texture in its own tone (light or dark),
    its UVs projected along the face (world metres / STONE_M), so the stones keep one size on walls,
    towers and battlements."""
    if not os.path.exists(stone_tex):
        print("no stone texture at", stone_tex); return
    cmap = {}
    faces = []  # (object, polygon, colour)
    for o in sc.objects:
        if o.type != 'MESH' or not o.data.uv_layers: continue
        me = o.data
        uv = me.uv_layers.active.data
        for p in me.polygons:
            m = me.materials[p.material_index] if p.material_index < len(me.materials) else None
            tex = next((n.image for n in m.node_tree.nodes if n.type == 'TEX_IMAGE'), None) if m and m.use_nodes else None
            if tex is None: continue
            if tex.name not in cmap:
                cmap[tex.name] = (tex.size[0], tex.size[1], tex.pixels[:])
            w, h, px = cmap[tex.name]
            u = sum(uv[l].uv[0] for l in p.loop_indices) / p.loop_total
            v = sum(uv[l].uv[1] for l in p.loop_indices) / p.loop_total
            x = min(w - 1, max(0, int((u % 1.0) * w))); y = min(h - 1, max(0, int((v % 1.0) * h)))
            k = (y * w + x) * 4
            rgb = tuple(px[k:k + 3])
            if _is_stone(rgb):
                faces.append((o, p.index, rgb))
    if not faces: return
    src = bpy.data.images.load(stone_tex)
    mats = {g: _stone_material("MI_CastleStone" + g, _stone_image(src, "T_CastleStone" + g, tone))
            for g, tone in STONE_TONES.items() if g in STONE_TEXTURED}
    for o, i, rgb in faces:
        g = "Light" if max(rgb) >= STONE_SPLIT else "Dark"
        if g not in mats:
            continue  # stays plain
        me = o.data
        uv = me.uv_layers.active.data
        mat = mats[g]
        if mat.name not in [m.name for m in me.materials if m]:
            me.materials.append(mat)
        p = me.polygons[i]
        p.material_index = [m.name if m else "" for m in me.materials].index(mat.name)
        n = o.matrix_world.to_3x3() @ p.normal
        ax = max(range(3), key=lambda a: abs(n[a]))
        for l in p.loop_indices:
            co = o.matrix_world @ me.vertices[me.loops[l].vertex_index].co
            if ax == 2: a, b = co.x, co.y          # tops
            elif ax == 0: a, b = co.y, co.z        # faces toward +-x
            else: a, b = co.x, co.z                # faces toward +-y
            uv[l].uv = (a / STONE_M, b / STONE_M)

