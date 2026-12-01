extends Node
## Static game data, loaded from JSON exported from the HTML prototype.
## data/game_data.json: natures, nature chart, moves, species, classes, gear names.
## data/world.json: the island map, houses, NPCs, shrines, chests, gems, pickups.

const TILE_NAMES := ["GRASS", "TALL", "WATER", "TREE", "ROCK", "PATH", "SHRINE", "SAND", "HOUSE", "WELL", "TOWN", "WALL"]
enum T { GRASS, TALL, WATER, TREE, ROCK, PATH, SHRINE, SAND, HOUSE, WELL, TOWN, WALL }

var game: Dictionary = {}
var world: Dictionary = {}
var map_w := 0
var map_h := 0
var tiles := PackedInt32Array()


func _ready() -> void:
	game = _load_json("res://data/game_data.json")
	world = _load_json("res://data/world.json")
	map_w = int(world.w)
	map_h = int(world.h)
	tiles.resize(map_w * map_h)
	for y in map_h:
		var row: Array = world.map[y]
		for x in map_w:
			tiles[y * map_w + x] = int(row[x])


func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Could not parse %s" % path)
		return {}
	return parsed


func tile(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= map_w or y >= map_h:
		return T.TREE
	return tiles[y * map_w + x]


func in_town(x: int, y: int) -> bool:
	var t: Dictionary = world.town
	return x >= int(t.x0) and x <= int(t.x1) and y >= int(t.y0) and y <= int(t.y1)


func npc_at(x: int, y: int) -> Dictionary:
	for n in world.npcs:
		if int(n.x) == x and int(n.y) == y:
			return n
	return {}


## Damage multiplier of a move of nature `attacker` against a dragon of nature `defender`.
func eff(attacker: String, defender: String) -> float:
	var row: Dictionary = game.chart.get(attacker, {})
	return float(row[defender]) if row.has(defender) else 1.0


func nature_color(nature: String) -> Color:
	return Color.html(game.natures.get(nature, "#cccccc"))


func species(id: String) -> Dictionary:
	return game.species.get(id, {})


## Pick a wild species, weighted by each species' spawn weight `w`.
func pick_wild_species(rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for id in game.species:
		total += float(game.species[id].get("w", 0))
	var r := rng.randf() * total
	for id in game.species:
		r -= float(game.species[id].get("w", 0))
		if r <= 0.0:
			return id
	return game.species.keys()[0]
