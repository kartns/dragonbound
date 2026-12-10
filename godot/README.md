# Dragonbound: Godot version

The Godot 4 version of Dragonbound, now the main version. The original HTML game (`../index.html`) is frozen as the old prototype: it is not kept in sync, but it still shows the features not yet ported here.

## Open it

1. Install **Godot 4.7** or newer, the **standard** build (not .NET).
2. In the Godot Project Manager choose **Import**, pick this `godot/project.godot` file, then **Import & Edit**.
3. Press **F5** (or the ▶ button) to play.

Controls: use the arrow keys / WASD, or click a tile with a mouse to walk there. To talk to a villager, open a chest, pick something up or pray at a shrine, face it and press the action button: **Space**, **E** or **Enter**, or the round button at the bottom right of the screen (it appears when something is in front of you). Clicking a villager or object walks you up to it. On a phone or touchscreen there are game-pad controls: a **cross pad** at the bottom right (it walks like the arrow keys; hold to keep walking, slide your thumb to turn), and on the left **A** (the action: Talk, Open, Pick up, Next...; the word shows over it) and **B** (hold it to run). On a phone, tapping the map does not move you; the pad does.

## What is ported so far

- **Start:** title screen with Continue / New game. New game is the story's opening: a name, then the hero wakes in his own house in Emberhold remembering nothing, in villager clothes and with no beast; Pip runs up outside, Elder Maren gives him his blessing (Warrior, Mage or Healer) at the town shrine, and sends him out of the west gate, where Selene found a star that fell in the night: it cracks open, three eggs lie inside, and the one he picks hatches into his first beast. **Quick start (debug)** is the old new game: starter pick, then your name and class.
- **Beasts:** every creature has a nature (its element) and a type (its kind of body). Starters: **Emberpup** (Fire, Hound), **Shadepaw** (Dark, Feline), **Galefinch** (Wind, Flying). The first area has three weak common beasts at Lv 2-5: **Budling** (Forest, Plant), **Brawlmouse** (Physical, Rodent) and **Breezebeetle** (Wind, Bug). The 16 dragons of the original game are kept in the data for later areas.
- **World:** the first area, 56 x 36 tiles. The walled town of Emberhold sits in the bottom corner, with a stone castle at its top end (built from the Kenney Castle Kit, with the houses' stone texture on its walls: stone walls with battlements, towers with blue roofs and flags, a keep, a gatehouse with a portcullis, banners, guards at the gate) and town walls of the same stone (round towers at the corners, flag towers beside the gates; a wall turns see-through when you walk behind it), 9 houses built from the Medieval Village MegaKit (plaster cottages, stone houses, timber-framed and two-storey houses, a shop and a forge with a chimney, each with its own roof colour; they turn see-through when you walk behind them), gardens, two gates, streets, a plaza before the castle gate, a well on a lawn in the north-east corner, a big white tree on the crossroad, the streets going round it (the only tree in town) and a town shrine; Tobin's shop and Dorn's forge (in the east corner) are the wide buildings with signs. Around it: a hill of tall grass reached by a stone staircase, fields of tall grass, an open meadow, a wood along the bottom edge, a round lake north of the town with a waterfall pouring into it (reached through the north gate), a shrine on the hill (with the town's, the places you wake up after losing), chests, gems, material pickups and the villagers. A road from the north gate leads past the lake to the east edge of the map, for the next area later. Beyond the map grass runs on: a range of rocky mountains along the south and east sides (a mountain turns see-through when you walk behind it) and open grass with scattered rocks to the north and west, except behind the lake, where mountains rise and the waterfall pours out of one.
- **Wild encounters:** before a wild beast jumps out, the tall grass next to you rustles, you turn toward it, the grass under you shakes with leaves flying and a "!" appears over your head.
- **Battles:** the full system from the HTML game. Your beast's box shows an XP bar under its HP bar, and your hero has a thin XP bar between their HP and MP bars; both fill up smoothly and start over on a level-up. Your beast picks a move, then your hero picks a skill or Rest. Turn order by speed, the 13-nature chart, same-nature bonus, crits, gear set bonuses, stat raises and drops, poison, Death drain, Forest absorb, hero targeting, Guard / Barrier / Battle Cry, items (bind with stones, potions on dragon or hero), switching, fleeing, packs of 2-3 wild dragons, carried items (keys, potions, materials), XP and level-ups for dragons and hero, new moves and skills, losing (wake up at the last shrine), Healer after-battle heal.
- **Trainers:** Kira in town (Brawlmouse Lv 5) shows her beast and prize and asks for a duel. Out in the wild, Old Brannoch (Budling Lv 6) and Morwen (Breezebeetle Lv 8) watch the roads: walk into their line of sight and they shout, walk up to you and start a duel straight away. Once beaten they leave you alone and never duel again: talking to them gives a chat line instead, and their prize goes to your bag the one time you win.
- **Bag:** stones, potions, keys and materials; use potions outside battle; equip gear on your hero and each beast (tap a slot, pick an item; matching natures count x1.5, sets give bonuses).
- **Menus:** Beasts (stats, moves, make lead) and Hero (stats and skills).
- **Chests:** face a chest and press the action button: its lid swings open and the gear goes into your bag; the chest stays there, open and empty. Locked (stone) chests need a key.
- **Hidden treasure:** a few gems and materials (4 and 6, spread over the island) lying around are invisible until you are within 4 tiles; then their spot starts to shine, brighter as you get closer. Face the shining spot and press the action button to pick it up.
- **Doors:** face a house door and press the action button. Some houses open into rooms you can walk around: Elder Maren's cottage (with her pet Budling, Sprout), Healer Nyra's clinic (with Patch, a bandaged Brawlmouse) and Old Fen's cluttered house, whose wooden stairs lead up to his bedroom (face the stairs to go up, the stairwell to come down). The furniture is from the KayKit Dungeon Pack, its wood in the same bark brown as the oaks outside. Look at furniture, pet the pets, and face the doorway to leave. Other doors answer from inside, each in its own way, and the castle guards answer the castle gate.
- **Villagers:** talking opens a dialogue box (Space / E / Enter, a tap or the Next button for the next line). Everyone has first-meeting lines, then rotating chats; Nyra heals your team after talking. Pip, Mira, Bryn, Old Fen, the children Tam and Lia, and Farmer Hob (outside the west gate) stroll around their homes, keep off the roads and stop to face you when you stand next to them. Villagers near you sometimes say a short line in a speech bubble. Each villager is a chibi 3D figure (Quaternius's Modular Character Outfits with heads made for the game; the castle guards wear ManNeko's Solus the Knight armour), baked into pictures from four sides with two walking strides.
- **Saving** to `user://save.json` (browser storage on the web build): right away after battles, pickups, shrines and the Save button; plain steps are saved within 2 seconds, and when the window closes or the app goes to the background.

Not yet ported: Dorn's forge, quests, the nature chart screen.

## Builds (APK and web)

Every push that changes the game runs `.github/workflows/build.yml` on GitHub Actions: it exports an Android APK and a web build with Godot 4.7 and publishes a page with **Download for Android** and **Play in the browser** to the branch `vercel-site`, which Vercel deploys (in Vercel, set the project's Production Branch to `vercel-site`). The newest APK is always at https://github.com/kartns/dragonbound/releases/download/latest-build/dragonbound.apk (open it on your phone to install), and is also attached to each run under Artifacts. See the top of the workflow for the optional secrets (Vercel CLI deploy, APK signing key). Export presets are in `export_presets.cfg`.

## Layout

| Path | What it is |
|---|---|
| `project.godot` | Project settings (GL Compatibility renderer so it also runs on the web) |
| `scenes/main.tscn` | Main scene |
| `scripts/main.gd` | Title screen and new-game pages (big choice cards, pill buttons), the story's opening (waking up, Pip's news, the blessing), HUD, menus, NPCs, starting and ending battles |
| `scripts/body_bend.gd` | Map view: a skeleton modifier that turns the hero's chest and head ahead into a turn and bends his spine into the curve, on top of the walk clips (set by `beast3d.gd`) |
| `scripts/joystick.gd` | The on-screen analogue stick for touchscreens (liquid glass; on the right or the left, Settings; its base moves at most 50 px to meet the thumb, then stays put; its `vec`, a screen direction and curved push 0..1, walks the hero freely through `world.gd` `_free_move`) |
| `scripts/touch_button.gd` | The round A and B touch buttons (A the action, B hold to run), drawn as liquid glass |
| `scripts/glass.gd` | A disc of "liquid glass" (`shaders/liquid_glass.gdshader`) for the touch stick and buttons |
| `scripts/battle.gd` | The battle scene: turn logic and drawing |
| `scripts/rules.gd` | Stats, gear bonuses, levels, learnsets, hero formulas |
| `scripts/art.gd` | Procedural beasts (one body per type: hound, feline, bird, plant, rodent, bug; plus the unused dragon body) and people |
| `art/nature/*.png` | The tree pictures baked by `../tools/nature_bake` (three oaks from the Cenji LowPoly Nature Forest pack, large, medium and small, each from two sides, our own low-poly grass clump for the tall-grass tiles (`tools/nature_bake/grass_build.py`), from three sides, its path pieces and ground patches, from four turns at the map's own scale, and its flowers, plants, mushrooms, stumps and logs for decoration), the farm's crops, hay and scarecrow (`tools/nature_bake/farm_build.py`), and the town props (market stalls, wagon, crates, barrels, anvil, lamp posts, fences, washing line, flower boxes, vines, from four turns; `tools/nature_bake/town_props_build.py`): `_iso` for the map, `_side` for the battle horizon |
| `art/nature/Castle_*`, `Town*` | The castle and the town wall pieces, baked from models put together from the Kenney Castle Kit (`../tools/nature_bake/castle_build.py`) |
| `art/nature/<Design>_<colour>_*` | The houses (Cottage, Stonehouse, Timber, TwoStorey, Shop, Forge), baked from models put together from the Medieval Village MegaKit (`../tools/nature_bake/houses_build.py`) |
| `art/nature/WellTiled_*` | The town well, put together from parts of the castle, village and KayKit packs (`../tools/nature_bake/well_build.py`) |
| `data/nature.json` | The baked pictures' sizes and foot points (loaded by `Data.nature()`) |
| `data/maps/first_area_heights.txt` | The heights of the first area: raised levels (digits) and stone staircases (`/`), see CLAUDE.md "Levels and stairs" |
| `scripts/beast3d.gd` | Renders a beast's 3D model into a small transparent texture that the battle draws (toon shading and outlines, tail wag, head tilt, hit flash, animated fire with embers); in map mode, the walking hero on the island (map angle; the whole body turns at a steady rate toward the way he moves and leans into the turn, with `body_bend.gd` bending the upper body into it); a model with clips (the heroes) plays them: idle, walk, run, talk, open, pick up, pray on the map, and battle idle, attack, skill, cheer, throw, use item, dodge, hit, death in battles (`battle.gd` `hero_anim`) |
| `models/*.glb` | 3D beast models exported from Blender (named in a species' `model` in `game_data.json`) |
| `scripts/portrait.gd` | Small animated beast or person for menus (a beast with a 3D model is shown as the model), with an optional soft glow behind it |
| `scripts/world.gd` | Isometric map drawing (cached layers, Y-sorted props), movement (tile steps on the keyboard, free analogue walking with the stick), encounters, villagers (strolls with a stride-and-bob walk) |
| `scripts/ambient.gd` | Ambient life outdoors: sparrows that fly off when you run past, butterflies at the flowers, chimney and campfire smoke, blowing leaves, ripples on the lake |
| `scripts/daynight.gd` | Day and night: the clock (`Game.state.time`, a day in about 16 minutes), the map's tint through the day, shadows cast away from the sun (and faint ones from the moon) by every picture and person outdoors (`shaders/sun_shadow.gdshader`), and lamplight at night |
| `scripts/geo.gd` | Collects triangles so a whole map layer is one draw call (with a colour per corner where the grass blends) |
| `scripts/layer.gd` | A map layer node whose drawing is cached until it is redrawn |
| `shaders/world_anim.gdshader` | Animates water, grass and shrines on the GPU |
| `art/rooms/stone_*.png` | Stone back walls for rooms with `"walls": "stone"` (Old Fen's ground floor, Elder Maren's cottage), cut from the houses' stone by `../tools/nature_bake/room_stone.py` |
| `art/rooms/timber_*.png` | Half-timbered back walls (posts, beams, plaster over a brick band) for rooms with `"walls": "timber"` (Old Fen's bedroom) and `timber_clinic_*` in green plaster (Nyra's clinic), made by `../tools/nature_bake/room_timber.py` |
| `art/water/water_16x16_5frames.png` | The animated water tile (Super Retro World water animation, 5 frames; credit in `../README.md`) |
| `shaders/water_tiles.gdshader` | Lays the animated water tile on the water tiles of the map, running on across the whole lake |
| `shaders/lake.gdshader` | Draws the lake and its beach with a smooth, rounded shore (foam, shallow water, wet sand) from the blurred tile maps `world.gd` `_paint_lake` puts in the vertex colours |
| `shaders/map_fire.gdshader` | The burning campfire in the shrines' stone arches and the fire in the rooms' fireplaces (flames, a flickering glow, glowing coals, rising sparks) |
| `shaders/waterfall.gdshader` | The waterfall on the lake's north shore: its water in the lake's two blues, with light streaks running down |
| `shaders/town_ground.gdshader` | Emberhold's ground: big flagstones on the squares, cobbles on the streets (`world.gd` `_paint_town_ground`) |
| `shaders/grass_sway.gdshader` | Sways the tall-grass pictures on the map (each clump bends as one piece; gusts of wind roll across the field) |
| `shaders/liquid_glass.gdshader` | The touch controls' liquid glass: a clear lens that blurs, bends and tints the map behind it, with a lit rim and a soft shadow |
| `shaders/beast_fire.gdshader` | The animated cartoon flame on a 3D beast (Emberpup's tail tip), added by `beast3d.gd` on nodes named `...Fire` |
| `scripts/palette.gd` | The game's colour palette (interface, status, world, battles); use its names instead of new colour literals |
| `scripts/data.gd` | Autoload `Data`: loads the JSON data, nature chart helper |
| `scripts/game.gd` | Autoload `Game`: player progress and saving |
| `data/maps/first_area.txt` | The island's tiles as text, one character per tile (legend at the top of the file) |
| `data/interiors.json` | Rooms you can enter: their map file, where you appear and come out, colours, furniture notes, pets |
| `data/maps/*.txt` (rooms) | `elder_house`, `clinic`, `fen_house`, `fen_up` (Old Fen's bedroom upstairs): room maps using the room tiles (see the legend in each file) |
| `data/world.json` | Which map file to load (`map`), placed objects (houses, NPCs, chests, gems, materials, shrines, start), trainers' beasts and levels, and the wild table (`wild`: species and level range) |
| `data/game_data.json` | Natures, chart, moves, species (with nature and type), starters, classes, gear names |

Everything is still drawn in code, like the HTML version, except the baked pictures (trees, grass, roads, decorations, chests, shrines, stairs, the castle, town walls and houses; see `art/nature/`) and beasts with a 3D model: in battle and in the menus (the starter picker, Beasts), every beast (the three starters and Budling, Brawlmouse, Breezebeetle) and the three hero classes (Warrior, Mage, Healer) are shown as 3D models made in Blender, plus the villager clothes the hero wears before his blessing (`../tools/nature_bake/hero_villager.py`); the hero walking on the map is the 3D model too (sources in `../models/`, concept art in `../concept/`). The heroes are animated with clips from Quaternius's Universal Animation Library, put onto them by `../tools/nature_bake/hero_rig.py`.
