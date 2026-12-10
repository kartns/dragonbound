# Nature bake

Turns 3D models into the pictures Dragonbound draws on the island and in battles: oaks, tall grass,
road pieces, ground patches, flowers, plants, mushrooms, stumps and logs from the **Cenji LowPoly Nature
Forest Mega Pack (FREE)** (usable in the game, but its raw files must not be shared as an asset pack),
and the wooden and stone chests from the owner's chest pack. (It was first used with the **Stylized
Nature MegaKit [Standard]** by Quaternius, CC0, which the game no longer uses.) The game never loads
the 3D models; it draws these pictures:

- `iso` pictures, from the island map's angle (orthographic, 30 degrees down, turned 45 degrees), rendered
  at twice the size the map shows them;
- `side` pictures, a low front view, for the scenery around battles.

They are rendered with the same toon light as the 3D beasts and written to `godot/art/nature/`, with
their sizes and foot points in `godot/data/nature.json`.

## Re-baking (after adding a model or changing a size)

The mountains, the rocks at their foot and the waterfall are baked in a warm grey stone instead of the
Cenji pack's pale green-grey: `WARM_STONE_KINDS` and `WARM_STONE` in `bake.gd` recolour the pack's rock
materials while baking, so a re-bake keeps the colour.

`assets/` holds only the models the game uses (in git): `cenji/` (from the Cenji LowPoly Nature Forest
pack, with its `LICENSE.txt`) and `chest/` (the wooden and stone chests, converted from FBX in Blender;
they are rigged, and `LIDS` in `bake.gd` names each one's lid bone, so they also get `"open"` frames:
map pictures with the lid turned back by `LID_ANGLES` degrees, for the opening animation).
Unused models wait in `unused/` (ignored by git); the downloaded packs sit in the repo root (also ignored).
This folder's `.gitignore` also leaves out what is regenerated: `.godot/`, `*.import`, `__pycache__/` and the
pictures Godot extracts from the `.glb` models on import (`Castle_*.png`, `GoldChest_*.png` ...); run the
import step below after a fresh clone and they come back. The village `T_*.png` pictures are real files.
Godot does **not** overwrite an extracted picture when the `.glb` changes: after rebuilding a model whose
pictures changed, delete its extracted `<Model>_*.png`, their `.import` files, the `.glb`'s `.import` and
`.godot/imported/<Model>*`, then import again, or the bake keeps the old colours.

1. To use another model, copy it from its pack (or from `unused/`) into `assets/`.
2. Pick the models and their sizes in `LIST` in `bake.gd`: kind, height on the map in pixels, height
   of the side picture, widest width on the map.
3. Run (not headless, it needs a real renderer):

```
godot --path tools/nature_bake --import
godot --path tools/nature_bake -s bake.gd
```

4. Open the game project once (or run `godot --path godot --headless --import`) so Godot imports the
   new pictures.

`"Model@deg"` in `LIST` renders the model turned by `deg` degrees (the same tree from another side); the shrine is baked at 45 and 90 degrees, and `world.json` picks per shrine with `"turn"`).
Models can be `.gltf` or `.glb`, also in a subfolder (`cenji/TREE_01_OakLarge` for the oaks from the Cenji
LowPoly Nature Forest pack, whose licence forbids sharing the raw files: keep them in the ignored
`assets/`). `FLAT` lists flat ground pieces (the Cenji path pieces and ground patches): they are baked at the map's own
scale (one tile = `TILE_M` 4 m) from four turns, map view only, and road pieces record which tile sides
they reach (`links`), so the game can pick the right one for each road tile. The game uses every entry of kind `tree`: `world.gd` on the map's tree tiles, `battle.gd` on the horizon.

The waterfall (`cenji/HERO_06_MultiWaterfall`, kind `waterfall`) is in `FLAT` too, at twice the map's scale
(`MAP_PPM * 2`) from four turns, so it stands about three tiles wide on the lake's shore.

The tall grass is our own low-poly clump, `cenji/GrassClump_Arch` (kind `tallgrass`): ten flat-shaded
blades with rounded tips arching outward, in the oaks' greens, built by `grass_build.py` in Blender:

```
blender -b --python tools/nature_bake/grass_build.py
```

(It replaced the pack's `PLANT_02_GrassMedium`, made thicker by `grass_thick.py`; both are in `unused/cenji/` now.)

## Town props

The props in Emberhold's streets are kind `townprop` in `FLAT`, from four turns, each at its own px per metre
(chosen from the model's size so it stands at a sensible height next to the villagers). Our own `town/MarketStall`,
`town/Anvil`, `town/WashingLine` and `town/FlowerBox` are built by `town_props_build.py` in Blender (it needs the
KayKit copy `assets/town/table_long_decorated_A.gltf` and the Cenji flowers):

```
blender -b --python tools/nature_bake/town_props_build.py
```

The KayKit copies in `assets/town/` are named `Town_*` because the pictures are named after the model's file name:
`town/barrel_large` would overwrite the room furniture's `barrel_large_r0_iso.png`. The rest come from the Medieval
Village kit (`village/Prop_*`) and the Cenji pack (`cenji/PROP_*`). Re-bake them with `-- --only town/`,
`-- --only village/Prop_` and `-- --only cenji/PROP_`. `world.json` `town_props` places them.

## The farm

The farm's crops (kind `crop`: `farm/FarmWheat`, `FarmCabbage`, `FarmPumpkin`, three turns), its hay
(`FarmHayRound`, `FarmHayStack`) and the scarecrow (`FarmScarecrow`, kind `townprop`, four turns) are our own
low-poly models, all baked at `FARM_PPM`, built by `farm_build.py` in Blender:

```
blender -b --python tools/nature_bake/farm_build.py
```

Re-bake them with `-- --only farm/`.

## The fallen star

The meteor of the story's egg scene (kind `meteor`: `meteor/MeteorClosed`, `MeteorOpen`, at `METEOR_PPM`) and
its three eggs (kind `egg`: `EggFire`, `EggDark`, `EggWind`, at `EGG_PPM`), one turn each, are our own models,
built by `meteor_build.py` with the `bpy` module (from the repo root):

```
python3.13 tools/nature_bake/meteor_build.py
```

Re-bake them with `-- --only meteor/`.

## Ambient life

The sparrow (`ambient/AmbientBird_perch`, `_peck`, `_flyA`, `_flyB`, `_flyC`, kind `bird`, `BIRD_PPM`) and the
butterfly (`ambient/AmbientButterfly_A`, `_B`, `_C`, kind `butterfly`, `BUTTERFLY_PPM`, white wings the game tints)
are our own low-poly models, one model per pose, four turns each, built by `ambient_build.py`:

```
blender -b --python tools/nature_bake/ambient_build.py
```

Re-bake them with `-- --only ambient/`. `godot/scripts/ambient.gd` uses them.

## Mountains and rocks around the island

The land beyond the map (`world.gd` `_add_surroundings`) uses six more Cenji rocks, in `FLAT`: the big cliffs
`ROCK_11_CliffLarge` and `ROCK_12_CliffCorner` as kind `mountain` at 2.5 times the map's scale, and the rock
clusters and boulders `ROCK_08_ClusterLarge`, `ROCK_04_BoulderTall`, `ROCK_03_BoulderLarge` and
`ROCK_06_BoulderMossy` as kind `foothill` at 1.5 times, all from four turns. Re-bake them with
`-- --only cenji/ROCK_`.

## The white tree

The big white tree on Emberhold's crossroad is the Cenji pack's ancient tree with its leaves recoloured white by
`white_tree.py` (kind `whitetree` in `LIST`):

```
blender -b --python tools/nature_bake/white_tree.py -- <pack>/GLB/HERO_01_AncientTree.glb     tools/nature_bake/assets/cenji/HERO_01_AncientTree_White.glb
godot --path tools/nature_bake -s bake.gd -- --only cenji/HERO_01_AncientTree_White
```

## Villagers

The villagers are built by `npc_build.py` in Blender from the **Modular Character Outfits - Fantasy** pack by
Quaternius (CC0, in the repo root, not in git) with chibi bodies and heads made in the script, and written to
`assets/npc/` as three still poses each (`<id>_stand`, `<id>_stepA`, `<id>_stepB`; colour pictures in `assets/npc/tex/`):

```
blender -b --python tools/nature_bake/npc_build.py -- "<repo>/Modular Character Outfits - Fantasy[Standard]/Modular Character Outfits - Fantasy[Standard]"     <repo>/godot/data/world.json <repo>/tools/nature_bake/assets/npc --export
```

(use absolute paths; `--sheet <png>` instead of `--export` renders a picture sheet of them all to show first, `--only id,id` builds some.)
The castle guards (`LOOKS` with `knight`) are built from **Solus the Knight** by ManNeko instead (its glTF download unpacked
to `<repo>/Solus the Knight/`, not in git): chibi bones, a bigger helmet, castle-blue cloth and darker steel (`build_knight`).
`bake.gd` bakes every id in `NPCS` from four turns at `NPC_PPM` 41 px per metre (kind `npc`, map view only).
To re-bake only them and keep the rest of `nature.json`:

```
godot --path tools/nature_bake --import
godot --path tools/nature_bake -s bake.gd -- --only npc/
```

## Livelier colours

To brighten a textured model, copy its glTF and point its pictures to recoloured copies. This was
done once (no longer used): `assets/CommonTree_1_Vivid.gltf`, a copy of the Quaternius kit's
`CommonTree_1.gltf` whose leaf and bark pictures point to `Leaves_NormalTree_Vivid.png` and `Bark_NormalTree_Vivid.png`: the kit's pictures
with a hue / saturation / brightness shift (leaves: hue +0.06, saturation x1.15, brightness x1.3; bark:
hue -0.01, saturation x1.1, brightness x1.08).

## The castle and the town wall (Kenney Castle Kit, CC0)

`assets/kenney/` holds the castle and the town wall pieces (`Castle`, `TownWall`, `TownCorner`,
`TownGateTower`), put together from the **Castle Kit** by Kenney (www.kenney.nl, CC0; the kit folder
`kenney_castle-kit/` in the repo root is not in git) by `castle_build.py`, which runs in Blender:

```
python tools/nature_bake/castle_colors.py kenney_castle-kit/Models/Textures/variation-d.png \
    tools/nature_bake/assets/kenney/colormap_emberhold.png
blender -b --python tools/nature_bake/castle_build.py -- "kenney_castle-kit/Models/GLB format" \
    tools/nature_bake/assets/kenney tools/nature_bake/assets/kenney/colormap_emberhold.png
```

1 kit cell = 1 map tile (4 m), heights x 1.3; the last argument is the colour map: the kit's grey-stone set
(`variation-d`) warmed to the game's palette by `castle_colors.py` (warm grey stone, slate-blue roofs).
The darker stone faces then get the houses' uneven stone texture in the kit's dark tone, while the light
(white) parts stay plain (`stone_texture()`, `STONE_TONES`, `STONE_TEXTURED`; from `assets/village/`, so run `houses_build.py` first).
Then re-bake as above. They are in `FLAT` at `MAP_PPM` (kinds `castle`,
`townwall` with its outer side `"out"` per turn, `towncorner`, `towngate`).

## The houses (Medieval Village MegaKit, CC0)

`assets/village/` holds the town's ten houses (`<Design>_<roof colour>.gltf`, sharing 512 px colour
pictures), put together from the **Medieval Village MegaKit** by Quaternius (quaternius.com, CC0; the kit
folder `Medieval Village MegaKit[Standard]/` in the repo root is not in git) by `houses_build.py` in Blender:

```
blender -b --python tools/nature_bake/houses_build.py -- "Medieval Village MegaKit[Standard]/glTF" \
    tools/nature_bake/assets/village
```

One wall module (2 m) = one map tile (scale 2); designs Cottage, Stonehouse, Timber, TwoStorey, Shop, Forge;
`WANTED` lists the design and roof colour pairs to export, `ROOFS` the roof colours (the game's palette),
and `simplify_wood` / `WOOD_BANDS` make the kit's detailed wood texture plain and even. They are in `FLAT`
(kind `house`); `world.json` names each house's picture in `"model"`.

## The well

`assets/well/WellTiled.glb` is the town well, put together by `well_build.py` in Blender from parts of
the packs above (the Kenney round tower base with the castle's stone, the village kit's posts, log and
tiled roof, the KayKit Dungeon Pack's small barrel as the bucket):

```
blender -b --python tools/nature_bake/well_build.py -- <repo root> tools/nature_bake/assets/well
```

It needs the castle's colour map and the houses' pictures (run `castle_colors.py` and `houses_build.py`
first). Two other designs are in the script (`WellWooden`, `WellOpen`); pass their names to export them.
`kit_stone.py` holds the castle's stone treatment, shared by `castle_build.py` and `well_build.py`.

## Room furniture (KayKit Dungeon Pack, CC0)

`assets/kaykit/room/` holds the 17 KayKit Dungeon Pack models used inside the houses (glTF with the
pack's one shared `dungeon_texture.png`), copied from `KayKit_Dungeon_Pack_1.1_FREE/` in the repo root.
They are in `FLAT` at `ROOM_PPM` (16 px/m): kind `room` (bed, tables, chair, stool, barrels, keg, crates,
trunk, candles, plate, bottle) from turns 0 and 90 (`R2B`; the chair from four), kind `roomwall` for the
pieces hung on the back walls (shelves, candle shelf, banner) and kind `roomstairs` for the wooden stairs,
from four turns, each recording its `"climb"` direction. Re-bake just them with `-- --only kaykit/room/`.

**The wood is the oaks' bark** (owner: "change the wood color (furniture) the same as we have in the
trees"): the pack's texture is a grid of flat colour swatches (128 x 256 px cells), and `kaykit_wood.py`
(plain Python with Pillow) recolours its two wood swatches to the Cenji oaks' light bark (137, 103, 72) and
bark (118, 82, 55), each pixel keeping its brightness against the swatch's middle, times `LIFT` 1.25 (the
owner's pick from a sheet), and writes `assets/kaykit/room/dungeon_texture.png`. It reads the pack's
original texture from `KayKit_Dungeon_Pack_1.1_FREE/` in the repo root:

```
python tools/nature_bake/kaykit_wood.py [<out png>] [--lift k]
```

## The fireplace and the cupboard (tavern pack)

`assets/tavern/Fireplace.glb` (the stone hearth with three chimney sections on top, so it reaches the top of
a room's back wall) and `assets/tavern/Cupboard.glb` (in place of the bookshelf) are built by
`tavern_build.py` in Blender from `soiTavern_fbx/` in the repo root (realistic FBX models; no licence file
came with them). The pack's dark grey pictures are warmed and brightened (`WARM`, `SAT`) and kept at 512 px
as PNG (Godot did not extract the JPEG ones, and the bake came out white). The cupboard's wood is the oaks'
bark like the KayKit furniture (`BARK`, (128, 85, 58): darker than the KayKit target, because the tavern
pieces catch more light in the bake; each pixel keeps its brightness against the picture's average):

```
blender -b --python tools/nature_bake/tavern_build.py -- <repo root>
```

`ITEMS` puts the pack's plates, a bowl, cups, cheese, apples, a tomato, a jug and a bottle on the
cupboard's shelves and counter.

They are in `FLAT` as kind `roomtall` at `TAVERN_PPM` (20 px/m), from turns 0 and 90; re-bake with
`-- --only tavern/`.

## Stocked wall shelves and stone room walls

`kaykit_shelves.py` (Blender) puts KayKit bottles, a plate stack, a candle, coins and a plate of food on the
pack's empty wall shelves and writes `assets/kaykit/room/shelves_stocked.glb` (needs
`KayKit_Dungeon_Pack_1.1_FREE/` in the repo root). Blender's glTF importer packs the pack's own texture
into the file, so the script swaps the bark-recoloured `dungeon_texture.png` into the materials before
exporting (run `kaykit_wood.py` first):

```
blender -b --python tools/nature_bake/kaykit_shelves.py -- <repo root>
```

`room_stone.py` (plain Python with Pillow) cuts the houses' stone picture into the shape of one tall back-wall
tile, for both walls of a room and three offsets, into `godot/art/rooms/` (rooms with `"walls": "stone"`):

```
python tools/nature_bake/room_stone.py
```

`room_timber.py` (Pillow and numpy) makes the half-timbered walls the same way (rooms with
`"walls": "timber"`, Old Fen's bedroom, and `"timber_clinic"`, Nyra's clinic): a wooden post on every tile edge, a beam along the top, plaster in the
room's wall colour and a sill beam over a band of grey brick, from the village kit's plaster, brick and
simplified wood pictures (run `houses_build.py` first). `plain` leaves the brick out; each plaster colour is
its own set of pictures, named as the room's `walls` value:

```
python tools/nature_bake/room_timber.py [brick|plain] [<wall colour hex>] [<name>] [<out dir>]
python tools/nature_bake/room_timber.py brick "#d8cbb2" timber
python tools/nature_bake/room_timber.py brick "#e1ecd6" timber_clinic
```
