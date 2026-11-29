# Dragonbound

An isometric, turn-based dragon-taming game for the browser. Built with plain HTML5 canvas and JavaScript: no engine, no 3D models, no image assets. Every tile, tree and dragon is drawn in code.

## Play

Open `index.html` in any modern browser (desktop or phone).

- **Move:** tap a tile, use the on-screen arrows, or use the arrow keys / WASD
- **Tall grass:** wild dragons appear here
- **Gold gems:** +2 binding stones each
- **Shrine (crystal):** heals your whole flight and refills stones to 5

## Saving

The game autosaves on this device. The **Save** button also saves to your Claude account (so it follows you across devices) and shows a **backup code**. Paste the code with **Load backup code** on the start screen to restore your game anywhere.

## The village (Emberhold)

A village sits up-right of the shrine (follow the road east). Tap a villager to walk over and talk, or walk into them.

| Who | Where | What they do |
|---|---|---|
| Elder Maren | red-roof house | Welcomes you, gives 5 binding stones (once) |
| Healer Nyra | green-roof house | Fully heals your flight, free |
| Tobin | gold-roof house | Element tips, tops your stones up to 3 if you run low |
| Kira | blue-roof house | Friendly duel: no binding or fleeing, wins give XP (+3 stones the first time) |
| Pip | outside by the well | Points you to the nearest uncollected gem |

## Battle

- **Fight:** pick one of up to 4 moves
- **Bind:** throw a binding stone. The weaker the wild dragon, the better your chance
- **Dragons:** switch your active dragon (this uses your turn)
- **Flee:** try to escape

### Types (12)

Physical, Fire, Water, Forest, Thunder, Earth, Psychic, Dark, Death, Ghost, Light, Poison. The full chart is in the game (Dragons, then Type chart).

| Attacker | Strong vs | Weak vs |
|---|---|---|
| Physical | Dark | Earth, Ghost (barely) |
| Fire | Forest, Poison | Fire, Water, Earth |
| Water | Fire, Earth | Water, Forest |
| Forest | Water, Earth | Fire, Forest, Poison |
| Thunder | Water, Ghost | Thunder, Forest, Earth (barely) |
| Earth | Fire, Thunder, Poison | Forest |
| Psychic | Physical, Poison | Psychic, Dark (barely) |
| Dark | Psychic, Ghost, Light | Dark |
| Death | Physical, Forest, Psychic | Death, Dark, Light |
| Ghost | Psychic, Death | Dark |
| Light | Dark, Death, Ghost | Light, Earth |
| Poison | Forest, Water | Earth, Poison, Ghost, Death (barely) |

Special rules: Death moves drain life; Poison moves can poison (Poison and Death dragons resist it); wild spawns depend on terrain (Water near lakes, Earth near rocks, Dark/Ghost/Death far from the shrine, Light and Physical near the village).

## Dragons (15 species)

Starters: Cindrake (Fire), Mistscale (Water), Mossback (Forest). Wild: Voltwing (Thunder), Cragmaw (Earth), Thornwyrm (Forest), Pyrewing (Fire), Abyssal Wyrm (Water), Mindscale (Psychic), Duskfang (Dark), Gravewyrm (Death), Wisprake (Ghost), Lumidrake (Light), Venomaw (Poison), Brawlhorn (Physical).

## Code layout (`index.html`)

- **data:** elements, moves, species, learnsets
- **map:** seeded procedural map generation and BFS pathfinding
- **rendering:** isometric tiles, props and the procedural `drawDragon()`
- **battle:** turn order, damage, binding, XP and level-ups
- **save:** progress is saved in `localStorage`

## Roadmap ideas

- Evolutions (e.g. Cindrake → Blazewyrm)
- A boss "Dragon Warden" and more trainers
- Multiple islands / zones
- Status effects (burn, soak, root, shock)
- Sound effects with WebAudio
