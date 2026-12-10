# Dragonbound

An isometric, turn-based dragon-taming game for the browser. Built with plain HTML5 canvas and JavaScript: no engine, no 3D models, no image assets. Every tile, tree and dragon is drawn in code.

## Godot version

The game now lives in the `godot/` folder (Godot 4.7, see `godot/README.md`), which is the main version. It has new starters (Emberpup the Fire hound, Shadepaw the Dark cat, Galefinch the Wind bird) and calls its creatures *beasts*.

3D models of the beasts are being made in Blender: concept art in `concept/`, Blender files in `models/`, exported to `godot/models/`. Emberpup already appears as a 3D model in battles and in the menus (including the starter picker): a baby hellhound (the one-headed first form of a Cerberus line) with a natural chunky puppy body, a dark coat with rust marks, glowing half-lidded eyes, a studded collar and an animated fire on its tail tip. Shadepaw is a 3D model too: a cute baby black cat sitting with its tail around its paws, big shiny teal eyes, an open cat smile, fluffy cheek tufts, a yellow crescent moon on its forehead and a gold collar with a teal gem (the baby form of a bigger sphinx cat for later). Galefinch is a round, fluffy heron chick with a yellow beak, long crest plumes, a gold sun disc on its forehead and fluttering wings (the baby form of a crowned heron). The first area's wild beasts have 3D models too: Budling (a round sprout hatching from a cracked seed shell, with two swaying leaves on top), Brawlmouse (a boxing mouse with a red headband and wrapped fists) and Breezebeetle (a spotted teal beetle whose shell opens like a ladybug's, with buzzing see-through wings underneath). In battle every beast looks at its opponent. The Mage hero is a 3D model too: a young mage in a blue coat and burgundy cape, reading a book, with a staff topped by a glowing crystal. The Healer is the same young man as a novice cleric: a red tabard over a padded tunic, simple steel collar and shoulder plates, a mace with a soft holy glow and a small shield with a yellow cross. The Warrior is the same young man again, a novice fighter in a cream tunic with a brass chest plate, a red scarf and half-cape, and one sword.

On the island map the hero is the same 3D model, seen from the map's angle, turning toward where he walks and swinging his legs. The trees on the island and on the horizon in battles are large, medium and small low-poly oaks from the free **Cenji LowPoly Nature Forest Mega Pack**, the meadows are drawn in soft patches of green that flow across the tiles, the tall grass where wild beasts hide is a chunky low-poly grass of our own in the oaks' greens (blades with rounded tips arching outward, made in Blender), swaying as gusts of wind roll across it, in fields with ragged edges, golden and deep-green patches and a few flowers poking out, and the roads outside the town are its path pieces (dirt roads that jog in straight stretches with sharp corners, join up at corners and junctions, lined here and there with pebbles, rocks and a few flowers), with gravel under the boulders, forest floor under trees and mud by the water; flowers, clover, ferns, stumps and fallen logs from the same pack decorate the meadows, forest edges and town gardens (stumps and logs are solid), and mushrooms grow at the foot of the trees; a raised hill of tall grass with cliff walls in the island's left corner is reached by the KayKit Dungeon Pack's stone staircase (levels are drawn in `data/maps/first_area_heights.txt`); the shrines are the pack's mossy stone arch over a burning campfire, in a circle of tall rocks with one way in; the lake north of the town uses the animated pixel-art water of the Super Retro World water animation, with a smooth rounded shore, foam and wet sand at the water's edge, lily pads, reeds, mossy rocks and a wooden jetty you can walk out onto; The meadow road leads to Farmer Hob's farm, with wheat, cabbage and pumpkin fields behind wooden fences, a scarecrow, hay bales and a wagon by the farmhouse. Emberhold's squares are paved with big flagstones and its streets cobbled; they have a market with striped stalls, a wagon, crates and barrels by Tobin's shop, an anvil and barrels by Dorn's forge, lamp posts, a washing line, flower boxes under the windows and vines on the walls, and a wooden fence runs along the road to the west gate; the rooms inside the houses are furnished with the KayKit Dungeon Pack's beds, tables, chairs, barrels, kegs, crates, trunks, candles, shelves and banners, their wood recoloured to the oaks' bark, with a stone fireplace and chimney and a wooden cupboard (in the same bark) from a tavern pack, and Old Fen's two-storey house has wooden stairs up to his bedroom, its walls half-timbered like the upper floor outside; each room's walls match its house outside (stone ground floors, half-timbered plaster over a brick band for the bedroom and Nyra's cottage clinic); the wooden chests are a 3D wooden treasure chest with brass bands and the locked ones a dark stone chest with a glowing teal trim (from a chest pack the owner downloaded); turned into pictures by `tools/nature_bake/`.

**Android APK and web build:** GitHub Actions (`.github/workflows/build.yml`) builds an APK and a web version on every push and deploys them to Vercel, with a page to download the APK or play in the browser. See `godot/README.md`.

The HTML game described below is **frozen** as the original prototype and is no longer kept in sync with the Godot version.

## Credits

- Water animation: **Super Retro World** water animation by **Gif** (@gif_not_jif), **Noiracide** (@Noiracide) and **Romi** (@DessRomaric).
- Trees, grass, roads, ground patches, flowers, plants, mushrooms, stumps and logs: **Cenji LowPoly Nature Forest Mega Pack (FREE)** by **Cenji**.
- Fireplace and cupboard in the houses: a tavern model pack (`soiTavern_fbx`; it came without a licence file or author name).
- Stone staircase, the well's bucket and the furniture in the houses: **KayKit Dungeon Pack** by **Kay Lousberg** (www.kaylousberg.com), CC0.
- Castle and town walls: **Castle Kit** by **Kenney** (www.kenney.nl), CC0.
- Houses: **Medieval Village MegaKit** by **Quaternius** (quaternius.com), CC0.
- Villagers' clothes and bodies: **Modular Character Outfits - Fantasy** by **Quaternius** (quaternius.com), CC0; their chibi heads were made for this game.
- Castle guards' armour: **Solus the Knight** by **ManNeko** (manneko.itch.io/solustheknight), free to use in games.
- 3D beasts and heroes: made for this game in Blender.
- The heroes' animations (walking, running, battle moves, opening chests, praying): **Universal Animation Library** 1 and 2 by **Quaternius** (quaternius.com), CC0, retargeted onto our heroes.
- More of the heroes' battle moves (chop, block, spellcasting, throw, potion, dodge, cheer): **KayKit Character Animations** by **Kay Lousberg** (kaylousberg.com), CC0, retargeted onto our heroes.

## Play

Open `index.html` in any modern browser (desktop or phone).

- **Move:** the cross pad on a phone (hold B to run), the arrow keys / WASD, or click a tile with a mouse on a computer
- **Tall grass:** wild dragons appear here
- **Gold gems:** +2 binding stones each
- **Shrines (crystals):** four across the isle (start, far north-west, south-west, south-east). Each heals everyone, refills stones to 5 and becomes your return point if your whole flight faints.
- **Potions (✚):** heal 50%, in battle (Items) or from the Bag. You start with 3; wild dragons sometimes carry them and Nyra tops you up to 2.
- **Saving:** the game saves after every battle and at shrines; a green "Saved ✓" badge confirms it.

## Saving

The game autosaves on this device. The **Save** button also saves to your Claude account (so it follows you across devices) and shows a **backup code**. Paste the code with **Load backup code** on the start screen to restore your game anywhere.

## Gear

Dragons wear three pieces of gear: **Helmet**, **Armour** and a **Trinket** (open **Bag**, tap a slot).
- Helmets and armour add HP and DEF. If the gear's nature matches the dragon's nature, the bonus is **x1.5**.
- A trinket boosts ALL stats (+8% / +14% / +20% by tier) but **only for a dragon of its own nature**.
- Gear has 3 tiers (one to three stars).

### Gear sets and drops

- **Sets:** wear pieces of the same nature to get a set bonus on moves of that nature. 2 pieces: +10% damage. 3 pieces: +20% damage and +10% DEF. 4+ pieces (hero only): +25% damage. Shown in the Hero tab and the Bag.
- **Where gear comes from:** only quests, trainer prizes and **chests** on the map. Wooden chests open when you step on them. Iron chests are **locked** and use up one **key** (🗝 at the top). Locked chests hold better gear, and chests far from the shrine are more often locked.
- **Keys:** Elder Maren gives you one (talk to her a second time). Wild dragons can also **carry items**, shown in battle as "Carrying: ...": a key or a material of their nature. Beat or bind the dragon to take it.

## The forge (Dorn the Smith)

Dorn's forge is the dark-roofed house in the village. He gives you 3 Ore Chunks the first time you visit, then he can:
- **Upgrade** gear in your bag: tier 1 to 2 costs 3 materials, tier 2 to 3 costs 6.
- **Melt** gear back into materials (1, 2 or 4 depending on tier).

## Duels, quests and loot

Before a duel, the trainer shows their dragon and the **prize** you will win. Prizes are given once.

| Trainer | Where | Prize |
|---|---|---|
| Kira | village | Thunder helmet |
| Old Brannoch | west road | Earth chest piece (2 stars, hero gear) |
| Selene | south road | Psychic trinket (2 stars) |
| Morwen | far north | Death helmet (3 stars) |

Villagers also give **quests** (a `!` over their head). Some ask for **materials**, found in the wild (glowing pickups) or carried by wild dragons (about 1 in 3, matching the dragon's nature: Moonpetal, Sea Pearl, Ore Chunk, Spirit Wisp...). Some ask you to **hand over a dragon** of a given nature. The reward is shown before you accept.

## The town (Emberhold)

The town of Emberhold sits up-right of the shrine (follow the road east). It is walled in stone with two gates (west, on the main road, and south) and paved streets: no grass and no wild dragons inside. Tall grass and wild dragons start right outside the walls. Tap a villager to walk over and talk, or walk into them.

| Who | Where | What they do |
|---|---|---|
| Elder Maren | red-roof house | Gives 5 binding stones, then a chest key (once each); quests: Moonpetals, then a Poison dragon |
| Healer Nyra | green-roof house | Fully heals your flight, free; quests: Sea Pearls, then Spirit Wisps |
| Tobin | gold-roof house | Nature tips, stones if you run low; quest: an Earth dragon |
| Kira | blue-roof house | Friendly duel (no binding or fleeing), see Duels above |
| Dorn the Smith | dark-roof house | Upgrade and melt gear |
| Pip | outside by the well | Points you to the nearest gem; quest: Ore Chunks |

## You, the hero (classes)
You fight beside your dragon. Pick a name and class on a new game (existing saves are asked once).
Each turn: choose your dragon's move, then your own action. You have HP and MP (+2 MP per round, +25% after a fight, full at the shrine/healer). You can be targeted (~30% of enemy attacks); if you drop, you get back up after the fight with 25% HP. You share XP with your dragon.

**Hero tab:** tap **Hero** at the top to see your portrait, class, level, HP/MP/XP, stats, skills and worn gear (tap a slot to change it).

**Hero gear:** you wear a Helmet, Chest, Legs, Gloves and a Trinket (Bag, *Your gear*). Chest, Legs and Gloves are hero-only and come from chests and quests (Legs also add SPD, Gloves add ATK). Helmets and trinkets come from the shared pool that dragons use. Gear matching the nature of the dragon fighting at your side gets x1.5 (trinkets only work on a match).

| Class | Skills (unlock level) |
|---|---|
| Warrior | Slash (5, free), Guard (5), Power Strike (7), Battle Cry (9) |
| Mage | Arcane Bolt (5, free), Barrier (5), Elemental Surge (7, your dragon's nature), Meteor Storm (10) |
| Healer | Smite (5, free), Mend (5), Cleanse (7), Radiant Prayer (9); party regains 10% HP after each fight |

## Battle

- **Fight:** pick one of up to 4 moves
- **Items:** throw a binding stone (the weaker the wild dragon, the better your chance) or drink a potion
- **Dragons:** switch your active dragon (this uses your turn)
- **Flee:** try to escape
- **Packs:** wild encounters can bring 2 or 3 dragons (about 72% single, 20% pair, 8% trio). You fight them one after another, with no healing in between; binding or beating one brings in the next. Fleeing leaves the whole pack.

### Moves and progression

Every dragon starts with 2 simple moves (Tackle + a weak nature move). Stronger and more complex moves unlock with level:

| Level | Move | What it does |
|---|---|---|
| 1 | Tackle, nature move I | Pow 35, no effects |
| 6 | Claw Swipe | Pow 50 |
| 10 | Nature move II | Pow 55, 30% chance of an effect |
| 14 | Roost | Heals 35% |
| 20 | Nature move III | Pow 80, 50% chance of an effect |
| 26 | Focus | Raises own Attack |

Effects by nature: Physical raises own ATK, Fire and Dark lower foe DEF, Water and Earth lower foe SPD, Thunder raises own SPD, Psychic and Ghost lower foe ATK, Light raises own DEF, Wind raises own SPD, Forest heals 25% of damage. Death always drains and Poison can poison. Stat changes last until the battle ends or you switch.

Near the start, wild dragons are only Lv 3-4 (until your lead dragon reaches Lv 12).

### Type and nature

Every creature has a **Type** (what kind of creature it is) and a **Nature** (its element). All current species are of type **Dragon**; more types can be added later.

### Natures (13)

Physical, Fire, Water, Forest, Thunder, Earth, Psychic, Dark, Death, Ghost, Light, Poison, Wind. The full chart is in the game (Dragons, then Nature chart).

| Attacker | ×2 vs | ×½ vs | ×¼ vs | ×0 vs |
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

Wild dragon levels: Lv 3-5 near the start, rising only slowly with distance and your lead dragon's level, and never above your lead dragon (minimum Lv 5 cap).

Special rules: Death moves drain life; Poison moves can poison (Poison and Death dragons resist it); wild spawns depend on terrain (Water near lakes, Earth near rocks, Dark/Ghost/Death far from the shrine, Light and Physical near the village).

## Dragons (16 species)

Starters: Cindrake (Fire), Mistscale (Water), Mossback (Forest). Wild: Voltwing (Thunder), Cragmaw (Earth), Thornwyrm (Forest), Pyrewing (Fire), Abyssal Wyrm (Water), Mindscale (Psychic), Duskfang (Dark), Gravewyrm (Death), Wisprake (Ghost), Lumidrake (Light), Venomaw (Poison), Brawlhorn (Physical), Galewing (Wind, open meadows).

## Code layout (`index.html`)

- **data:** elements, moves, species, learnsets
- **map:** seeded procedural map generation and BFS pathfinding
- **rendering:** isometric tiles, props and the procedural `drawDragon()`
- **battle:** turn order, damage, binding, XP and level-ups
- **save:** progress is saved in `localStorage`

## Roadmap ideas

- Evolutions (e.g. Cindrake → Blazewyrm)
- A coin shop and more recipes
- A boss "Dragon Warden" and more trainers
- Multiple islands / zones
- Status effects (burn, soak, root, shock)
- Sound effects with WebAudio
