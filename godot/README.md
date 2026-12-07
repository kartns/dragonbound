# Dragonbound: Godot version

The Godot 4 version of Dragonbound, now the main version. The original HTML game (`../index.html`) is frozen as the old prototype: it is not kept in sync, but it still shows the features not yet ported here.

## Open it

1. Install **Godot 4.7** or newer, the **standard** build (not .NET).
2. In the Godot Project Manager choose **Import**, pick this `godot/project.godot` file, then **Import & Edit**.
3. Press **F5** (or the ▶ button) to play.

Controls: tap or click a tile to walk there, or use the arrow keys / WASD. To talk to a villager, open a chest, pick something up or pray at a shrine, face it and press the action button: **Space**, **E** or **Enter**, or the round button at the bottom right of the screen (it appears when something is in front of you). Tapping a villager or object walks you up to it.

## What is ported so far

- **Start:** title screen with Continue / New game, starter pick, then your name and class (Warrior, Mage, Healer).
- **Beasts:** every creature has a nature (its element) and a type (its kind of body). Starters: **Emberpup** (Fire, Hound), **Shadepaw** (Dark, Feline), **Galefinch** (Wind, Flying). The first area has three weak common beasts at Lv 2-5: **Budling** (Forest, Plant), **Brawlmouse** (Physical, Rodent) and **Breezebeetle** (Wind, Bug). The 16 dragons of the original game are kept in the data for later areas.
- **World:** the first area, 56 x 36 tiles. The walled town of Emberhold sits in the bottom corner, with a castle at its top end (towers, battlements, keep, banners, guards at the gate), 10 houses, gardens, two gates, streets, a plaza with a well and a town shrine; Tobin's shop and Dorn's forge are the wide buildings with signs. Around it: meadows, lakes, shrines, chests, gems, material pickups and the villagers. A road from the north gate leads to the east edge of the map, for the next area later.
- **Wild encounters:** before a wild beast jumps out, the tall grass next to you rustles, you turn toward it, the grass under you shakes with leaves flying and a "!" appears over your head.
- **Battles:** the full system from the HTML game. Your beast's box shows an XP bar under its HP bar, and your hero has a thin XP bar between their HP and MP bars; both fill up smoothly and start over on a level-up. Your beast picks a move, then your hero picks a skill or Rest. Turn order by speed, the 13-nature chart, same-nature bonus, crits, gear set bonuses, stat raises and drops, poison, Death drain, Forest absorb, hero targeting, Guard / Barrier / Battle Cry, items (bind with stones, potions on dragon or hero), switching, fleeing, packs of 2-3 wild dragons, carried items (keys, potions, materials), XP and level-ups for dragons and hero, new moves and skills, losing (wake up at the last shrine), Healer after-battle heal.
- **Trainers:** Kira in town (Brawlmouse Lv 5) shows her beast and prize and asks for a duel. Out in the wild, Old Brannoch (Budling Lv 6), Selene (Brawlmouse Lv 7) and Morwen (Breezebeetle Lv 8) watch the roads: walk into their line of sight and they shout, walk up to you and start a duel straight away. Once beaten they leave you alone. Prizes go to your bag once; rematches give a binding stone.
- **Bag:** stones, potions, keys and materials; use potions outside battle; equip gear on your hero and each beast (tap a slot, pick an item; matching natures count x1.5, sets give bonuses).
- **Menus:** Beasts (stats, moves, make lead) and Hero (stats and skills).
- **Hidden treasure:** gems and materials lying around are invisible until you are within 4 tiles; then their spot starts to shine, brighter as you get closer. Face the shining spot and press the action button to pick it up.
- **Doors:** face a house door and press the action button. Some houses open into rooms you can walk around: Elder Maren's cottage (with her pet Budling, Sprout), Healer Nyra's clinic (with Patch, a bandaged Brawlmouse) and Old Fen's cluttered house. Look at furniture, pet the pets, and face the doorway to leave. Other doors answer from inside, each in its own way, and the castle guards answer the castle gate.
- **Villagers:** talking opens a dialogue box (Space / E / Enter, a tap or the Next button for the next line). Everyone has first-meeting lines, then rotating chats; Nyra heals your team after talking. Pip, Mira, Bryn, Old Fen, the children Tam and Lia, and Farmer Hob (outside the west gate) stroll around their homes, keep off the roads and stop to face you when you stand next to them. Villagers near you sometimes say a short line in a speech bubble.
- **Saving** to `user://save.json` (browser storage on the web build): right away after battles, pickups, shrines and the Save button; plain steps are saved within 2 seconds, and when the window closes or the app goes to the background.

Not yet ported: Dorn's forge, quests, the nature chart screen.

## Builds (APK and web)

Every push that changes the game runs `.github/workflows/build.yml` on GitHub Actions: it exports an Android APK and a web build with Godot 4.7 and publishes a page with **Download for Android** and **Play in the browser** to the branch `vercel-site`, which Vercel deploys (in Vercel, set the project's Production Branch to `vercel-site`). The newest APK is always at https://github.com/kartns/dragonbound/releases/download/latest-build/dragonbound.apk (open it on your phone to install), and is also attached to each run under Artifacts. See the top of the workflow for the optional secrets (Vercel CLI deploy, APK signing key). Export presets are in `export_presets.cfg`.

## Layout

| Path | What it is |
|---|---|
| `project.godot` | Project settings (GL Compatibility renderer so it also runs on the web) |
| `scenes/main.tscn` | Main scene |
| `scripts/main.gd` | Title and new-game picks, HUD, menus, NPCs, starting and ending battles |
| `scripts/battle.gd` | The battle scene: turn logic and drawing |
| `scripts/rules.gd` | Stats, gear bonuses, levels, learnsets, hero formulas |
| `scripts/art.gd` | Procedural beasts (one body per type: hound, feline, bird, plant, rodent, bug; plus the unused dragon body) and people |
| `scripts/beast3d.gd` | Renders a beast's 3D model into a small transparent texture that the battle draws (toon shading and outlines, tail wag, head tilt, hit flash, animated fire with embers) |
| `models/*.glb` | 3D beast models exported from Blender (named in a species' `model` in `game_data.json`) |
| `scripts/portrait.gd` | Small animated beast or person for menus (a beast with a 3D model is shown as the model) |
| `scripts/world.gd` | Isometric map drawing (cached layers, Y-sorted props), movement, encounters |
| `scripts/geo.gd` | Collects triangles so a whole map layer is one draw call |
| `scripts/layer.gd` | A map layer node whose drawing is cached until it is redrawn |
| `shaders/world_anim.gdshader` | Animates water, grass and shrines on the GPU |
| `shaders/beast_fire.gdshader` | The animated cartoon flame on a 3D beast (Emberpup's tail tip), added by `beast3d.gd` on nodes named `...Fire` |
| `scripts/data.gd` | Autoload `Data`: loads the JSON data, nature chart helper |
| `scripts/game.gd` | Autoload `Game`: player progress and saving |
| `data/maps/first_area.txt` | The island's tiles as text, one character per tile (legend at the top of the file) |
| `data/interiors.json` | Rooms you can enter: their map file, where you appear and come out, colours, furniture notes, pets |
| `data/maps/*.txt` (rooms) | `elder_house`, `clinic`, `fen_house`: room maps using the room tiles (see the legend in each file) |
| `data/world.json` | Which map file to load (`map`), placed objects (houses, NPCs, chests, gems, materials, shrines, start), trainers' beasts and levels, and the wild table (`wild`: species and level range) |
| `data/game_data.json` | Natures, chart, moves, species (with nature and type), starters, classes, gear names |

Everything is still drawn in code (no image assets), like the HTML version, except beasts with a 3D model: in battle and in the menus (the starter picker, Beasts), every beast (the three starters and Budling, Brawlmouse, Breezebeetle) is shown as a 3D model made in Blender (sources in `../models/`, concept art in `../concept/`).
