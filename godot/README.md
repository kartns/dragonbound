# Dragonbound: Godot version

The Godot 4 port of Dragonbound. The original HTML game (`../index.html`) stays in the repo as the working reference until the port catches up.

## Open it

1. Install **Godot 4.7** or newer, the **standard** build (not .NET).
2. In the Godot Project Manager choose **Import**, pick this `godot/project.godot` file, then **Import & Edit**.
3. Press **F5** (or the ▶ button) to play.

Controls: tap or click a tile to walk there, or use the arrow keys / WASD.

## What is ported so far

- The full island map: same terrain, the walled town with its houses, well and gates, the four shrines, chests, gems and all NPCs.
- Hero movement (tile steps, tap-to-walk pathfinding), camera follow, tall-grass encounters (a message for now).
- All game data: natures, the nature chart, moves, species, classes, hero skills and gear names, in `data/game_data.json`.
- Saving the hero position to `user://save.json`.

Not yet ported: battles, binding, party, bag and gear, forge, quests and dialogue, the hero classes in battle.

## Layout

| Path | What it is |
|---|---|
| `project.godot` | Project settings (GL Compatibility renderer so it also runs on the web) |
| `scenes/main.tscn` | Main scene |
| `scripts/main.gd` | Builds the world, camera and HUD |
| `scripts/world.gd` | Isometric map drawing, movement, encounters |
| `scripts/data.gd` | Autoload `Data`: loads the JSON data, nature chart helper |
| `scripts/game.gd` | Autoload `Game`: player progress and saving |
| `data/world.json` | The island map and placed objects, exported from the HTML game |
| `data/game_data.json` | Natures, chart, moves, species, classes, gear names |

Everything is still drawn in code (no image assets), like the HTML version.
