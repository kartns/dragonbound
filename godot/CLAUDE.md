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
- **Type** = the kind of creature, the `type` field of a species. Current types: **Dragon** (the 16 original species), **Hound** (Emberpup), **Feline** (Shadepaw), **Flying** (Galefinch). Each type has its own body drawn in `godot/scripts/art.gd` (`_dragon`, `_hound`, `_feline`, `_bird`; `creature()` picks by type). Type has no battle effect yet.

## Starters

| Starter | Nature | Type | Stats (HP/ATK/DEF/SPD) |
|---|---|---|---|
| Emberpup | Fire | Hound | 60 / 62 / 50 / 54 |
| Shadepaw | Dark | Feline | 54 / 66 / 46 / 60 |
| Galefinch | Wind | Flying | 52 / 56 / 44 / 74 |

The chart cannot make a Fire / Wind triangle (neither beats the other), so the cat was made Dark, which is neutral against both. The old dragon starters (Cindrake, Mistscale, Mossback) are now wild species. The new starters also appear in the wild (weight 5).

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

Each beast starts with 2 simple moves and learns more with level: Lv1 Tackle + nature move I (Pow 35), Lv6 Claw Swipe (50), Lv10 nature move II (55, 30% effect), Lv14 Roost (heal 35%; Cragmaw gets Tail Slam), Lv20 nature move III (80, 50% effect), Lv26 Focus (raise ATK). Max 4 moves; the oldest is forgotten. Effects by nature: Physical +ATK self, Fire/Dark -DEF foe, Water/Earth -SPD foe, Thunder/Wind +SPD self, Psychic/Ghost -ATK foe, Light +DEF self, Forest heals 25% of damage. Stat changes x1.25 up / x0.8 down, clamped 0.5-2, reset on switch and after battle.

Near the start wild beasts are Lv 3-4 (until the lead reaches Lv 12); the early game should stay easy.

## Two versions in this repo

1. **`godot/`**: the Godot 4.7 version, **the main version** from now on (GDScript, GL Compatibility renderer so it can export to the web). See `godot/README.md` for the file layout. Its data in `godot/data/game_data.json` and `godot/data/world.json` was first exported from the HTML game and is now edited directly; it is the reference for rules and numbers.
   - Done: title / new game (starter, name, class), the full map and pickups, shrines, the complete battle system with hero and classes, trainers and prizes, packs, carried items, XP and levels, Beasts and Hero menus, saving to `user://save.json`.
   - **Not yet ported**: the Bag (equipping gear on beasts and hero, potions out of battle), Dorn's forge (upgrade / melt), quests and the full dialogue system (Elder Maren, Nyra, Tobin, Pip, Dorn), the Nature chart screen.
2. **`index.html`**: the original single-file HTML5 canvas game, **frozen** as the old prototype (decided 2026-12-01). It is not kept in sync: it still has dragon starters and says "dragon" everywhere. It is still useful as a reference for the features not yet ported (Bag, forge, quests, dialogue).

## Conventions

- Keep the procedural art style (shapes drawn in code). New creature types get their own body function in `godot/scripts/art.gd`, with feet at (0, 0), facing right, about the same size as the others.
- Use GDScript, not C# (C# Godot 4 games cannot export to the web).
- The owner plays mostly on a phone: keep touch controls (tap to walk, big buttons) working.
- The owner considers the mechanics done; the next focus is **building the world**. The story comes later.
- **Performance in Godot:** never redraw the whole map every frame, and never draw it as many small `draw_*` calls. The island is built once into cached layers (`world.gd`, `geo.gd`, `layer.gd`): one triangle batch per layer, props grouped by depth under a Y-sorted node, and animation done in `shaders/world_anim.gdshader` (UV.x = animation id, UV.y = phase). Only people are redrawn per frame. Redraw a layer only when it changes (for example a picked-up gem). Do not write the save file on every step (use `Game.save_soon()`). This took the overworld from about 10 FPS to about 280 FPS.
- After every change, update both CLAUDE.md files (kept identical) and the READMEs to match.

## Ideas discussed but not built yet

- More creature types and species (the wild roster is still almost all dragons); possibly type effects in battle.
- Building the world: several zones with their own map files and exits, fixed level ranges per zone (instead of scaling to the lead), natures grouped by region, gates opened by beast natures (for example Water to swim, Earth to break boulders).
- Status effects (burn, stun, sleep), signature moves per species, choosing which move to forget.
- Coins and a shop, evolutions, a boss (Dragon Warden).
- A web build of the Godot version on GitHub Pages so it can be played on a phone.
