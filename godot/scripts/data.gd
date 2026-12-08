extends Node
## Static game data.
## data/game_data.json: natures, nature chart, moves, species, classes, gear names.
## data/world.json: the outdoor area: houses, NPCs, shrines, chests, gems, pickups, wild beasts, and "map".
## data/interiors.json: rooms you can walk into (each with its own map, furniture notes, villagers or pets).
## data/maps/*.txt: the tiles, one character each (legend in LEGEND and at the top of each map file).
## `world` always holds the area the hero is in now; load_area() switches it.

enum T {
	GRASS, TALL, WATER, TREE, ROCK, PATH, SHRINE, SAND, HOUSE, WELL, TOWN, WALL, CASTLE,
	# inside buildings
	FLOOR, IWALL, EXIT, RUG, BED, TABLE, CHAIR, SHELF, POTIONS, FIREPLACE, BARREL, CRATE, PLANT, COUNTER,
	SEAT, SMALLTABLE, KEG, TRUNK, CANDLES, STAIRS_UP, STAIRS_DOWN,
}
## Tiles drawn as furniture inside rooms (solid; can have a "note" to look at).
const FURNITURE := [T.BED, T.TABLE, T.CHAIR, T.SHELF, T.POTIONS, T.FIREPLACE, T.BARREL, T.CRATE, T.PLANT, T.COUNTER,
	T.SEAT, T.SMALLTABLE, T.KEG, T.TRUNK, T.CANDLES]
const OUTDOOR := "first_area"
## Characters used in the text maps (data/maps/*.txt).
const LEGEND := {
	".": T.GRASS, ",": T.TALL, "~": T.WATER, "T": T.TREE, "R": T.ROCK, "=": T.PATH,
	"S": T.SHRINE, ":": T.SAND, "H": T.HOUSE, "O": T.WELL, "+": T.TOWN, "#": T.WALL, "C": T.CASTLE,
	"_": T.FLOOR, "X": T.IWALL, "D": T.EXIT, "r": T.RUG, "b": T.BED, "t": T.TABLE, "h": T.CHAIR,
	"k": T.SHELF, "q": T.POTIONS, "f": T.FIREPLACE, "u": T.BARREL, "x": T.CRATE, "p": T.PLANT, "n": T.COUNTER,
	"c": T.SEAT, "y": T.SMALLTABLE, "g": T.KEG, "w": T.TRUNK, "l": T.CANDLES, "^": T.STAIRS_UP, "v": T.STAIRS_DOWN,
}

var game: Dictionary = {}
var world: Dictionary = {}  # the current area (outdoors or a room)
var area := ""  # its id: OUTDOOR or a key of interiors
var outdoor: Dictionary = {}
var interiors: Dictionary = {}
var map_w := 0
var map_h := 0
var tiles := PackedInt32Array()
var _nature: Dictionary = {}


## Pictures baked from 3D nature models (see tools/nature_bake; now the kit's CommonTree_1 with
## livelier colours, seen from three sides): name -> {kind, iso: {tex, w, h, ax, ay, scale}, side: {...}}.
## (ax, ay) is the foot point in the picture; draw it at `scale`. Empty if data/nature.json is
## missing (the map then draws its own trees and battles show no tree line).
func nature() -> Dictionary:
	if _nature.is_empty() and FileAccess.file_exists("res://data/nature.json"):
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/nature.json"))
		if d is Dictionary:
			for name in d:
				for view in ["iso", "side"]:
					if d[name].has(view):
						d[name][view]["tex"] = load(d[name][view].file)
				for fr in d[name].get("open", []):  # a chest's lid opening, frame by frame (map view)
					fr["tex"] = load(fr.file)
			_nature = d
	return _nature


func _ready() -> void:
	game = _load_json("res://data/game_data.json")
	outdoor = _load_json("res://data/world.json")
	interiors = _load_json("res://data/interiors.json")
	load_area(OUTDOOR)


## Make `world` and the tiles those of area `id` (OUTDOOR, or a room from interiors.json).
func load_area(id: String) -> void:
	if id != OUTDOOR and interiors.has(id):
		world = interiors[id]
		for k in ["npcs", "boxes", "gems", "finds", "shrines", "houses"]:
			if not world.has(k):
				world[k] = []
		world.start = {"x": world.spawn[0], "y": world.spawn[1]}
		area = id
	else:
		world = outdoor
		area = OUTDOOR
	_load_map(world.map)


## The outdoor shrine with this "id" (saved as last_shrine, where you wake up after losing), or the
## "first_shrine" if there is none (a shrine that was removed from the map: owner, 2026-12-08).
func shrine(id: int) -> Dictionary:
	var first: Dictionary = {}
	for sh in outdoor.shrines:
		if int(sh.id) == id:
			return sh
		if int(sh.id) == int(outdoor.get("first_shrine", -1)):
			first = sh
	return first if not first.is_empty() else outdoor.shrines[0]


func is_indoors() -> bool:
	return area != OUTDOOR


## Read a text map (see data/maps/first_area.txt for the legend). Lines starting with ';' are comments.
func _load_map(path: String) -> void:
	var rows: Array[String] = []
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var l := line.strip_edges(false, true)  # drop trailing spaces and \r
		if l == "" or l.begins_with(";"):
			continue
		rows.append(l)
	map_h = rows.size()
	map_w = rows[0].length() if map_h > 0 else 0
	tiles.resize(map_w * map_h)
	for y in map_h:
		var row := rows[y]
		if row.length() != map_w:
			push_error("%s: row %d is %d tiles long, expected %d" % [path, y, row.length(), map_w])
		for x in map_w:
			var c := row[x] if x < row.length() else "T"
			if not LEGEND.has(c):
				push_error("%s: unknown tile '%s' at x %d, y %d" % [path, c, x, y])
			tiles[y * map_w + x] = LEGEND.get(c, T.GRASS)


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
	if not world.has("town"):
		return false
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
