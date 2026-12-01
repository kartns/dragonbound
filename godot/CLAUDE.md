# Dragonbound: project notes for AI assistants

Read this first. It sums up the decisions made so far, so a new session (Claude Code, a Godot editor add-on, or any chat) can continue the work.

## What the game is

An isometric, turn-based beast-taming RPG in the spirit of Pokémon. Everything is drawn in code: no image assets, no 3D models.

- You pick a starter beast (Emberpup / Fire Hound, Shadepaw / Dark Feline, Galefinch / Wind Flying) and a hero class (Warrior, Mage, Healer). The hero fights **beside** the beast: each turn the beast picks a move, then the hero picks a skill or Rest. Enemies can hit the hero (~30%).
- Wild beasts live in tall grass outside the walled town of Emberhold. Encounters can be packs of 2-3 (about 72% single, 20% pair, 8% trio), fought one after another.
- Bind wild beasts with binding stones. Potions heal 50%. Keys open locked chests.
- Four shrines heal everything and become the respawn point if all your beasts faint.
- Gear comes **only** from chests, quests and trainer prizes (no random drops). Beasts wear helmet / armour / trinket; the hero wears helmet / chest / legs / gloves / trinket. Gear matching the beast's nature gets x1.5; trinkets only work on a match; same-nature sets give +10/20/25% damage (+10% DEF at 3 pieces).
- Dorn's forge upgrades and melts gear (no crafting new gear).
- Wild beasts can carry an item (key, potion or material) shown in battle; you get it when you beat or bind them.

## Terminology (the owner's choice)

- **Beast** = the general word for every creature in player-facing text ("Choose your first beast", "Your beasts", the Beasts button). The title stays *Dragonbound*. Code and data keys still say `dragon` in places (`Rules.make_dragon`, `party`, move `el: "dragon"` meaning "own nature", quest `ask.type: "dragon"`); that is internal and fine.
- **Nature** = the element (Fire, Water, Forest, Thunder, Earth, Psychic, Dark, Death, Ghost, Light, Poison, Physical, Wind). 13 natures.
- **Type** = the kind of creature, the `type` field of a species. Current types: **Hound** (Emberpup), **Feline** (Shadepaw), **Flying** (Galefinch), **Plant** (Budling), **Rodent** (Brawlmouse), **Bug** (Breezebeetle). Each type has its own body drawn in `godot/scripts/art.gd` (`_hound`, `_feline`, `_bird`, `_plant`, `_rodent`, `_bug`; `creature()` picks by type). Type has no battle effect yet. The 16 original dragon species were deleted (2026-12-01, owner's choice); the `_dragon` body is still in `art.gd` (with options such as wing, horns, spikes, fins, ribs, ghost, glow) in case dragons come back later, for example for the Dragon Warden. Old saves that still hold a dragon are converted on load (`Game._replace_removed`: same nature if possible, otherwise Emberpup).

## Starters

| Starter | Nature | Type | Stats (HP/ATK/DEF/SPD) |
|---|---|---|---|
| Emberpup | Fire | Hound | 60 / 62 / 50 / 54 (sturdy) |
| Shadepaw | Dark | Feline | 50 / 64 / 40 / 72 (fastest and hardest hitting, but frail; the owner wants the cat to be the fastest starter) |
| Galefinch | Wind | Flying | 56 / 58 / 48 / 64 (balanced, second fastest) |

All three total 226. Stats come from base x 2 x level / 100, so the differences are small at low levels and grow with level.

The chart cannot make a Fire / Wind triangle (neither beats the other), so the cat was made Dark, which is neutral against both.

## The first area (the current island)

Only three weak common beasts live here (owner's choice: one Forest, one Physical, one Wind Bug, low level, no very good stats). Stat totals are 180, against 226 for the starters.

| Beast | Nature | Type | HP/ATK/DEF/SPD | Look |
|---|---|---|---|---|
| Budling | Forest | Plant | 54 / 38 / 52 / 36 | Walking seed sprout with two leaves on top; sturdy and slow |
| Brawlmouse | Physical | Rodent | 46 / 50 / 40 / 44 | Stocky mouse with a red headband and bandaged fists; even, a bit more ATK |
| Breezebeetle | Wind | Bug | 44 / 40 / 58 / 38 | Spotted beetle with buzzing wings; hard shell (high DEF), slow |

- Wild beasts here are **Lv 2-5**, fixed (they no longer scale with your lead beast). This comes from `"wild"` in `godot/data/world.json` (`lv` range and `species` weights); the old terrain boosts by nature still apply (Forest near trees, Physical near the village, Wind in open ground).
- The trainers use these beasts at fixed levels (`"lv"` in each NPC's `trainer` in `world.json`): Kira Brawlmouse Lv 5, Old Brannoch Budling Lv 6, Selene Brawlmouse Lv 7, Morwen Breezebeetle Lv 8. Prizes are unchanged.
- The starters do not appear in the wild here.

## Maps

- The tiles live in a text file, one character per tile: `godot/data/maps/first_area.txt` (legend at the top of the file and in `Data.LEGEND`). `world.json` names the file in `"map"` and places everything else by x, y (houses, NPCs, chests, gems, materials, shrines, start, town rectangle). Edit the text to change the layout; a bigger map is just more rows and columns.
- On screen the map is turned 45 degrees: x (columns) runs down-right, y (rows) runs down-left.
- Houses are `H` tiles plus an entry in `world.json` `houses`: `x`, `y` (top-left tile), optional `w` (width, default 2; depth is always 2), colours, and optional `icon` (`coin`, `hammer`, `plus`, `star`, `shield`) with `em` colour for a sign by the door. Doors face +y; a villager stands at (x, y + 2) or (x + 1, y + 2). Town gates are found automatically: a walkable tile with wall on both sides.
- The map is 56 x 36. Emberhold sits in the bottom corner of the screen (the largest x and y), walled from x 26-54, y 14-34 (`world.json` `town`); its outer walls run along the map edges and its two gates face the island: the west gate (26, 28) on the main street (y 28) and the north gate (44, 14) on the street along x 44. The start shrine and start point stayed west of the town; roads lead from them to both gates. The old town site in the middle of the map is meadow again.
- **The castle** stands at the inner (top) end of the town, against the north and west walls: `C` tiles x 27-35, y 15-21, described by `world.json` `castle` (`x`, `y`, `w`, `d`, colours `wall`, `roof`, `banner`, `trim`). Its gate is in the middle of the front (+y) wall at x 31 and opens onto a plaza with the well (35, 24), two castle guards and an avenue running down x 31. It is drawn in code (`world.gd`, `_build_castle`): corner towers with cone roofs and flags, battlements, a central keep with a pyramid roof, banners. Nobody lives in it yet.
- Houses (10, reduced from 16 at the owner's request; gardens and trees fill the gaps): by the castle plaza Elder Maren (38, 16, star), Mira's home (41, 16), Healer Nyra (38, 20, plus), Kira (41, 20, shield); a sleepy neighbour (46, 20); on the main street Tobin's shop (38, 25, 3 wide, coin) and Dorn's forge (46, 25, 3 wide, hammer); a family with a child (51, 25); south: Bryn's (35, 30) and Old Fen's (51, 30). The town shrine is at (29, 30). Villagers Pip, Mira, Bryn, Old Fen and two castle guards give tips.
- **Scale (keep things in proportion):** a person is about 40 px tall (feet to top of the head) and a tile is 64 x 32. House walls are 50 px with a door about 44 px tall and 18 px wide, so a villager fits through; the castle walls are 84 px, its towers 124 px, and its gate about 60 px tall. Town walls are low ramparts (18 px, 30 px at gate posts).
- **Draw order of big buildings:** the Y-sort uses one depth per layer. A house uses x + y + (w + 1) / 2, which is right for 2x2 and 3x2 houses. Anything bigger must be split into layers like the castle: one per tile of each visible wall, the lower part of each corner tower, and one layer for everything above head height.
- The road from the north gate runs north, then east to the east edge at (54, 8), meant as the future exit to the next area.

## Villagers and dialogue

- Dialogue lives in `godot/data/game_data.json` `"dialogue"`, per NPC id: `first` (lines for the first meeting, remembered with the flag `met_<id>`), `chat` (a list of conversations; one is picked each later visit, never the same twice in a row), `tips: true` (also use the general tips as chats), and `barks` (short lines shown in a speech bubble when the hero is within 8 tiles; at most 2 bubbles at once). NPCs with no dialogue entry fall back to the general tips. Trainers keep their duel card (`duel_intro` / `duel_again`) and have barks only. Nyra heals after her conversation.
- The dialogue box (`main.gd`, `open_dialogue`) shows the speaker's name and one line at a time; Space / E / Enter, a tap, or the action button (which says Next) moves on. The hero cannot move while it is open.
- Walking villagers: an NPC in `world.json` with `"wander": radius` (tiles from home, Manhattan) and `"step": seconds per step` strolls around its home tile; they never step onto roads (`=`), the hero or the hero's next tile, and stand still facing the hero while the hero is next to them. Runtime positions are in `world.gd` `npcs` and are not saved (villagers start at home on load). If one steps into the hero's path, the hero walks around. Current walkers: Pip, Mira, Bryn, Old Fen, Tam and Lia (children, `pal.k` 0.72 draws them smaller), Farmer Hob outside the west gate. The Elder, Nyra, Tobin, Dorn, Kira, the guards and the road trainers stay put.

## Bag

- The **Bag** button (HUD, between Beasts and Hero; also "Change gear in the Bag" in the Hero tab) shows stones, potions, keys, materials, potions to use outside battle (heal 50% on a hurt beast or the hero), the hero's gear slots (Helmet, Chest, Legs, Gloves, Trinket), each beast's slots (Helmet, Armour, Trinket), set bonuses, and the loose gear. Tapping a slot opens a picker: take off what is worn, or choose a fitting item; each item says what it does and whether its nature matches (x1.5). Rules are the original game's: `Rules.item_desc`, `Rules.set_text`, `Game.equip` (what was worn goes back into the bag; HP keeps its gap to the maximum).

## Trainers who ambush

- Trainers with `"sight"` (tiles) and `"face"` ([dx, dy]) in `world.json` watch one fixed direction. If the hero steps into that line (clear tiles, not blocked) and has not beaten them (`won_<id>` flag, set when their prize is won), a "!" pops over them, the hero stops, they walk up, say their `duel_ambush` lines (game_data.json, falls back to `duel_intro`) and the duel starts with no way to decline. After the duel they go back to their spot. Once beaten, they can be talked to normally (duel card with "Not now").
- Now: Old Brannoch (9, 17) watches the west road south of him, Selene (21, 27) and Morwen (21, 7) watch the north-south road west of them, all with sight 4, each standing 3 tiles from the road so they visibly walk over. Kira in town still asks politely.

## Doors and rooms

- Every house has an `"entry"` in `world.json` (its `"door"` field is the door's colour): `{"type": "enter", "to": <room id>}` opens into a room (optional `greet` + `who`: a line shown as you go in), or `{"type": "voice", "who": ..., "lines": [[...], ...]}` answers a knock; each knock gives the next answer in turn. The door is on one tile of the house's front row: column x + 1 (the right tile of a 2-wide house, the middle of a 3-wide one; `door_dx` overrides), drawn in the middle of that tile's front edge so it is straight ahead of whoever stands in front of it. Only that tile is the door; the button says Enter or Knock. Owners stand beside their door, and wandering villagers never stop on a door front. The castle gate answers like a door (`castle.gate`).
- Rooms live in `godot/data/interiors.json` with their own text maps (`data/maps/<room>.txt`): `spawn` (where you appear, facing the back), `back` (the outdoor tile in front of the house where you come out), colours `floor`, `wall`, `trim`, `rug`, `fire` (false = cold fireplace), `notes` (per furniture character, the lines shown with Look), and `npcs` (people or pets: a pet has `"beast": <species>` and `"scale"`, and the button says Pet). Room tiles: `_` floor, `r` rug, `X` wall (row 0 and column 0 are tall back walls with windows and pictures, the others low front ledges), `D` doorway out (Leave), and furniture `b` bed, `t` table, `h` stool, `k` bookshelf, `q` potion shelf, `f` fireplace, `u` barrel, `x` crate, `p` plant, `n` counter.
- Rooms now: Elder Maren's cottage (pet Budling Sprout), Healer Nyra's clinic (Brawlmouse patient Patch), Old Fen's house (cluttered, cold fireplace). The other doors answer from inside (go away, snoring, in the bath, a child not allowed to open, Tobin's closed sign, Dorn's apprentice, Kira, locked doors with something to see through the window).
- Switching areas: `Data.load_area(id)` makes `Data.world` and the tiles that area's; `world.gd` `enter_area()` rebuilds the layers; `main.gd` `_travel()` fades out and in. The save keeps `area` (outdoors is `first_area`), so loading inside a room works. This is the same mechanism future outdoor areas can use.

## 3D models (started 2026-12-01, owner's choice)

- The owner wants the beasts as **3D models used in Godot**. Pipeline: concept art made with a free image AI (a turnaround sheet: front, side, back) saved in `concept/<beast>.jpg|png` → modelled **by hand in Blender** with Python (through the MCP for Blender add-on: Claude Code's `blender` MCP server, `uvx mcp-for-blender`; in Blender press N in the 3D Viewport, tab "MCP for Blender", Connect) → saved as `models/<beast>.blend` → later exported to glTF for Godot. `concept/` and `models/` sit outside `godot/` so Godot does not import them.
- Modelling style (owner's feedback: the smooth doll-like version and the all-corners version were not liked; then "make the body look more natural, like a real cartoon puppy" and "no cones on the dog"): the **body is one natural, organic shape** made from **metaballs** (ellipsoids for chest, back and hips, capsules for neck and legs, a thigh and a hock bend on the hind legs), converted to a mesh and decimated (Decimate about 0.35); the head, muzzle, ears and paws are **rounded boxes** (cube, tapered per part, beveled 3-4 segments, smooth shading); tails are tapering tubes along a curve; soft fur patches are small metaball groups in their own colour; smooth ovals for the eyes. **No cones** on the body (no spikes, tufts, flame cones or claws); fire is not modelled but added in Godot as an animated flame on an empty named `...Fire`. A dark outline (`EP_Outline`) on the bigger parts is a Solidify modifier (offset 1, flipped normals, material offset 1, backface culling; thickness about 0.006-0.01), applied on export. Keep a model under about 20k triangles (outlines included) for phones. One object per part (`EP_` prefix for Emberpup) parented to an empty named after the beast; head parts under `HeadPivot`, tail and `TailFire` under `TailPivot`. Materials: matte Principled with the concept's colours. Front faces -Y, feet at z = 0, about 1 m long and 0.95 m tall. Metaball objects merge by name (`EP_BodyMB` and `EP_BodyMB.001` would melt together), so give each colour group its own base name.
- Done: **Emberpup** (`models/emberpup.blend`, from `concept/emberpup.jpg`): the owner's direction: **a baby Cerberus**, the first form of a hellhound line with one head (later forms could get more heads). Four legs, puppy proportions (big head, big paws) on a **natural chunky puppy body** (deep chest, round hips, real legs with a bend in the hind legs, all one smooth shape); dark charcoal coat (#2e2833) with rust-orange Doberman-style marks (muzzle, eyebrow dots, a soft chest bib with a scalloped lower edge, paws, #d9722b); glowing amber eyes that are **almond-shaped and half-lidded** (owner: big round eyes looked like a doll), cut flat on top by a dark lid line slanting down toward the nose, for a confident, slightly cocky look, with a dark pupil peeking under the lid; a small smirking grin; upright pointed ears with fiery insides; a small fang; a snug **studded collar** (owner: the earlier red ring sat crooked; dark red-brown leather band #6a2f22 built by raycasting around the neck so it hugs it, 12 short steel studs, the gold tag hanging at the front; the studs are the one exception to "no cones", the owner asked for "a collar with nails"); a thin tail curving up with an **animated fire on its tip** (in Godot, see below). The body shape takes inspiration from a fluffy cartoon puppy the owner showed, kept in our own colours. Earlier versions had cone tufts, collar spikes, a flame crest, a flame mane, a three-cone tail flame and claws; the owner disliked the cones and they were removed. The concept image (a two-legged orange puppy) is no longer the reference. The 2D art (`art.gd` hound, species colours in `game_data.json`) is still the orange puppy (from the fireball in the concept). Head at the front (-Y), tail at the back.
- **In the game (battles only, so far):** a species with `"model": "res://models/<beast>.glb"` in `game_data.json` is shown in battle as its 3D model; species without one are still drawn in code (`art.gd`), and the overworld, menus and portraits still use the 2D art. `scripts/beast3d.gd` is a SubViewport (320 px, transparent, its own 3D world, orthographic camera slightly above, one directional light plus ambient) that renders the model three-quarter-turned toward the foe; `battle.gd` `_draw_model` draws its texture with `draw_texture_rect` where the drawn beast would be (feet on the same spot, `MODEL_PX_PER_M` 80 px per metre at scale 1), so draw order, lunges, shakes, fainting and the capture fade keep working; the hit flash raises the light. `beast3d.gd` `_toon` turns every material to toon diffuse with no specular (flat comic-style light bands) and makes materials whose name ends in "Outline" unshaded. Idle motion: the body stands still (owner: no hopping up and down); the nodes `TailPivot` (wags) and `HeadPivot` (slowly tilts) move if the model has them (empties in Blender, with the tail and head parts parented to them). Every node whose name ends in `Fire` (an empty in Blender, such as Emberpup's `TailFire` on the tail tip) gets an animated flame: a camera-facing quad with `shaders/beast_fire.gdshader` (a teardrop torn into flickering tongues by scrolling noise, hard colour bands from a yellow core to a dark red rim; it stays upright while the tail wags and turns white in the hit flash), plus a few rising ember particles (`CPUParticles3D`). Size: `FIRE_W` / `FIRE_H` in `beast3d.gd`.
- **Exporting from Blender:** select the beast's collection and export glTF binary (`.glb`) to `godot/models/<beast>.glb` without cameras or lights; Godot imports it (open the editor, or run Godot with `--headless --import`). Emberpup's glb is about 400 KB and 20k triangles (outlines included); it runs at full speed on the GTX 1060.
- Next for 3D: model the other beasts (Shadepaw, Galefinch, then the first-area beasts), then decide whether the overworld and menus also use the models.

## Next steps (decided 2026-12-01)

1. Done: the map is an editable text file.
2. Done: Emberhold is bigger, moved to the bottom corner, with a castle (see Maps).
3. Done: the **Bag** (equip gear on beasts and hero, potions outside battle).
4. Next: make the town's places work: a **shop with coins** (Tobin sells potions and binding stones; coins earned from trainers and wild beasts) and **Dorn's forge** (upgrade and melt gear). The owner did not pick a stable for extra beasts or quest givers for now.

## The nature chart (balanced together with the owner; keep it unless asked)

Anything not listed is x1. Every nature currently scores between -1 and +1.

| Attacker | x2 vs | x½ vs | x¼ vs | x0 vs |
|---|---|---|---|---|
| Physical | Dark, Earth | – | – | Ghost |
| Fire | Forest, Ghost, Death | Water, Earth, Fire | – | – |
| Water | Fire, Earth, Poison | Forest, Water | – | – |
| Forest | Water, Earth | Fire, Forest, Poison | – | – |
| Thunder | Water, Wind | Thunder, Forest | Earth | – |
| Earth | Thunder, Fire, Poison | Forest, Earth, Ghost, Psychic | – | Wind |
| Psychic | Poison, Physical, Light | Psychic | Dark | – |
| Dark | Psychic, Ghost | Dark, Physical, Light | – | – |
| Death | Forest, Physical, Psychic | Dark, Death | – | – |
| Ghost | Psychic, Death | Dark | – | – |
| Light | Dark, Death, Ghost | Light, Earth, Poison | – | – |
| Poison | Forest, Water, Light | Earth, Poison | Death | – |
| Wind | Forest, Physical | Earth, Thunder | – | – |

Other damage rules: same-nature move x1.25, crit 6% x1.5, Death moves drain 30%, Poison moves 35% poison chance (Poison and Death natures immune), poison deals 1/10 max HP per turn.

## Moves and progression

Each beast starts with 2 simple moves and learns more with level: Lv1 Tackle + nature move I (Pow 35), Lv6 Claw Swipe (50), Lv10 nature move II (55, 30% effect), Lv14 Roost (heal 35%), Lv20 nature move III (80, 50% effect), Lv26 Focus (raise ATK). Max 4 moves; the oldest is forgotten. Effects by nature: Physical +ATK self, Fire/Dark -DEF foe, Water/Earth -SPD foe, Thunder/Wind +SPD self, Psychic/Ghost -ATK foe, Light +DEF self, Forest heals 25% of damage. Stat changes x1.25 up / x0.8 down, clamped 0.5-2, reset on switch and after battle.

Wild levels are set per area (see "The first area"); the early game should stay easy.

## Two versions in this repo

1. **`godot/`**: the Godot 4.7 version, **the main version** from now on (GDScript, GL Compatibility renderer so it can export to the web). See `godot/README.md` for the file layout. Its data in `godot/data/game_data.json` and `godot/data/world.json` was first exported from the HTML game and is now edited directly; it is the reference for rules and numbers.
   - Done: title / new game (starter, name, class), the full map and pickups, shrines, the complete battle system with hero and classes, trainers and prizes, packs, carried items, XP and levels, Beasts, Bag and Hero menus, saving to `user://save.json`.
   - **Not yet ported**: Dorn's forge (upgrade / melt), quests, the Nature chart screen.
2. **`index.html`**: the original single-file HTML5 canvas game, **frozen** as the old prototype (decided 2026-12-01). It is not kept in sync: it still has dragon starters and says "dragon" everywhere. It is still useful as a reference for the features not yet ported (Bag, forge, quests, dialogue).

## Conventions

- Keep the procedural art style (shapes drawn in code) for everything except beasts that have a 3D model in battle (see "3D models"). New creature types get their own body function in `godot/scripts/art.gd`, with feet at (0, 0), facing right, about the same size as the others.
- Use GDScript, not C# (C# Godot 4 games cannot export to the web).
- **Do not rely on editing `godot/project.godot` from outside while the owner has the Godot editor open:** the editor rewrites the file from its own copy when it saves, silently dropping outside changes (this removed the `interact` key binding once). New key bindings are registered in code (`main.gd` `_ensure_input_actions()`); other project setting changes should be made in the editor, or the owner should close the editor first.
- The owner plays mostly on a phone: keep touch controls (tap to walk, big buttons) working.
- **Gems and materials are hidden** (owner's choice): they are not drawn; when the hero is within 4 tiles (`world.gd` `SHINE_RANGE`) their spot shines with a twinkling star and glow (gold for gems, the nature colour for materials), brighter the closer you are. You still face the spot and press the action button to pick it up. Chests stay visible.
- **Nothing in the world happens just by walking onto it** (owner's choice). Villagers, chests, gems, materials and shrines are solid "things" (`world.gd` `things`, rebuilt by `refresh_things()`). You face one and press the action button: Space, E or Enter (input action `interact`), or the round on-screen button at the bottom right, which appears only when something is in front of you and says Talk, Open, Pick up or Pray. Tapping a thing walks you next to it and turns you to face it; walking into it with the arrow keys only turns you. Wild encounters in tall grass still start on their own, but first the grass rustles (about 1.2 s, `world.gd` `_start_rustle`): a neighbouring tall-grass tile shakes, the hero turns toward it, then the hero's own tile thrashes with leaves flying and a "!" pops up over the hero, then the battle opens. The hero cannot move meanwhile.
- The owner considers the mechanics done; the next focus is **building the world**. The story comes later.
- **Performance in Godot:** never redraw the whole map every frame, and never draw it as many small `draw_*` calls. The island is built once into cached layers (`world.gd`, `geo.gd`, `layer.gd`): one triangle batch per layer, props grouped by depth under a Y-sorted node, and animation done in `shaders/world_anim.gdshader` (water, grass, shrines) (UV.x = animation id, UV.y = phase). Only people are redrawn per frame. Redraw a layer only when it changes (for example a picked-up gem). Do not write the save file on every step (use `Game.save_soon()`). This took the overworld from about 10 FPS to about 280 FPS.
- After every change, update both CLAUDE.md files (kept identical) and the READMEs to match.

## Ideas discussed but not built yet

- More creature types and species for later areas; possibly type effects in battle.
- Building the world: several zones with their own map files and exits, each with its own `wild` table and level range, natures grouped by region, gates opened by beast natures (for example Water to swim, Earth to break boulders).
- Quests not yet ported still ask for things this area no longer has (a Poison beast, an Earth beast, Sea Pearls and Spirit Wisps from Water and Ghost beasts); they need rethinking when quests are ported.
- Status effects (burn, stun, sleep), signature moves per species, choosing which move to forget.
- Coins and a shop, evolutions, a boss (Dragon Warden).
- A web build of the Godot version on GitHub Pages so it can be played on a phone.
