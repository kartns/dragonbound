extends Node2D
## The isometric overworld: draws the island in code (no sprites yet),
## moves the hero tile by tile and rolls wild encounters in tall grass.
##
## Drawing is cached: the ground is one layer and the props are grouped by depth
## (one layer per diagonal row), each built once and sent to the GPU as a single
## triangle batch (see geo.gd). Only the people are redrawn every frame. A Y-sorted
## parent keeps the hero behind trees and walls and inside tall grass. Water, grass
## and shrines animate in shaders/world_anim.gdshader.

signal message(text: String)
signal moved
signal encounter
signal npc_talk(npc: Dictionary)  # the action button was pressed facing a villager
signal say(who: String, lines: Array)  # show these lines in the dialogue box (doors, notes, the castle gate)
signal travel(area: String, spawn: Vector2i, face: Vector2i)
signal meteor_touch  # the action button was pressed facing the fallen star (main.gd runs the scene)
signal meteor_cracked  # the fallen star has split open and the eggs are showing
signal gate_stop(gate: Vector2i)  # before his blessing the hero tried to leave town (main.gd: a guard stops him)
signal ambushed(npc: Dictionary)  # a trainer saw the hero, walked up and wants to fight now  # go through a door; main.gd fades and calls enter_area()

const D := preload("res://scripts/data.gd")
const Art := preload("res://scripts/art.gd")
const Rules := preload("res://scripts/rules.gd")
const Pal := preload("res://scripts/palette.gd")  # the game's colours
const Ambient := preload("res://scripts/ambient.gd")
const DayNight := preload("res://scripts/daynight.gd")
const AMBIENT := true  # ambient life outdoors: birds, butterflies, smoke, leaves, rings (false: none)
var ambient: Node2D = null
var daynight = null  # the clock, the light over the map, the shadows and the lamps (daynight.gd)
var shadow_pics: Array = []  # [texture, Rect2, foot y]: big pictures that cast a shadow (houses, the castle)
const Geo := preload("res://scripts/geo.gd")
const Layer := preload("res://scripts/layer.gd")
const Beast3D := preload("res://scripts/beast3d.gd")
const ANIM_SHADER := preload("res://shaders/world_anim.gdshader")
const GRASS_SHADER := preload("res://shaders/grass_sway.gdshader")
const WATER_SHADER := preload("res://shaders/water_tiles.gdshader")
const LAKE_SHADER := preload("res://shaders/lake.gdshader")
const TOWN_SHADER := preload("res://shaders/town_ground.gdshader")
const FIRE_SHADER := preload("res://shaders/map_fire.gdshader")
const WATERFALL_SHADER := preload("res://shaders/waterfall.gdshader")
const WHITE_TREE := "cenji/HERO_01_AncientTree_White@0"  # the big white tree (world.json "white_tree")
const WATER_SHEET := "res://art/water/water_16x16_5frames.png"  # Super Retro World water animation (credit in README)
const TW := 64.0
const TH := 32.0
const STEP_TIME := 0.16
const RUN_STEP_TIME := 0.12  # while the B button is held (main.gd sets `running`; owner: 0.09 was "too quick")
const ENCOUNTER_CHANCE := 0.13
const BLOCKING := [
	D.T.TREE, D.T.ROCK, D.T.WATER, D.T.HOUSE, D.T.WELL, D.T.WALL, D.T.CASTLE, D.T.SHRINE,
	D.T.IWALL, D.T.EXIT, D.T.BED, D.T.TABLE, D.T.CHAIR, D.T.SHELF, D.T.POTIONS, D.T.FIREPLACE,
	D.T.BARREL, D.T.CRATE, D.T.PLANT, D.T.COUNTER,
	D.T.SEAT, D.T.SMALLTABLE, D.T.KEG, D.T.TRUNK, D.T.CANDLES, D.T.STAIRS_UP, D.T.STAIRS_DOWN,
]
# Animation ids for world_anim.gdshader, stored in UV.x.
const A_WATER := 2.0
const A_WAVE := 3.0
const A_GRASS := 4.0
const A_BOB := 5.0
const A_CRYSTAL := 6.0
const A_GLOW := 7.0

var t := 0.0
var rng := RandomNumberGenerator.new()
# Hero: current tile, tile moving from/to, progress of the current step, queued path.
var px := 0
var py := 0
var from := Vector2i.ZERO
var to := Vector2i.ZERO
var prog := 1.0
var path: Array[Vector2i] = []
var hero_f := Vector2.ZERO  # where the hero is, in tiles: between two tiles during a step, anywhere with the stick
var step_from := Vector2.ZERO  # where the current step started (hero_f), so a step can begin off a tile's middle
## main.gd's analogue stick (phones): its `vec` (a screen direction, length 0..1) walks the hero freely,
## at any angle and at a speed that follows how far it is pushed (`_free_move`); null without one.
var stick: Node = null
var free_moving := false  # walking with the stick this frame
const HERO_R := 0.28  # half the hero's footprint, in tiles, for walking with the stick
const STICK_SLOW := 0.35  # the walking speed just past the stick's dead zone, as a share of full speed
const MOVE_ACCEL := 0.12  # stick walking: seconds from standing to full speed (and to swing round to a new way) ...
const MOVE_BRAKE := 0.09  # ... and from full speed to a stop when the stick is let go
var hero_vel := Vector2.ZERO  # stick walking: the hero's velocity, in tiles a second
var active := false
var running := false  # the B button is held: steps take RUN_STEP_TIME
var talking := false  # a conversation is open (main.gd): the hero's model gestures as he talks
var hero_lift := 0.0  # px the hero is drawn above his tile (lying on his bed as the story starts)
var hero_depth_k := 0.0  # added to the hero's draw depth (on the bed: drawn after it)
var asleep := 0.0  # > 0: Zzz rise over the sleeping hero (their strength)
var tap_walk := true  # tapping a tile walks there (off with the touch pad)
var pending_face := Vector2i(-1, -1)  # after a tap on a thing: turn to face it on arrival
var things := {}  # Vector2i -> {kind: npc / chest / gem / find / shrine, ...}; see refresh_things()
var cooldown := 0
## The tile in front of the hero, for the action button and talking: always one of the four sides.
var facing := Vector2i(0, 1):
	set(v):
		facing = v
		look = Vector2(v)
var look := Vector2(0, 1)  # the way the hero's body points: a diagonal, or any angle with the stick
var step_k := 1.0  # this step's length in tiles (1.41 for a diagonal), so diagonal steps are not faster

# Cached drawing
var anim_mat := ShaderMaterial.new()
var props: Node2D  # Y-sorted: prop rows, houses, villagers, hero
var rows := {}  # depth key (depth * 10, rounded) -> Layer
var row_paint := {}  # depth key -> Array of Callable(g: Geo)
var sprite_paint := {}  # depth key -> Array of [Texture2D, Rect2]: baked tree pictures
var grass_paint := {}  # depth key -> Array of [Texture2D, Rect2]: tall-grass pictures (they sway)
var grass_mat := ShaderMaterial.new()
var road_pieces := {}  # Vector2i -> picture name: road tiles drawn with the pack's path pieces
var flat_paint: Array = []  # [Texture2D, Rect2]: ground patches, then road pieces, flat on the ground
var decor := {}  # Vector2i -> Array of [picture name, foot offset, scale]: flowers, plants, mushrooms, stumps, logs
var campfires: Array = []  # [depth, screen point, seed] of each shrine's campfire; + [out] for a room's hearth
var meteor_layer: Node2D = null  # the fallen star outside the west gate (world.json "meteor")
var meteor_crack := -1.0  # seconds since it began to crack open (crack_meteor), -1 when not cracking
const METEOR_CRACK_T := 1.4  # it shakes harder and glows brighter, then splits open
const METEOR_SHOW_T := 0.8  # the flash fades and the eggs show before main.gd's egg page opens
## Where each egg lies in the open meteor (map px from its foot), back one first; species -> picture.
const EGGS := [["shadepaw", "meteor/EggDark@0", Vector2(0, -5)], ["emberpup", "meteor/EggFire@0", Vector2(-12, 1)], ["galefinch", "meteor/EggWind@0", Vector2(12, 1)]]
var chest_layers: Array = []  # layers drawing the chests' pictures (redrawn when one is opened)
var chest_layer_of := {}  # chest id -> its picture layer
var chest_anim := {}  # chest id -> seconds since it was opened, while its lid swings open
const CHEST_FRAME_T := 0.07  # seconds per frame of a lid opening
var wall_pics: Array = []  # [depth, Texture2D, Rect2]: the town wall's pictures (Kenney Castle Kit), one per tile
var see_through: Array = []  # [layer, Rect2, depth]: tall pictures that turn see-through when the hero is behind them
var decor_solid := {}  # Vector2i -> true: tiles with a stump or a log (you walk around them)
var npc_layers: Array = []  # [layer, npc] pairs
var hero_layer: Node2D
var hero3d: Beast3D  # the hero's 3D model (class "model" in game_data.json) seen from the map's angle
const HERO_PX_PER_M := 44.0  # map pixels per metre for the hero model (a person is about 40 px tall)
var bubble_layer: Node2D  # speech bubbles, drawn above everything

# Villagers at runtime: npc id -> {npc, pos, from, prog, facing, home, radius, step, wait,
# bark_t, bark, bark_left}. Villagers with "wander" in world.json stroll around their home tile.
var npcs := {}
var occupied := {}  # tile -> npc id: the tile a walking villager is just leaving
var talking_id := ""  # the villager in a conversation with the hero (stands still, faces the hero)
var knocks := {}  # door or gate key -> how many times it was knocked on (cycles their answers)
var door_fronts := {}  # tiles right in front of a house door: wandering villagers never stop there

# Before a wild encounter the grass rustles: first on a tile next to the hero (something is
# coming), then under the hero, with leaves flying and a "!" over the hero's head.
const RUSTLE_TIME := 1.2
var rustle := {}  # while playing: {t, near: Vector2i (or -1, -1), here: Vector2i}
var rustle_layers: Array = []  # two layers, placed at the rustling tiles' depth

# Hidden pickups (gems, materials): invisible until the hero is this close, then their spot shines.
const SHINE_RANGE := 4.0
var shine_layers: Array = []  # [layer, pickup] pairs

# Trainers with "sight" in world.json watch the direction in "face". If the hero steps into their
# line of sight (clear tiles, up to "sight" away) and has not beaten them yet, they shout "!",
# walk up to the hero and start a duel without asking.
const AMBUSH_ALERT := 0.7
const AMBUSH_STEP := 0.22
var ambush := {}  # while it plays: {id, t, steps}
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


func _ready() -> void:
	rng.randomize()
	anim_mat.shader = ANIM_SHADER
	_reset_npcs()
	_build_layers()
	sync_from_state()


func sync_from_state() -> void:
	# The save says which area the hero is in (outdoors or a room); load it if it changed.
	var want: String = Game.state.get("area", D.OUTDOOR)
	if want != Data.area:
		Data.load_area(want)
		_rebuild_layers()
	_reset_npcs()
	refresh_things()
	var s0: Dictionary = Data.world.start
	px = int(Game.state.get("px", s0.x))
	py = int(Game.state.get("py", s0.y))
	if not walkable(px, py):
		var s: Dictionary = Data.world.start
		px = int(s.x)
		py = int(s.y)
	from = Vector2i(px, py)
	to = from
	prog = 1.0
	hero_f = Vector2(px, py)
	step_from = hero_f
	free_moving = false
	hero_vel = Vector2.ZERO
	path.clear()
	pending_face = Vector2i(-1, -1)
	# A loaded or new game has its own opened chests and collected pickups.
	for layer in rows.values():
		layer.queue_redraw()
	for layer in chest_layers:
		layer.queue_redraw()


func teleport(x: int, y: int) -> void:
	Game.state.px = x
	Game.state.py = y
	sync_from_state()


## Go to another area (a room, or back outdoors), standing on `spawn` and facing `face`.
func enter_area(area_id: String, spawn: Vector2i, face: Vector2i) -> void:
	Game.state.area = area_id
	Game.state.px = spawn.x
	Game.state.py = spawn.y
	sync_from_state()
	facing = face
	Game.save_game()


func _rebuild_layers() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	rows.clear()
	row_paint.clear()
	sprite_paint.clear()
	grass_paint.clear()
	npc_layers.clear()
	shine_layers.clear()
	_clear_scene()
	_reset_npcs()
	_build_layers()


# ---------- coordinates ----------

## Where a point of the map (tile coordinates, may be fractional) is on screen, raised by the ground's
## height there, so everything on a raised level (ground, props, people) is drawn up there.
func iso(x: float, y: float) -> Vector2:
	return iso_flat(x, y) - Vector2(0, height_at(x, y))


## The same without the height (as if the whole map were flat).
func iso_flat(x: float, y: float) -> Vector2:
	return Vector2((x - y) * TW / 2.0, (x + y) * TH / 2.0)


# ---------- levels and stairs (owner: a second level of height, opened by a stone staircase) ----------
# world.json "heights" names a text map the size of the tile map: a digit is a tile's level (0 is the
# ground; "." also means 0), "/" a stone staircase. Raised tiles have flat tops LEVEL_H pixels up per
# level, with cliff walls where they drop; you only get up or down by a staircase, which climbs toward
# its higher neighbour.
const LEVEL_H := 30.0
var levels := {}  # Vector2i -> level (> 0)
var stairs := {}  # Vector2i -> the direction it climbs (toward the higher neighbour)


func _load_levels() -> void:
	levels.clear()
	stairs.clear()
	var path: String = Data.world.get("heights", "") if Data.area == D.OUTDOOR else ""
	if path == "" or not FileAccess.file_exists(path):
		return
	var y := 0
	for line in FileAccess.get_file_as_string(path).split("\n"):
		line = line.strip_edges(false, true)
		if line.begins_with(";") or line == "":
			continue
		for x in line.length():
			var ch := line[x]
			if ch == "/":
				stairs[Vector2i(x, y)] = Vector2i.ZERO
			elif ch.is_valid_int() and int(ch) > 0:
				levels[Vector2i(x, y)] = int(ch)
		y += 1
	for st in stairs.keys():  # a staircase climbs toward its highest neighbour
		var best := Vector2i.ZERO
		var best_level := 0
		for d in DIRS:
			var l: int = levels.get(st + d, 0)
			if l > best_level:
				best_level = l
				best = d
		stairs[st] = best


## The baked staircase picture (KayKit Dungeon Pack "stairs") that climbs the way this stair does, or "".
func _stair_picture(t: Vector2i) -> String:
	if not stairs.has(t):
		return ""
	var up: Vector2i = stairs[t]
	for n in _nature_kind("stairs"):
		var c: Array = Data.nature()[n].get("climb", [])
		if c.size() == 2 and Vector2i(int(c[0]), int(c[1])) == up:
			return n
	return ""


func level_of(t: Vector2i) -> int:
	return levels.get(t, 0)


## The ground's height at the middle of a tile, in pixels (a staircase: half way up).
func tile_height(t: Vector2i) -> float:
	if stairs.has(t):
		return LEVEL_H * maxf(float(level_of(t + stairs[t])) - 0.5, 0.0)
	return LEVEL_H * level_of(t)


## The ground's height anywhere (tile coordinates, may be fractional): between tile middles it blends
## from one tile to the next, so someone walking up a staircase rises smoothly.
func height_at(x: float, y: float) -> float:
	if levels.is_empty():
		return 0.0
	var x0 := floori(x)
	var y0 := floori(y)
	var fx := x - x0
	var fy := y - y0
	var h00 := tile_height(Vector2i(x0, y0))
	var h10 := tile_height(Vector2i(x0 + 1, y0)) if fx > 0.0 else h00
	var h01 := tile_height(Vector2i(x0, y0 + 1)) if fy > 0.0 else h00
	var h11 := tile_height(Vector2i(x0 + 1, y0 + 1)) if fx > 0.0 and fy > 0.0 else h00
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fy)


## Can someone step from tile a to its neighbour b? Same level, or by a staircase.
func level_ok(a: Vector2i, b: Vector2i) -> bool:
	if stairs.has(a) or stairs.has(b):
		var st: Vector2i = a if stairs.has(a) else b
		var other: Vector2i = b if st == a else a
		# a staircase joins the ground at its foot and sides and the level it climbs to at its top
		return level_of(other) == 0 or other == st + stairs[st]
	return level_of(a) == level_of(b)


func can_step(a: Vector2i, b: Vector2i) -> bool:
	return walkable(b.x, b.y) and level_ok(a, b)


# ---------- the prologue: no beast yet ----------
# Until he has a beast of his own the hero keeps out of the tall grass outside the town (the wild
# beasts live there). Only his own steps check this, so the map's layout (which uses can_step) is
# the same before and after.
var grass_note_t := -99.0


func barred(b: Vector2i) -> bool:
	if not Game.state.has("party") or not Game.party().is_empty():
		return false
	return Data.area == D.OUTDOOR and Data.tile(b.x, b.y) == D.T.TALL and not Data.in_town(b.x, b.y)


## Before his blessing the hero may not leave town: the town's gates are shut to him (from inside).
func gate_barred(a: Vector2i, b: Vector2i) -> bool:
	return Data.area == D.OUTDOOR and Game.state.get("flags", {}).has("prologue") \
		and Data.in_town(a.x, a.y) and not is_gate(a.x, a.y) and is_gate(b.x, b.y)


var gate_note_t := -99.0


## can_step for the hero himself; `note` says why when the tall grass stops him.
func hero_can_step(a: Vector2i, b: Vector2i, note := true) -> bool:
	if not can_step(a, b):
		return false
	if gate_barred(a, b):
		if note and active and t - gate_note_t > 4.0:
			gate_note_t = t
			gate_stop.emit(b)
		return false
	if barred(b):
		if note and t - grass_note_t > 5.0:
			grass_note_t = t
			message.emit("The tall grass rustles with wild beasts. Better not go in without a beast of your own.")
		return false
	return true


func screen_to_tile(p: Vector2) -> Vector2i:
	var a := p.x / (TW / 2.0)
	var b := p.y / (TH / 2.0)
	var t := Vector2i(roundi((a + b) / 2.0), roundi((b - a) / 2.0))
	if levels.is_empty():
		return t
	# on a hill the tile is drawn higher: look again with the height of the first guess
	b = (p.y + height_at(t.x, t.y)) / (TH / 2.0)
	return Vector2i(roundi((a + b) / 2.0), roundi((b - a) / 2.0))


func player_tile_f() -> Vector2:
	return hero_f


func player_screen_pos() -> Vector2:
	var p := player_tile_f()
	return iso(p.x, p.y) - Vector2(0, hero_lift)


func walkable(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= Data.map_w or y >= Data.map_h:
		return false
	var p := Vector2i(x, y)
	if Data.tile(x, y) in BLOCKING and not jetty.has(p):
		return false
	return not things.has(p) and not occupied.has(p) and not decor_solid.has(p)


# ---------- things you can use (villagers, chests, gems, materials, shrines) ----------
# Nothing happens by walking onto them: they are solid, and you face one and press the
# action button (Space / E / Enter, or the on-screen button).

## Rebuild the map of usable things from the world data and what the save has already taken.
func refresh_things() -> void:
	things.clear()
	var st := Game.state
	for id in npcs:
		things[npcs[id].pos] = {"kind": "npc", "npc": npcs[id].npc}
	for b in Data.world.boxes:
		if not (int(b.id) in st.get("opened", [])):
			things[Vector2i(int(b.x), int(b.y))] = {"kind": "chest", "box": b}
		elif _chest_picture(b) != "":  # an opened chest stays there, open and empty (still solid)
			things[Vector2i(int(b.x), int(b.y))] = {"kind": "chest_open", "box": b}
	for g in Data.world.gems:
		if not (int(g.id) in st.get("collected", [])):
			things[Vector2i(int(g.x), int(g.y))] = {"kind": "gem", "gem": g}
	for f in Data.world.finds:
		if not (int(f.id) in st.get("found", [])):
			things[Vector2i(int(f.x), int(f.y))] = {"kind": "find", "find": f}
	for i in Data.world.shrines.size():
		var sh: Dictionary = Data.world.shrines[i]
		things[Vector2i(int(sh.x), int(sh.y))] = {"kind": "shrine", "id": int(sh.id)}
	# House doors: one tile of the front row (door_tile()); stand right in front of it to use it.
	door_fronts.clear()
	for h in Data.world.houses:
		var dt := door_tile(h)
		door_fronts[dt + Vector2i(0, 1)] = true
		if h.has("entry"):
			things[dt] = {"kind": "door", "house": h}
	if Data.world.has("meteor") and star_down():
		things[meteor_tile()] = {"kind": "meteor"}
	if Data.world.has("castle") and Data.world.castle.has("gate"):
		var cs: Dictionary = Data.world.castle
		things[Vector2i(int(cs.x) + int(cs.w) / 2, int(cs.y) + int(cs.d) - 1)] = {"kind": "gate", "gate": cs.gate}
	# Inside rooms: the doorway out, and furniture that has a note to look at.
	if Data.is_indoors():
		var notes: Dictionary = Data.world.get("notes", {})
		for y in Data.map_h:
			for x in Data.map_w:
				var tl := Data.tile(x, y)
				if tl == D.T.EXIT:
					things[Vector2i(x, y)] = {"kind": "exit"}
				elif tl == D.T.STAIRS_UP and Data.world.has("up"):  # to the room upstairs
					things[Vector2i(x, y)] = {"kind": "up"}
				elif tl == D.T.STAIRS_DOWN and Data.world.has("down"):
					things[Vector2i(x, y)] = {"kind": "down"}
				elif tl in D.FURNITURE:
					var ch := _char_of(tl)
					if notes.has(ch):
						things[Vector2i(x, y)] = {"kind": "note", "lines": notes[ch]}


## The house tile with the door: front row (y + 1), column x + 1 (the right one of a 2-wide house,
## the middle of a 3-wide one), unless the house sets "door_dx".
func door_tile(h: Dictionary) -> Vector2i:
	return Vector2i(int(h.x) + int(h.get("door_dx", 1)), int(h.y) + 1)


func _char_of(tl: int) -> String:
	for ch in D.LEGEND:
		if D.LEGEND[ch] == tl:
			return ch
	return ""


## The thing on the tile the hero faces, or {}.
func front_thing() -> Dictionary:
	if prog < 1.0:
		return {}
	return things.get(Vector2i(px, py) + facing, {})


## What the action button would do right now ("Talk", "Open"...), or "" if nothing is in front.
func action_label() -> String:
	var th := front_thing()
	match th.get("kind", ""):
		"npc":
			return "Pet" if th.npc.has("beast") else "Talk"
		"door":
			return "Enter" if th.house.entry.type == "enter" else "Knock"
		"gate":
			return "Knock"
		"note":
			return "Look"
		"exit":
			return "Leave"
		"up":
			return "Go up"
		"down":
			return "Go down"
		"chest":
			return "Open"
		"chest_open", "meteor":
			return "Look"
		"gem", "find":
			return "Pick up"
		"shrine":
			return "Pray"
	return ""


func interact() -> void:
	if not active:
		return
	var th := front_thing()
	if th.is_empty():
		return
	var st := Game.state
	match th.kind:
		"npc":
			npc_talk.emit(th.npc)
			return
		"door":
			var dr: Dictionary = th.house.entry
			if dr.type == "enter":
				if dr.has("greet"):
					message.emit("%s: %s" % [dr.get("who", ""), dr.greet[0]])
				var room: Dictionary = Data.interiors[dr.to]
				travel.emit(dr.to, Vector2i(int(room.spawn[0]), int(room.spawn[1])), Vector2i(0, -1))
			else:
				say.emit(dr.get("who", "Someone inside"), ["*knock knock*"] + _next_answer("h%d_%d" % [int(th.house.x), int(th.house.y)], dr.lines))
			return
		"gate":
			say.emit(th.gate.get("who", ""), ["*knock knock*"] + _next_answer("gate", th.gate.lines))
			return
		"note":
			say.emit("", th.lines)
			return
		"exit":
			var back: Array = Data.world.back
			travel.emit(D.OUTDOOR, Vector2i(int(back[0]), int(back[1])), Vector2i(0, 1))
			return
		"up", "down":  # interiors.json "up" / "down": {to, spawn, face}
			var link: Dictionary = Data.world[th.kind]
			var fc: Array = link.get("face", [0, 1])
			travel.emit(String(link.to), Vector2i(int(link.spawn[0]), int(link.spawn[1])), Vector2i(int(fc[0]), int(fc[1])))
			return
		"chest_open":
			message.emit("The chest is open and empty.")
			return
		"meteor":
			meteor_touch.emit()
			return
		"chest":
			var b: Dictionary = th.box
			if b.lock and int(st.keys) <= 0:
				message.emit("A locked chest. You need a key.")
				return
			if b.lock:
				st.keys = int(st.keys) - 1
			st.opened.append(int(b.id))
			chest_anim[int(b.id)] = 0.0  # the lid swings open (_update_chest_anim)
			_hero_gesture("Open")
			var it := {"k": b.k, "el": b.el, "t": int(b.tier)}
			st.items.append(it)
			message.emit("%s: %s %s!" % ["Unlocked the chest" if b.lock else "Opened the chest", Rules.item_name(it), Rules.stars(it)])
			_redraw_pickup_row(b)
		"gem":
			st.collected.append(int(th.gem.id))
			st.stones = int(st.stones) + 2
			message.emit("Found 2 binding stones!")
			_hero_gesture("PickUp")
		"find":
			var f: Dictionary = th.find
			st.found.append(int(f.id))
			st.mats[f.el] = int(st.mats.get(f.el, 0)) + 1
			message.emit("Found %s!" % Data.game.mat_names[f.el])
			_hero_gesture("PickUp")
		"shrine":
			var si: int = th.id  # saved by id, so removing a shrine does not move the others
			Game.heal_all()
			_hero_gesture("Pray")
			if int(st.stones) < 5:
				st.stones = 5
			var fresh := int(st.last_shrine) != si
			st.last_shrine = si
			if Game.party().is_empty():
				message.emit("The fire's warmth settles over you. You feel rested.")
			else:
				message.emit("The shrine restores your beasts. You will return here if all of them faint." if fresh else "The shrine restores your beasts.")
	refresh_things()
	Game.save_game()
	moved.emit()  # refreshes the HUD counters


## The hero's 3D model acts out what he just did (a clip from hero_rig.py; nothing without a model).
func _hero_gesture(clip: String) -> void:
	if hero3d:
		hero3d.gesture(clip)


## Doors answer in turn: the first knock gets the first answer, then the next, and so on.
func _next_answer(key: String, answers: Array) -> Array:
	var n: int = knocks.get(key, 0)
	knocks[key] = n + 1
	return answers[n % answers.size()]


func _redraw_pickup_row(o: Dictionary) -> void:
	var key := _key(float(o.x) + float(o.y) + 0.3)
	if rows.has(key):
		rows[key].queue_redraw()
	for l in chest_layers:
		l.queue_redraw()


# ---------- villagers: walking, turning to the hero, speech bubbles ----------

func _reset_npcs() -> void:
	npcs.clear()
	occupied.clear()
	talking_id = ""
	for n in Data.world.npcs:
		if int(n.x) < 0:
			continue
		var home := Vector2i(int(n.x), int(n.y))
		if n.has("prologue_at") and Game.state.get("flags", {}).has("prologue"):
			home = Vector2i(int(n.prologue_at[0]), int(n.prologue_at[1]))  # Elder Maren waits at the shrine
		var step := float(n.get("step", 0.5))
		npcs[n.id] = {
			"npc": n, "pos": home, "from": home, "prog": 1.0, "home": home,
			"facing": Vector2i(int(n.face[0]), int(n.face[1])) if n.has("face") else Vector2i(0, 1),
			"radius": int(n.get("wander", 0)), "step": step, "wait": rng.randf_range(0.5, 3.0),
			"bark_t": rng.randf_range(3.0, 12.0), "bark": "", "bark_left": 0.0,
			"route": [],
		}
	if crowd_gathered():  # the star has fallen: the town stands round it until the eggs are gone
		for c in crowd():
			if not npcs.has(c[0]):
				continue
			var s: Dictionary = npcs[c[0]]
			var spot := Vector2i(int(c[1]), int(c[2]))
			s.pos = spot
			s.from = spot
			s.home = spot
			s.radius = 0
			s.facing = _card(Vector2(meteor_tile() - spot))


func _npc_tile_f(s: Dictionary) -> Vector2:
	if s.is_empty():
		return Vector2.ZERO
	return Vector2(s.from).lerp(Vector2(s.pos), s.prog)


## Called by main.gd when a conversation starts and ends.
func begin_talk(id: String) -> void:
	talking_id = id
	if npcs.has(id):
		npcs[id].bark_left = 0.0


func end_talk() -> void:
	talking_id = ""


func _update_npcs(delta: float) -> void:
	var hero := Vector2i(px, py)
	var showing := 0
	for id in npcs:
		if npcs[id].bark_left > 0.0:
			showing += 1
	for id in npcs:
		var s: Dictionary = npcs[id]
		# speech bubbles: now and then, when the hero is close by
		if s.bark_left > 0.0:
			s.bark_left -= delta
		else:
			s.bark_t -= delta
			if s.bark_t <= 0.0:
				s.bark_t = rng.randf_range(8.0, 18.0)
				var dd: Dictionary = Data.game.get("dialogue", {}).get(id, {})
				var barks: Array = dd.get("barks", [])
				if dd.has("prologue_barks") and Game.state.flags.has("prologue"):
					barks = dd.prologue_barks  # before the blessing: they greet him as one of their own
				if dd.has("beaten_barks") and Game.state.flags.has("won_" + String(id)):
					barks = dd.beaten_barks  # a beaten trainer no longer asks for a duel
				if crowd_gathered() and in_crowd(id):
					barks = Data.game.prologue.get("crowd_barks", barks)
				var dist: int = absi(s.pos.x - hero.x) + absi(s.pos.y - hero.y)
				if active and not barks.is_empty() and dist <= 8 and showing < 2 and id != talking_id:
					s.bark = String(barks[rng.randi() % barks.size()]).replace("{name}", String(Game.hero().get("name", "")))
					s.bark_left = 2.8
					showing += 1
		# walking
		if s.prog < 1.0:
			var left: float = s.prog + delta / s.step - 1.0
			s.prog = minf(1.0, s.prog + delta / s.step)
			if s.prog >= 1.0:
				occupied.erase(s.from)
				s.from = s.pos
				# on a stroll, step on at once so the walk does not hitch from tile to tile
				if not s.route.is_empty() and id != talking_id and _npc_can_step(s, s.route[0]):
					_npc_step(id, s, s.route.pop_front())
					s.prog = clampf(left, 0.0, 0.5)
			continue
		if s.get("go", false):  # on the way to the fallen star, or home again
			_npc_go(id, s, delta)
			continue
		var d: Vector2i = hero - s.pos
		var next_to_hero := absi(d.x) + absi(d.y) == 1
		if id == talking_id or next_to_hero:
			# stand still and turn toward the hero while they are next to you
			if next_to_hero:
				s.facing = d
			s.route.clear()
			s.wait = maxf(s.wait, 1.0)
			continue
		if s.radius <= 0:
			if s.npc.has("face") and ambush.get("id", "") != id:
				s.facing = _watch_dir(s)  # look back at the road once the hero has gone
			continue
		s.wait -= delta
		if s.wait > 0.0:
			continue
		if not s.route.is_empty():
			# on a stroll: walk on to the next tile without stopping
			var n: Vector2i = s.route[0]
			if _npc_can_step(s, n):
				s.route.pop_front()
				_npc_step(id, s, n)
			else:
				s.route.clear()  # someone in the way: stop and think again
				s.wait = rng.randf_range(0.6, 1.6)
			continue
		# plan the next stroll: a spot a few tiles away within the villager's range
		var child := float(s.npc.get("pal", {}).get("k", 1.0)) < 0.9
		s.wait = rng.randf_range(1.2, 3.5) if child else rng.randf_range(2.5, 7.0)
		var route := _npc_route(s)
		if not route.is_empty():
			s.route = route
			s.facing = route[0] - s.pos  # turn first, then set off
			s.wait = 0.25


## Moves villager `id` one tile on to `n`.
func _npc_step(id: String, s: Dictionary, n: Vector2i) -> void:
	s.facing = n - s.pos
	things.erase(s.pos)
	occupied[s.pos] = id
	s.from = s.pos
	s.pos = n
	s.prog = 0.0
	things[n] = {"kind": "npc", "npc": s.npc}


## A walk for a wandering villager: the tiles (without its own) to a spot 2 or more tiles away
## within its range of home, found by a breadth-first search, or [] when there is none.
func _npc_route(s: Dictionary) -> Array:
	var start: Vector2i = s.pos
	var came := {start: start}
	var queue: Array[Vector2i] = [start]
	var far: Array[Vector2i] = []
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for dir in DIRS:
			var n: Vector2i = c + dir
			if came.has(n):
				continue
			var here: Vector2i = s.pos
			s.pos = c  # _npc_can_step checks the step from s.pos
			var ok := _npc_can_step(s, n) and not occupied.has(n) and not things.has(n)
			s.pos = here
			if not ok:
				continue
			came[n] = c
			queue.append(n)
			if absi(n.x - start.x) + absi(n.y - start.y) >= 2:
				far.append(n)
	if far.is_empty():
		return []
	var goal: Vector2i = far[rng.randi() % far.size()]
	var route := []
	while goal != start:
		route.push_front(goal)
		goal = came[goal]
	return route


func _npc_can_step(s: Dictionary, n: Vector2i) -> bool:
	var go: bool = s.get("go", false)  # hurrying somewhere: roads, doorways and any distance are fine
	var home: Vector2i = s.home
	if not go and absi(n.x - home.x) + absi(n.y - home.y) > s.radius:
		return false
	if not can_step(s.pos, n) or (not go and Data.tile(n.x, n.y) == D.T.PATH):  # villagers keep off the roads
		return false
	if n in hero_tiles() or n == from or (not path.is_empty() and path[0] == n):
		return false
	if not go and door_fronts.has(n):  # never stand in a doorway
		return false
	return true


var _bubble_sb := StyleBoxFlat.new()


func _paint_bubbles(ci: CanvasItem) -> void:
	if not rustle.is_empty() and rustle.t > 0.55:
		_paint_alert(ci, player_screen_pos() + Vector2(0, -62), rustle.t - 0.55)
	if not ambush.is_empty() and npcs.has(ambush.id) and not ambush.get("quiet", false):
		var tp := _npc_tile_f(npcs[ambush.id])
		_paint_alert(ci, iso(tp.x, tp.y) + Vector2(0, -62), ambush.t)
	if not active and not scene_barks:
		return
	var font := ThemeDB.fallback_font
	for id in npcs:
		var s: Dictionary = npcs[id]
		if s.bark_left <= 0.0:
			continue
		var p := _npc_tile_f(s)
		var k := float(s.npc.get("pal", {}).get("k", 0.75 if s.npc.has("beast") else 1.0))
		var head := iso(p.x, p.y) + Vector2(0, -50.0 * k - 14.0)
		var text: String = s.bark
		var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		var box := Rect2(head.x - size.x / 2.0 - 8.0, head.y - 22.0, size.x + 16.0, 24.0)
		var fade := clampf(s.bark_left / 0.3, 0.0, 1.0)
		var white := Color(1, 1, 1, 0.94 * fade)
		_bubble_sb.bg_color = white
		_bubble_sb.set_corner_radius_all(10)
		ci.draw_colored_polygon(PackedVector2Array([head + Vector2(-5, 1), head + Vector2(5, 1), head + Vector2(0, 8)]), white)
		ci.draw_style_box(_bubble_sb, box)
		ci.draw_string(font, Vector2(box.position.x + 8.0, box.position.y + 17.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.12, 0.1, 0.16, fade))


# ---------- movement ----------

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_action_pressed("interact"):
		interact()
		get_viewport().set_input_as_handled()
		return
	if tap_walk and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var target := screen_to_tile(get_global_mouse_position())
		if things.has(target):
			# Walk up to it and face it; using it is up to the action button.
			pending_face = target
			if absi(target.x - px) + absi(target.y - py) == 1:
				path.clear()
				_face_pending()
				return
			var best: Array[Vector2i] = []
			for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q := find_path(Vector2i(px, py), target + dd)
				if not q.is_empty() and (best.is_empty() or q.size() < best.size()):
					best = q
			if best.is_empty():
				pending_face = Vector2i(-1, -1)
				message.emit("You can't get there.")
			path = best
			return
		pending_face = Vector2i(-1, -1)
		var p := find_path(Vector2i(px, py), target)
		if p.is_empty() and target != Vector2i(px, py):
			message.emit("You can't get there.")
		path = p


func _face_pending() -> void:
	var d := pending_face - Vector2i(px, py)
	if absi(d.x) + absi(d.y) == 1:
		facing = d
	pending_face = Vector2i(-1, -1)


func find_path(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not walkable(goal.x, goal.y) or start == goal:
		return result
	var came := {start: start}
	var queue: Array[Vector2i] = [start]
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == goal:
			break
		for d in dirs:
			var n: Vector2i = c + d
			if not came.has(n) and hero_can_step(c, n, false):
				came[n] = c
				queue.append(n)
	if not came.has(goal):
		return result
	var c2 := goal
	while c2 != start:
		result.push_front(c2)
		c2 = came[c2]
	return result


func _process(delta: float) -> void:
	t += delta
	if prog < 1.0:
		prog = min(1.0, prog + delta / ((RUN_STEP_TIME if running else STEP_TIME) * step_k))
		hero_f = step_from.lerp(Vector2(to), prog)
		if prog >= 1.0:
			_arrive()
	free_moving = false
	var sv: Vector2 = stick.vec if stick and active and prog >= 1.0 else Vector2.ZERO
	if not active or prog < 1.0:
		hero_vel = Vector2.ZERO
	if sv != Vector2.ZERO or hero_vel != Vector2.ZERO:
		path.clear()
		pending_face = Vector2i(-1, -1)
		_free_move(sv, delta)
	elif prog >= 1.0 and active:
		# two keys (or the pad's corners) at once walk diagonally: on the turned map that is straight
		# up, down, left or right on screen
		var dir := Vector2i(
			int(Input.is_action_pressed("move_right")) - int(Input.is_action_pressed("move_left")),
			int(Input.is_action_pressed("move_down")) - int(Input.is_action_pressed("move_up")))
		if dir.x != 0 and dir.y != 0:
			path.clear()
			pending_face = Vector2i(-1, -1)
			_try_diagonal(dir)
		elif dir != Vector2i.ZERO:
			path.clear()
			pending_face = Vector2i(-1, -1)
			facing = dir  # walking into something just turns you toward it
			_try_step(Vector2i(px, py) + dir)
		elif not path.is_empty():
			_try_step(path.pop_front())
		elif pending_face.x >= 0:
			_face_pending()
	if not rustle.is_empty():
		_update_rustle(delta)
	if not ambush.is_empty():
		_update_ambush(delta)
	if hero3d:  # no 3D rendering while the map is hidden (battles)
		hero3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	if visible:
		if Game.state.has("hero"):
			_update_npcs(delta)
		var pf := player_tile_f()
		hero_layer.position = _depth_pos(pf.x + pf.y + 0.5 + hero_depth_k)
		_update_hero3d(delta)
		_update_see_through(pf)
		_update_chest_anim(delta)
		_update_meteor(delta)
		_update_star(delta)
		hero_layer.queue_redraw()
		for pair in npc_layers:
			var p := _npc_tile_f(npcs.get(pair[1].id, {}))
			pair[0].position = _depth_pos(p.x + p.y + 0.5)
			pair[0].queue_redraw()
		bubble_layer.queue_redraw()
		_update_shines()
		if ambient:
			ambient.tick(delta)


func _try_step(n: Vector2i) -> void:
	if can_step(Vector2i(px, py), n) and not hero_can_step(Vector2i(px, py), n):
		facing = n - Vector2i(px, py)  # the tall grass, with no beast yet: only turn toward it
		path.clear()
		return
	if walkable(n.x, n.y) and not level_ok(Vector2i(px, py), n):
		facing = n - Vector2i(px, py)  # a cliff: only turn toward it
		path.clear()
		return
	if not walkable(n.x, n.y):
		# Someone stepped into the way: walk around them to the same goal, if possible.
		var goal: Vector2i = path.back() if not path.is_empty() else n
		path.clear()
		if goal != n:
			path = find_path(Vector2i(px, py), goal)
		return
	from = Vector2i(px, py)
	to = n
	facing = n - from
	px = n.x
	py = n.y
	prog = 0.0
	step_from = hero_f
	step_k = maxf(0.3, hero_f.distance_to(Vector2(n)))  # a step from off a tile's middle is shorter or longer


## A diagonal step (`dir` has both x and y). Only when both tiles beside the corner are free too, so the
## hero never squeezes between two things or cuts round a wall's corner; when just one of them is free he
## slides along that side instead, so he can walk along a wall or a fence. He keeps facing one of the four
## sides (`facing`, for the action button) while his body turns to the diagonal (`look`).
func _try_diagonal(dir: Vector2i) -> void:
	var p := Vector2i(px, py)
	var n := p + dir
	var a := p + Vector2i(dir.x, 0)
	var b := p + Vector2i(0, dir.y)
	var ok_a := hero_can_step(p, a)
	var ok_b := hero_can_step(p, b)
	if ok_a and ok_b and hero_can_step(a, n) and hero_can_step(b, n) and not stairs.has(p) and not stairs.has(n):
		_try_step(n)
		facing = Vector2i(0, dir.y)
		look = Vector2(dir)
	elif ok_a != ok_b:
		facing = a - p if ok_a else b - p
		_try_step(a if ok_a else b)
	else:
		facing = Vector2i(0, dir.y)
		look = Vector2(dir)  # blocked: only turn that way


## Walking with the analogue stick: the hero moves freely, not tile by tile. `sv` is the stick's
## screen direction (y down) with its length, 0..1 past the dead zone; he walks that way on screen at
## up to a tile per STEP_TIME (RUN_STEP_TIME with B held). His footprint (HERO_R each side) may only
## overlap tiles he could step onto from the tile he is on, so he stops at walls, water, cliffs and
## things and slides along them, and is nudged toward a tile's middle to slip into a gap he is pushing
## into. Reaching a new tile counts as a step (encounters, trainers, saving: `_arrive`).
func _free_move(sv: Vector2, delta: float) -> void:
	var speed := 1.0 / (RUN_STEP_TIME if running else STEP_TIME)
	# Like production character controllers: the hero moves the way the stick points, his velocity
	# speeding up toward it (or braking to a stop when the stick is let go) in a fraction of a second,
	# and his body turns to face the way he moves on its own (beast3d.gd `_turn`).
	var want := Vector2.ZERO
	if sv != Vector2.ZERO:
		# a screen direction -> a direction in tiles (x runs down-right, y down-left)
		var g := Vector2(sv.x / (TW / 2.0) + sv.y / (TH / 2.0), sv.y / (TH / 2.0) - sv.x / (TW / 2.0)).normalized()
		want = g * speed * lerpf(STICK_SLOW, 1.0, clampf(sv.length(), 0.0, 1.0))
		facing = Vector2i(signi(roundi(g.x * 10)), 0) if absf(g.x) >= absf(g.y) else Vector2i(0, signi(roundi(g.y * 10)))
	var rate := speed / (MOVE_ACCEL if want != Vector2.ZERO else MOVE_BRAKE)
	hero_vel = hero_vel.move_toward(want, rate * delta)
	if hero_vel.length() > 0.05:
		look = hero_vel.normalized()
	var v := (hero_vel * delta).limit_length(0.2)  # a long frame never jumps through a thin wall
	var p := hero_f
	for axis in 2:
		var q := p
		q[axis] += v[axis]
		if _free_ok(q):
			p = q
		elif sv == Vector2.ZERO:
			hero_vel[axis] = 0.0  # braking into a wall: just stop
		elif absf(v[axis]) > absf(v[1 - axis]) * 0.5:
			# blocked: slide toward the middle of the row or column, into a gap if there is one
			var mid := roundf(p[1 - axis])
			var r := p
			r[1 - axis] = move_toward(p[1 - axis], mid, absf(v[axis]))
			var ahead := r
			ahead[axis] += signf(v[axis]) * (HERO_R + 0.1)
			if r != p and _free_ok(r) and _free_ok(ahead):
				p = r
	free_moving = p != hero_f
	hero_f = p
	step_from = p
	var tile := Vector2i(roundi(p.x), roundi(p.y))
	if tile != Vector2i(px, py):
		from = Vector2i(px, py)
		to = tile
		px = tile.x
		py = tile.y
		_arrive()


## May the hero stand at `q` (in tiles)? Every tile his footprint overlaps must be his own tile or one
## he could step onto from it.
func _free_ok(q: Vector2) -> bool:
	var cur := Vector2i(roundi(hero_f.x), roundi(hero_f.y))
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var t := Vector2i(roundi(q.x + c.x * HERO_R), roundi(q.y + c.y * HERO_R))
		if t != cur and not hero_can_step(cur, t):
			return false
	var mid := Vector2i(roundi(q.x), roundi(q.y))
	return mid == cur or hero_can_step(cur, mid)


## The tiles the hero's footprint overlaps (villagers keep off them).
func hero_tiles() -> Array:
	var out := [Vector2i(px, py)]
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var t := Vector2i(roundi(hero_f.x + c.x * HERO_R), roundi(hero_f.y + c.y * HERO_R))
		if not t in out:
			out.append(t)
	return out


func _arrive() -> void:
	var st := Game.state
	st.px = px
	st.py = py
	Game.save_soon()
	moved.emit()
	if ambient:
		ambient.on_step(Vector2i(px, py))
	if _check_ambush():
		return
	var tl := Data.tile(px, py)
	if cooldown > 0:
		cooldown -= 1
	elif tl == D.T.TALL and not Data.in_town(px, py) and rng.randf() < ENCOUNTER_CHANCE:
		path.clear()
		_start_rustle()


# ---------- hidden pickups that shine when you come close ----------

func _shine_strength(o: Dictionary) -> float:
	var d := player_tile_f().distance_to(Vector2(float(o.x), float(o.y)))
	return clampf((SHINE_RANGE + 0.5 - d) / 2.0, 0.0, 1.0)


func _update_shines() -> void:
	for pair in shine_layers:
		var o: Dictionary = pair[1]
		var here: bool = things.has(Vector2i(int(o.x), int(o.y)))  # not picked up yet
		var on := here and _shine_strength(o) > 0.0
		pair[0].visible = on
		if on:
			pair[0].queue_redraw()


## A twinkling star with a soft glow on the spot; brighter the closer the hero is.
func _paint_shine(ci: CanvasItem, o: Dictionary, col: Color) -> void:
	var k := _shine_strength(o)
	if k <= 0.0:
		return
	ci.draw_set_transform(-ci.position)
	var c := iso(float(o.x), float(o.y)) + Vector2(0, -6)
	var ph := float(o.x) * 1.3 + float(o.y) * 0.7
	var pulse := 0.65 + 0.35 * sin(t * 4.0 + ph)
	var a := k * pulse
	ci.draw_colored_polygon(_ellipse(c + Vector2(0, 6), 15, 7), Color(col, 0.28 * a))
	ci.draw_colored_polygon(_ellipse(c, 6, 6), Color(col, 0.35 * a))
	var sz := (0.7 + 0.5 * pulse) * (0.6 + 0.4 * k)
	var white := Color(1, 1, 1, a)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -12 * sz), c + Vector2(2 * sz, 0), c + Vector2(0, 12 * sz), c + Vector2(-2 * sz, 0)]), white)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-9 * sz, 0), c + Vector2(0, -1.8 * sz), c + Vector2(9 * sz, 0), c + Vector2(0, 1.8 * sz)]), white)
	ci.draw_colored_polygon(_ellipse(c, 2.2, 2.2), Color(col.lightened(0.4), a))
	# two tiny twinkles circling the spot
	for i in 2:
		var ang := t * 2.2 + ph + i * PI
		var tp := c + Vector2(cos(ang) * 11, sin(ang) * 5 - 4)
		var tw := 0.5 + 0.5 * sin(t * 7.0 + i * 2.0 + ph)
		ci.draw_colored_polygon(PackedVector2Array([tp + Vector2(0, -3), tp + Vector2(1, 0), tp + Vector2(0, 3), tp + Vector2(-1, 0)]), Color(1, 1, 1, a * tw))


func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 16:
		var ang := TAU * i / 16.0
		pts.append(c + Vector2(cos(ang) * rx, sin(ang) * ry))
	return pts


# ---------- trainers who ambush the hero ----------

## Is the hero in the line of sight of a trainer who has not been beaten? Then start the ambush.
func _check_ambush() -> bool:
	if not ambush.is_empty():
		return true
	var hero := Vector2i(px, py)
	for id in npcs:
		var s: Dictionary = npcs[id]
		var n: Dictionary = s.npc
		if int(n.get("sight", 0)) <= 0 or Game.state.flags.has("won_" + String(id)) or Game.party().is_empty():
			continue
		var f := _watch_dir(s)  # always their own direction, even if they turned to greet the hero
		var p: Vector2i = s.pos
		for k in int(n.sight):
			p += f
			if p == hero:
				_start_ambush(id, k, f)  # k tiles between them
				return true
			if Data.tile(p.x, p.y) in BLOCKING or things.has(p) or not level_ok(p - f, p):
				break
	return false


func _watch_dir(s: Dictionary) -> Vector2i:
	var n: Dictionary = s.npc
	return Vector2i(int(n.face[0]), int(n.face[1])) if n.has("face") else s.facing


func _start_ambush(id: String, steps: int, dir: Vector2i) -> void:
	active = false
	path.clear()
	pending_face = Vector2i(-1, -1)
	ambush = {"id": id, "t": 0.0, "steps": steps}
	npcs[id].facing = dir
	npcs[id].bark_left = 0.0


func _update_ambush(delta: float) -> void:
	ambush.t += delta
	var s: Dictionary = npcs[ambush.id]
	if ambush.t < AMBUSH_ALERT or s.prog < 1.0:
		return
	if ambush.steps > 0:
		# walk one more tile toward the hero
		var n: Vector2i = s.pos + _watch_dir(s)
		things.erase(s.pos)
		occupied[s.pos] = ambush.id
		s.from = s.pos
		s.pos = n
		s.prog = 0.0
		s.step = AMBUSH_STEP
		things[n] = {"kind": "npc", "npc": s.npc}
		ambush.steps -= 1
		return
	# face each other, then the duel
	facing = s.pos - Vector2i(px, py)
	var n2: Dictionary = s.npc
	ambush = {}
	ambushed.emit(n2)


## A villager comes up to the hero to talk (the prologue's messenger): they appear a few tiles away
## along a clear line and walk up, like a trainer's ambush; then `ambushed` fires. False if there is
## no clear line.
func summon(id: String, dist := 4) -> bool:
	if not npcs.has(id) or not ambush.is_empty():
		return false
	var hero := Vector2i(px, py)
	for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
		var ok := true
		for k in range(1, dist + 1):
			var p: Vector2i = hero + d * k
			if not walkable(p.x, p.y) or Data.tile(p.x, p.y) == D.T.TALL or not level_ok(p - d, p):
				ok = false
				break
		if not ok:
			continue
		var s: Dictionary = npcs[id]
		things.erase(s.pos)
		occupied.erase(s.from)
		var start: Vector2i = hero + d * dist
		s.pos = start
		s.from = start
		s.prog = 1.0
		s.route = []
		s.wait = 999.0
		things[start] = {"kind": "npc", "npc": s.npc}
		_start_ambush(id, dist - 1, -d)
		ambush.t = AMBUSH_ALERT  # no "!": they come to talk
		ambush.quiet = true
		return true
	return false


## The messenger stays near where they stopped and strolls about there.
func settle(id: String) -> void:
	if npcs.has(id):
		npcs[id].home = npcs[id].pos
		npcs[id].wait = 2.0
		npcs[id].step = float(npcs[id].npc.get("step", 0.5))


## A villager hurries over to stand beside the hero (the guard who stops him at the gate before his
## blessing); main.gd waits until `arrived(id)`. The tile beside him nearest them, not the gate.
func fetch(id: String) -> bool:
	if not npcs.has(id):
		return false
	var s: Dictionary = npcs[id]
	var hero := Vector2i(px, py)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var q: Vector2i = hero + d
		if not walkable(q.x, q.y) or is_gate(q.x, q.y) or not Data.in_town(q.x, q.y) or q in hero_tiles():
			continue
		var dd := Vector2(q).distance_to(Vector2(s.pos)) + (0.0 if d.x == 0 or d.y == 0 else 1.5)
		if q == s.pos:
			dd = -1.0
		if dd < best_d:
			best_d = dd
			best = q
	if best.x < 0:
		return false
	_npc_send(s, best, false)
	s.step = FETCH_STEP
	s.wait = 0.0
	s.fetch = true
	return true


const FETCH_STEP := 0.17  # s a tile: a guard running up


func arrived(id: String) -> bool:
	return not npcs.has(id) or not npcs[id].get("go", false)


## A fetched villager who is still on the way is put beside the hero (if the walk takes too long).
func fetch_snap(id: String) -> void:
	if npcs.has(id) and npcs[id].get("go", false):
		var s: Dictionary = npcs[id]
		_npc_snap(id, s, s.goal)
		_npc_arrive(s)


## They walk back to where world.json puts them.
func send_home(id: String) -> void:
	if npcs.has(id):
		var s: Dictionary = npcs[id]
		_npc_send(s, Vector2i(int(s.npc.x), int(s.npc.y)), true)
		s.step = GO_STEP * 1.3


## After a duel the trainer walks back to where they stand (snaps there, out of sight).
func npc_go_home(id: String) -> void:
	if not npcs.has(id):
		return
	var s: Dictionary = npcs[id]
	things.erase(s.pos)
	occupied.erase(s.from)
	s.pos = s.home
	s.from = s.home
	s.prog = 1.0
	s.step = float(s.npc.get("step", 0.5))
	if s.npc.has("face"):
		s.facing = Vector2i(int(s.npc.face[0]), int(s.npc.face[1]))
	things[s.home] = {"kind": "npc", "npc": s.npc}


# ---------- the grass rustles before a wild encounter ----------

func _start_rustle() -> void:
	active = false
	var here := Vector2i(px, py)
	var near := Vector2i(-1, -1)
	var opts: Array = []
	for d in DIRS:
		var n: Vector2i = here + d
		if Data.tile(n.x, n.y) == D.T.TALL and not things.has(n):
			opts.append(n)
	if not opts.is_empty():
		near = opts[rng.randi() % opts.size()]
	rustle = {"t": 0.0, "near": near, "here": here}
	var tiles := [near, here]
	for i in 2:
		var tl: Vector2i = tiles[i]
		rustle_layers[i].position = _depth_pos(tl.x + tl.y + 0.65)  # just in front of the tile's own grass


func _update_rustle(delta: float) -> void:
	rustle.t += delta
	var near: Vector2i = rustle.near
	if rustle.t > 0.3 and near.x >= 0:
		facing = near - Vector2i(px, py)  # the hero turns toward the noise
	for l in rustle_layers:
		l.queue_redraw()
	if rustle.t >= RUSTLE_TIME:
		rustle = {}
		for l in rustle_layers:
			l.queue_redraw()
		encounter.emit()


## How hard tile i (0 = the neighbour, 1 = the hero's tile) shakes at time t: 0 to 1.
func _rustle_strength(i: int, tt: float) -> float:
	if i == 0:
		return clampf(tt / 0.15, 0.0, 1.0) * clampf((0.75 - tt) / 0.2, 0.0, 1.0)
	return clampf((tt - 0.45) / 0.12, 0.0, 1.0)


func _paint_rustle(ci: CanvasItem, i: int) -> void:
	if rustle.is_empty():
		return
	var tile: Vector2i = rustle.near if i == 0 else rustle.here
	if tile.x < 0:
		return
	var tt: float = rustle.t
	var k := _rustle_strength(i, tt)
	if k <= 0.0:
		return
	ci.draw_set_transform(-ci.position)
	var c := iso(tile.x, tile.y)
	var names := _nature_kind("tallgrass")
	if not names.is_empty():
		# the pack's grass clumps on that tile thrash: bent hard from side to side, a little taller
		var spots := GRASS_SPOTS
		for b in spots.size():
			var look := _clump_look(tile.x, tile.y, b)
			if float(look[0]) <= 0.0:
				continue
			var e: Dictionary = Data.nature()[names[int(_hash01(tile.x, tile.y, 60 + b) * names.size()) % names.size()]].iso
			var sc: float = _grass_scale(e, tile.x, tile.y, b) * (1.0 + 0.2 * k)
			var foot: Vector2 = c + spots[b] - ci.position
			ci.draw_set_transform_matrix(Transform2D(0.0, Vector2(sc, sc), sin(tt * 38.0 + b * 1.7) * 0.55 * k, foot))
			ci.draw_texture_rect(e.tex, Rect2(-Vector2(e.ax, e.ay), Vector2(e.w, e.h)), false, look[1])
		ci.draw_set_transform(-ci.position)
	# thrashing blades, taller and brighter than the still grass (when there are no grass pictures)
	for b in (0 if not names.is_empty() else 7):
		var bx := c.x - 22 + b * 7.5 + ((tile.x * 7 + tile.y * 3 + b * 5) % 4)
		var by := c.y + 1 + ((b * 7 + tile.x) % 5)
		var sway := sin(tt * 38.0 + b * 1.7) * 7.0 * k
		var h := 15.0 + 4.0 * k + (b % 3) * 2.0
		var col := hsl(104 + b * 3, 0.55, 0.34 + 0.03 * (b % 3))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(bx - 2.5, by), Vector2(bx + sway, by - h), Vector2(bx + 2.5, by)]), col)
	# leaves bursting out of the hero's tile
	if i == 1:
		var u := clampf((tt - 0.5) / 0.6, 0.0, 1.0)
		if u > 0.0:
			for l in 6:
				var a := -PI / 2 + (l - 2.5) * 0.45
				var lp := c + Vector2(cos(a) * 34.0 * u, -8.0 + sin(a) * 30.0 * u + 26.0 * u * u)
				ci.draw_colored_polygon(PackedVector2Array([lp + Vector2(-3, 0), lp + Vector2(0, -2.5), lp + Vector2(3, 0), lp + Vector2(0, 2.5)]), Color(0.8, 0.84, 0.48, 1.0 - u) if not names.is_empty() else Color(0.36, 0.7, 0.3, 1.0 - u))


## A "!" that pops up at `head`; `tt` is the time since it appeared.
func _paint_alert(ci: CanvasItem, head: Vector2, tt: float) -> void:
	var pop := clampf(tt / 0.12, 0.0, 1.0)
	var sc := 0.6 + 0.6 * pop - 0.2 * clampf((tt - 0.12) / 0.1, 0.0, 1.0)  # overshoot, then settle
	var font := ThemeDB.fallback_font
	ci.draw_circle(head, 13.0 * sc, Color(0.12, 0.1, 0.16))
	ci.draw_circle(head, 11.0 * sc, Color(1, 0.84, 0.3))
	var size := int(22 * sc)
	ci.draw_string(font, head + Vector2(-3.2 * sc, 8.0 * sc), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.55, 0.12, 0.08))


# ---------- building the cached layers ----------

## Depth (tile x + y, plus a small offset) as a position the Y-sort understands.
func _depth_pos(depth: float) -> Vector2:
	return Vector2(0, depth * TH / 2.0)


func _key(depth: float) -> int:
	return roundi(depth * 10.0)


func _new_layer(parent: Node, depth: float, paint: Callable, animated := true) -> Node2D:
	var l := Layer.new()
	l.position = _depth_pos(depth)
	l.paint = paint
	if animated:
		l.material = anim_mat
	parent.add_child(l)
	return l


## A static layer: collects triangles from each painter and sends them in one batch.
func _batched(painters: Array) -> Callable:
	return func(ci: CanvasItem) -> void:
		var g := Geo.new(ci.position)
		for p in painters:
			p.call(g)
		g.commit(ci)


func _add_prop(depth: float, painter: Callable) -> void:
	var key := _key(depth)
	if not row_paint.has(key):
		row_paint[key] = []
	row_paint[key].append(painter)


func _build_layers() -> void:
	_load_levels()
	grass_corner.clear()
	_load_jetty()
	campfires.clear()
	shadow_pics.clear()
	wall_pics.clear()
	see_through.clear()
	_plan_ground_pieces()
	_plan_decor()
	_add_town_props()
	_add_farm()
	# Ground: every tile in back-to-front order, one batch.
	var ground: Array = []
	for s in Data.map_w + Data.map_h - 1:
		for x in range(maxi(0, s - Data.map_h + 1), mini(s, Data.map_w - 1) + 1):
			var y := s - x
			var tl := Data.tile(x, y)
			if levels.has(Vector2i(x, y)) or stairs.has(Vector2i(x, y)):
				_add_prop(s - 0.45, paint_ground.bind(x, y, tl))  # raised: drawn in the rows, hides what is behind
				var sp := _stair_picture(Vector2i(x, y))
				if sp != "":  # the KayKit stone staircase, its foot on the ground in the middle of the tile
					var e: Dictionary = Data.nature()[sp].iso
					var sc: float = float(e.scale)
					var key := _key(s - 0.45)
					if not sprite_paint.has(key):
						sprite_paint[key] = []
					sprite_paint[key].append([e.tex, Rect2(iso_flat(x, y) - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)])
			else:
				ground.append(paint_ground.bind(x, y, tl))
			var c := iso(x, y)
			match tl:
				D.T.TREE:
					if not _nature_tree(s, c, x, y):
						_add_prop(s, paint_tree.bind(c, x, y))
					_add_decor(s, c, x, y)  # mushrooms at its foot
				D.T.ROCK:
					_add_prop(s, paint_rock.bind(c))
				D.T.WALL:
					if not _town_wall_picture(s, x, y):
						_add_prop(s, paint_wall.bind(c, x, y))
				D.T.SHRINE:
					var arch := _shrine_picture(x, y)
					if arch != "":  # the stone arch over a campfire ring
						var e: Dictionary = Data.nature()[arch].iso
						var sc: float = float(e.scale)
						if not sprite_paint.has(_key(s)):
							sprite_paint[_key(s)] = []
						sprite_paint[_key(s)].append([e.tex, Rect2(c - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)])
						# shadow under the arch; the campfire burns (its own layer, just in front of the picture)
						_add_prop(s, func(g: Geo) -> void: g.ell(c + Vector2(0, 2), 26, 9, Color(0, 0, 0, 0.25)))
						campfires.append([s, c, _hash01(x, y, 400)])
					else:
						_add_prop(s, paint_shrine.bind(c))
				D.T.WELL:
					var wp := _nature_kind("well")
					if wp.is_empty():
						_add_prop(s + 0.3, paint_well.bind(c))
					else:  # the stone well with its tiled roof (tools/nature_bake/well_build.py)
						var e: Dictionary = Data.nature()[wp[0]].iso
						var sc: float = float(e.scale)
						_add_prop(s + 0.3, func(g: Geo) -> void: g.ell(c + Vector2(0, 3), 22, 9, Color(0, 0, 0, 0.25)))
						if not sprite_paint.has(_key(s + 0.3)):
							sprite_paint[_key(s + 0.3)] = []
						sprite_paint[_key(s + 0.3)].append([e.tex, Rect2(c - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)])
				D.T.GRASS, D.T.PATH, D.T.SAND:
					_add_decor(s, c, x, y)
					if tl == D.T.GRASS:
						_grass_fringe(s, c, x, y)
				D.T.TALL:
					if not _nature_grass(s + 0.6, c, x, y):
						_add_prop(s + 0.6, paint_blades.bind(c, x, y))
				D.T.IWALL:
					_room_stone(s, c, x, y)
					_add_prop(s, paint_iwall.bind(c, x, y))
					_room_wall_decor(s, x, y)
				D.T.STAIRS_UP:
					_room_stairs(s, x, y)
				_:
					if tl in D.FURNITURE and not _room_furniture(s, c, x, y, tl):
						_add_prop(s + 0.2, paint_furniture.bind(c, x, y, tl))
	_new_layer(self, 0.0, _batched(ground))
	_add_surroundings()
	# The animated water tile on top of every water tile (sides stay as drawn).
	if Data.area == D.OUTDOOR and ResourceLoader.exists(WATER_SHEET):
		var wm := ShaderMaterial.new()
		wm.set_shader_parameter("sheet", load(WATER_SHEET))
		var wl: Node2D
		if smooth_lake:  # the lake and its beach with a rounded shore
			wm.shader = LAKE_SHADER
			wm.set_shader_parameter("style", LAKE_STYLE)
			wl = _new_layer(self, 0.0, _paint_lake, false)
		else:
			wm.shader = WATER_SHADER
			wl = _new_layer(self, 0.0, _paint_water_tops, false)
		wl.material = wm
		if smooth_lake and LAKE_PROPS:
			_new_layer(self, 0.0, _batched([_paint_lily_pads, _paint_jetty]), false)
			_add_lake_props()
	# Emberhold's streets and squares (shaders/town_ground.gdshader).
	if Data.area == D.OUTDOOR and TOWN_GROUND:
		var tm := ShaderMaterial.new()
		tm.shader = TOWN_SHADER
		tm.set_shader_parameter("paving", Pal.PAVING)
		_new_layer(self, 0.0, _paint_town_ground, false).material = tm
	if Data.area == D.OUTDOOR and not Data.world.get("fields", []).is_empty():
		_new_layer(self, 0.0, _batched([_paint_fields]), false)
	# Road pieces and ground patches lie flat on the ground, under everything else.
	if not flat_paint.is_empty():
		_new_layer(self, 0.0, _flat_pictures.bind(flat_paint), false)
	ambient = null
	if Data.area == D.OUTDOOR and AMBIENT:  # birds, butterflies, smoke, leaves, rings on the water (ambient.gd)
		ambient = Ambient.new()
		ambient.w = self
		add_child(ambient)  # its own drawing (the rings) lies just above the lake
	daynight = DayNight.new()  # its shadows lie on the ground, under everything that stands
	daynight.w = self
	add_child(daynight)
	props = Node2D.new()
	props.y_sort_enabled = true
	add_child(props)
	# Pickups share the rows; their painters skip what has been taken, and a row is
	# redrawn when something on it is picked up.
	var fm := ShaderMaterial.new()
	fm.shader = FIRE_SHADER
	for cf in campfires:  # the shrines' campfires burn just in front of the arch picture; hearths in rooms
		var paint: Callable = _paint_hearth_fire.bind(cf[1], cf[2], cf[3]) if cf.size() > 3 else _paint_campfire.bind(cf[1], cf[2])
		var fl := _new_layer(props, float(cf[0]) + 0.05, paint, false)
		fl.material = fm
	_add_waterfall()
	meteor_layer = null
	meteor_crack = -1.0
	if Data.world.has("meteor") and Data.nature().has("meteor/MeteorClosed@0"):
		var mt := meteor_tile()
		meteor_layer = _new_layer(props, float(mt.x + mt.y) + 0.31, _paint_meteor, false)
		sky_layer = Node2D.new()
		sky_layer.z_index = 9  # the falling star and its flash, over everything on the map
		sky_layer.draw.connect(_draw_sky)
		add_child(sky_layer)
	chest_layers.clear()
	chest_layer_of.clear()
	chest_anim.clear()
	for b in Data.world.boxes:
		_add_prop(float(b.x) + float(b.y) + 0.3, paint_chest.bind(b))
		if _chest_picture(b) != "":
			var cl := _new_layer(props, float(b.x) + float(b.y) + 0.31, _paint_chest_picture.bind(b), false)
			chest_layers.append(cl)
			chest_layer_of[int(b.id)] = cl
	# Gems and materials are hidden: each gets a small layer that only shows a shine
	# when the hero is within SHINE_RANGE tiles (see _update_shines).
	for f in Data.world.finds:
		shine_layers.append([_new_layer(props, float(f.x) + float(f.y) + 0.3, _paint_shine.bind(f, Data.nature_color(f.el)), false), f])
	for gm in Data.world.gems:
		shine_layers.append([_new_layer(props, float(gm.x) + float(gm.y) + 0.3, _paint_shine.bind(gm, Pal.GOLD), false), gm])
	for key in row_paint:
		rows[key] = _new_layer(props, key / 10.0, _batched(row_paint[key]))
	# Tree pictures go on their own layers (no animation shader), just after the row at the same
	# depth, so their shadows lie under them.
	for key in sprite_paint:
		_new_layer(props, key / 10.0 + 0.01, _sprites.bind(sprite_paint[key]), false)
	grass_mat.shader = GRASS_SHADER
	for key in grass_paint:
		var gl := _new_layer(props, key / 10.0 + 0.01, _sprites.bind(grass_paint[key]), false)
		gl.material = grass_mat
	for h in Data.world.houses:
		# A depth between the tiles behind the house and the tiles in front of it
		# (works for footprints whose sides differ by less than 2 tiles: 2x2 and 3x2).
		var hd := float(h.x) + float(h.y) + (float(h.get("w", 2)) + 2.0 - 1.0) / 2.0
		var hp := _house_picture(h)
		if hp.is_empty():
			_new_layer(props, hd, _batched([paint_house.bind(h)]))
		else:  # a house from the Medieval Village MegaKit; it turns see-through when the hero is behind it
			see_through.append([_new_layer(props, hd, _paint_house_picture.bind(h, hp), false), hp.rect, hd])
			shadow_pics.append([hp.tex, hp.rect, hp.foot.y])
	for wp in wall_pics:  # the town wall: one layer per tile, so it can turn see-through
		var wl := _new_layer(props, wp[0], _paint_region.bind(wp[1], wp[2], Rect2(Vector2.ZERO, wp[1].get_size())), false)
		see_through.append([wl, wp[2], wp[0]])
	if Data.world.has("castle"):
		if not _castle_picture(Data.world.castle):
			_build_castle(Data.world.castle)
	for n in Data.world.npcs:
		if int(n.x) >= 0:
			npc_layers.append([_new_layer(props, float(n.x) + float(n.y) + 0.5, _paint_npc.bind(n), false), n])
	hero_layer = _new_layer(props, 0.0, _paint_hero, false)
	bubble_layer = _new_layer(daynight.over, 0.0, _paint_bubbles, false)  # not darkened at night
	bubble_layer.z_index = 10
	if ambient:
		ambient.attach()
	daynight.attach()
	rustle_layers = [_new_layer(props, 0.0, _paint_rustle.bind(0), false), _new_layer(props, 0.0, _paint_rustle.bind(1), false)]


# ---------- tree pictures (baked by tools/nature_bake, see Data.nature()) ----------

## A number in 0..1 that is always the same for a tile (and a salt), so the map looks the same every time.
static func _hash01(x: int, y: int, salt: int) -> float:
	var h := (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float(absi(h) % 10007) / 10007.0


## A `T` tile: one of the baked trees (the same tree seen from different sides), a little bigger or
## smaller and nudged off the tile centre. False if there are no pictures (the drawn tree is used).
func _nature_tree(depth: float, c: Vector2, x: int, y: int) -> bool:
	if _white_tree(depth, c, x, y):
		return true
	var names: Array = []
	for n in Data.nature():
		if Data.nature()[n].kind == "tree" and Data.nature()[n].has("iso"):
			names.append(n)
	if names.is_empty():
		return false
	names.sort()
	var e: Dictionary = Data.nature()[names[int(_hash01(x, y, 2) * names.size()) % names.size()]].iso
	var foot := c + Vector2((_hash01(x, y, 3) - 0.5) * 10.0, (_hash01(x, y, 4) - 0.5) * 4.0)
	var sc: float = float(e.scale) * (0.82 + _hash01(x, y, 5) * 0.2)
	var key := _key(depth)
	if not sprite_paint.has(key):
		sprite_paint[key] = []
	sprite_paint[key].append([e.tex, Rect2(foot - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)])
	_add_prop(depth, func(g: Geo) -> void: g.ell(foot + Vector2(0, 1), 22, 8, Color(0, 0, 0, 0.22)))
	return true


## The big white tree on the town's crossroad (world.json "white_tree", a `T` tile; owner's pick: the Cenji
## pack's ancient tree with white leaves, white_tree.py). About 210 px tall, so it has its own layer and
## turns see-through when the hero walks behind it, like the houses and walls. False on any other tile.
func _white_tree(depth: float, c: Vector2, x: int, y: int) -> bool:
	var wt: Dictionary = Data.world.get("white_tree", {})
	if wt.is_empty() or int(wt.x) != x or int(wt.y) != y or not Data.nature().has(WHITE_TREE):
		return false
	var e: Dictionary = Data.nature()[WHITE_TREE].iso
	var sc: float = float(e.scale)
	var rect := Rect2(c - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)
	_add_prop(depth, func(g: Geo) -> void: g.ell(c + Vector2(0, 2), 56, 22, Color(0, 0, 0, 0.22)))
	wall_pics.append([depth + 0.01, e.tex, rect])  # made into a see-through layer with the town wall's pieces
	return true


# ---------- road pieces and ground patches (the Cenji pack's "Paths & Ground Pieces") ----------

## Picks a road piece for every road tile outside the town (the one whose "links" match the
## neighbouring road and shrine tiles, so the roads join up), and lays the ground patches:
## gravel under boulders, forest floor under some trees inside the island and mud on some grass
## by the water. Fills road_pieces and flat_paint.
func _plan_ground_pieces() -> void:
	road_pieces.clear()
	flat_paint.clear()
	if Data.area != D.OUTDOOR:
		return
	var roads := _nature_kind("road")
	if roads.is_empty():
		return
	var patches: Array = []
	var pieces: Array = []
	for y in Data.map_h:
		for x in Data.map_w:
			var tl := Data.tile(x, y)
			var c := iso(x, y)
			if Data.in_town(x, y) or levels.has(Vector2i(x, y)) or stairs.has(Vector2i(x, y)):
				continue  # (patches lie under the whole map: a raised tile would hide them)
			if tl == D.T.PATH:
				var need := {}
				for d in DIRS:
					if Data.tile(x + d.x, y + d.y) in [D.T.PATH, D.T.SHRINE]:
						need[d] = true
				var fits: Array = []
				for n in roads:
					var links: Array = Data.nature()[n].get("links", [])
					var ok := links.size() == need.size()
					for l in links:
						ok = ok and need.has(Vector2i(int(l[0]), int(l[1])))
					if ok:
						fits.append(n)
				if not fits.is_empty():
					var name: String = fits[int(_hash01(x, y, 100) * fits.size()) % fits.size()]
					road_pieces[Vector2i(x, y)] = name
					var flat := _flat(name, c, 1.0)
					var bend := _road_bend(t_links(name))
					if bend != Vector2i.ZERO:  # a straight piece winds a little (owner's picture)
						flat.append_array([c, bend, _bend_sign(x, y)])
					pieces.append(flat)
			elif tl == D.T.ROCK:
				patches.append(_flat_pick("gravel", x, y, c, 0.6))
			elif tl == D.T.TREE and x > 0 and y > 0 and x < Data.map_w - 1 and y < Data.map_h - 1 and _hash01(x, y, 101) < 0.6:
				patches.append(_flat_pick("forestfloor", x, y, c, 0.55))
			elif tl == D.T.GRASS:
				var by_water := false
				for d in DIRS:
					if Data.tile(x + d.x, y + d.y) == D.T.WATER:
						by_water = true
				if by_water and _hash01(x, y, 102) < 0.3:
					patches.append(_flat_pick("mud", x, y, c, 0.55))
	flat_paint = patches.filter(func(p): return not p.is_empty()) + pieces


# ---------- decorations (the Cenji pack's flowers, plants, mushrooms, stumps and logs) ----------

const DECOR_SMALL := {"flower": 1.0, "meadow": 0.9, "forestplant": 0.6, "mushroom": 1.0}  # drawing scale per kind


## Decides what stands on each plain grass tile outdoors (always the same, from _hash01):
## - open meadows: now and then flowers, clover or a small fern, sometimes two;
## - next to trees: ferns and woodland plants, sometimes flowers, and a few stumps,
##   root clusters and fallen logs, which are solid: only where every tile you could reach
##   before stays reachable, and never next to a road, a villager, a chest or a pickup;
## - in town (the gardens): flowers;
## - under trees (on the tree tiles, not the border): mushrooms, the only place they grow.
## Never on chests, pickups, villagers, shrines, the start or in front of doors.
## Share of the spots along a road's edges that get a pebble, rock or flower (the owner found 0.42, then 0.18, too many).
const ROAD_EDGE_CHANCE := 0.07

func _plan_decor() -> void:
	decor.clear()
	decor_solid.clear()
	if Data.area != D.OUTDOOR or _nature_kind("flower").is_empty():
		return
	var w: Dictionary = Data.world
	var keep := {}  # tiles kept clear
	if w.has("meteor"):  # the fallen star's hollow is wider than its tile
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				keep[Vector2i(int(w.meteor.x) + dx, int(w.meteor.y) + dy)] = true
	for key in ["boxes", "gems", "finds", "npcs", "shrines"]:
		for o in w.get(key, []):
			keep[Vector2i(int(o.x), int(o.y))] = true
	if w.has("start"):
		keep[Vector2i(int(w.start.x), int(w.start.y))] = true
	for p in w.get("town_props", []):
		keep[Vector2i(int(p.x), int(p.y))] = true
	for f in w.get("fields", []):
		for fy in int(f.h):
			for fx in int(f.w):
				keep[Vector2i(int(f.x) + fx, int(f.y) + fy)] = true
	for st in stairs:  # staircases and the tiles at their foot stay clear
		keep[st] = true
		keep[st - stairs[st]] = true
	for h in w.get("houses", []):
		for dx in int(h.get("w", 2)):
			keep[Vector2i(int(h.x) + dx, int(h.y) + 2)] = true
	if w.has("castle"):
		keep[Vector2i(int(w.castle.x) + int(w.castle.w) / 2, int(w.castle.y) + int(w.castle.d))] = true
	var solid_try: Array = []
	for y in Data.map_h:
		for x in Data.map_w:
			var t := Vector2i(x, y)
			if Data.tile(x, y) != D.T.GRASS or keep.has(t):
				continue
			var near_tree := false
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					if Data.tile(x + dx, y + dy) == D.T.TREE:
						near_tree = true
			var r := _hash01(x, y, 110)
			var pick := _hash01(x, y, 111)
			var kind := ""
			if Data.in_town(x, y):
				kind = "flower" if r < 0.3 else ""
			elif near_tree:
				if r < 0.07:
					solid_try.append(t)
					continue
				elif r < 0.42:
					kind = "forestplant" if pick < 0.75 else "flower"
			elif r < 0.16:
				kind = "flower" if pick < 0.65 else "meadow"
			if kind != "":
				_decor_put(t, kind, 0)
				if kind in ["flower", "meadow"] and _hash01(x, y, 112) < 0.3:
					_decor_put(t, "flower", 1)
	# the roads are lined with stones (owner's picture; fewer since, ROAD_EDGE_CHANCE): pebbles, small rocks, now and then a bigger
	# rock or a rock cluster, and a few flowers and plants, on the spots just beside the dirt
	for t in road_pieces:
		if keep.has(t):
			continue
		var edge: Array = Data.nature()[road_pieces[t]].get("edge", [])
		for i in edge.size():
			if _hash01(t.x, t.y, 160 + i) >= ROAD_EDGE_CHANCE:
				continue
			var r := _hash01(t.x, t.y, 180 + i)
			var kind := "pebbles" if r < 0.4 else ("pathrock" if r < 0.8 else ("flower" if r < 0.9 else "meadow"))
			var names := _nature_kind(kind)
			if names.is_empty():
				continue
			var name: String = names[int(_hash01(t.x, t.y, 200 + i) * names.size()) % names.size()]
			var uv := Vector2(float(edge[i][0]), float(edge[i][1]))
			uv += _bend_shift(uv, _road_bend(t_links(road_pieces[t])), _bend_sign(t.x, t.y))  # follow the winding road
			var spot: Vector2 = iso_flat(t.x + uv.x, t.y + uv.y) - iso_flat(t.x, t.y)
			spot += Vector2((_hash01(t.x, t.y, 220 + i) - 0.5) * 3.0, (_hash01(t.x, t.y, 240 + i) - 0.5) * 1.5)
			var k := 0.85 + _hash01(t.x, t.y, 260 + i) * 0.3
			if name.contains("Cluster"):
				k *= 0.55
			elif name.contains("Medium"):
				k *= 0.7
			elif kind in ["flower", "meadow"]:
				k *= 0.75
			if not decor.has(t):
				decor[t] = []
			decor[t].append([name, spot, k, kind])
	# decoration rule (owner's choice): mushrooms grow only under trees, at the foot of the trunk
	for y in range(1, Data.map_h - 1):
		for x in range(1, Data.map_w - 1):
			if Data.tile(x, y) == D.T.TREE and _hash01(x, y, 114) < 0.3:
				_decor_put(Vector2i(x, y), "mushroom", 0)
	var reach := _reach_count()
	# a circle of tall rock groups around each shrine outdoors (owner's pictures): on every grass or
	# sand tile around it except its respawn tile (the way in to pray) and the roads; the ones in
	# front are smaller so the fire still shows. Solid, only where nothing gets cut off.
	for sh in w.get("shrines", []):
		var sx := int(sh.x)
		var sy := int(sh.y)
		if Data.in_town(sx, sy):
			continue
		var door := Vector2i(int(sh.get("rx", -1)), int(sh.get("ry", -1)))
		for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
			var t: Vector2i = Vector2i(sx, sy) + d
			if not Data.tile(t.x, t.y) in [D.T.GRASS, D.T.SAND] or keep.has(t) or road_pieces.has(t) or t == door:
				continue
			decor_solid[t] = true
			var now := _reach_count()
			if now == reach - 1:
				reach = now
				decor.erase(t)
				_decor_put(t, "shrinerock", 0)
				if d.x + d.y > 0:  # in front of the shrine: smaller, so the fire shows over it
					decor[t][-1][2] *= 0.68
			else:
				decor_solid.erase(t)
	# stumps and logs: one at a time, kept only if nothing gets cut off
	for t in solid_try:
		var clear := true
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var n: Vector2i = t + Vector2i(dx, dy)
				if keep.has(n) or Data.tile(n.x, n.y) in [D.T.PATH, D.T.SHRINE, D.T.TOWN, D.T.WALL]:
					clear = false
		if not clear:
			continue
		decor_solid[t] = true
		var now := _reach_count()
		if now == reach - 1:
			reach = now
			var kind := "log" if _hash01(t.x, t.y, 113) < 0.4 else "stump"
			_decor_put(t, kind, 0)
		else:
			decor_solid.erase(t)


func _decor_put(t: Vector2i, kind: String, slot: int) -> void:
	var names := _nature_kind(kind)
	if names.is_empty():
		return
	var name: String = names[int(_hash01(t.x, t.y, 120 + slot) * names.size()) % names.size()]
	var off := Vector2.ZERO
	var k := 1.0
	if kind == "mushroom":  # at the foot of the tree, a little in front of the trunk so it shows
		off = Vector2((_hash01(t.x, t.y, 130 + slot) - 0.5) * 18.0, 4.0 + _hash01(t.x, t.y, 140 + slot) * 4.0)
		k = float(DECOR_SMALL[kind]) * (0.85 + _hash01(t.x, t.y, 150 + slot) * 0.3)
	elif kind == "shrinerock":  # a little smaller than baked, so the shrine's arch stays the biggest thing
		k = 0.62 + _hash01(t.x, t.y, 150 + slot) * 0.16
	elif kind in DECOR_SMALL:
		off = Vector2((_hash01(t.x, t.y, 130 + slot) - 0.5) * 26.0, (_hash01(t.x, t.y, 140 + slot) - 0.5) * 10.0)
		k = float(DECOR_SMALL[kind]) * (0.85 + _hash01(t.x, t.y, 150 + slot) * 0.3)
	if not decor.has(t):
		decor[t] = []
	decor[t].append([name, off, k, kind])


## How many tiles you can walk to from the start (tile types only, stumps and logs counted).
func _reach_count() -> int:
	var w: Dictionary = Data.world
	if not w.has("start"):
		return 0
	var start := Vector2i(int(w.start.x), int(w.start.y))
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	var i := 0
	while i < q.size():
		var p: Vector2i = q[i]
		i += 1
		for d in DIRS:
			var n: Vector2i = p + d
			if seen.has(n) or decor_solid.has(n) or n.x < 0 or n.y < 0 or n.x >= Data.map_w or n.y >= Data.map_h:
				continue
			if Data.tile(n.x, n.y) in BLOCKING or not level_ok(p, n):
				continue
			seen[n] = true
			q.append(n)
	return seen.size()


## The decorations of one grass tile, as Y-sorted pictures; stumps and logs get a shadow.
func _add_decor(depth: float, c: Vector2, x: int, y: int) -> void:
	for it in decor.get(Vector2i(x, y), []):
		var e: Dictionary = Data.nature()[it[0]].iso
		var off: Vector2 = it[1]
		var sc: float = float(e.scale) * float(it[2])
		var foot := c + off
		var key := _key(depth + 0.45 + off.y / TH * 0.9)
		if not sprite_paint.has(key):
			sprite_paint[key] = []
		sprite_paint[key].append([e.tex, Rect2(foot - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)])
		if it[3] in ["stump", "log", "shrinerock"]:
			_add_prop(depth + 0.45, func(g: Geo) -> void: g.ell(foot + Vector2(0, 2), 20, 7, Color(0, 0, 0, 0.2)))


## The land around the island (owner: it floated in a dark void; a sea was tried and not wanted: "add
## grass and mountain rocks", then "mountain on the down side and grass with rocks on the up side").
## Outdoors only. Grass tiles run OUTER_MARGIN tiles past the map on every side (tops only, drawn after
## the island's ground so they cover its edge faces). Beyond the island's front edges (map x past its
## last column or y past its last row: the bottom of the screen and both side corners) the Cenji pack's
## big cliffs (kind "mountain") stand in a range from MOUNTAIN_FROM tiles out, small near the island and
## bigger further out, with rock clusters (kind "foothill") at their foot; each mountain is its own layer
## in see_through, so it fades when the hero walks behind it. Beyond the back edges (the top of the
## screen) lies open grass with scattered boulders and rock clusters, except the section of the back edge
## behind the lake (world.json "back_mountains": [first x, last x]; owner: "add mountain on this side too
## ... not all up side ... i want the water in the waterfall to come from the mountain"): mountains stand
## there from right behind the border trees, big from the start since they hide nothing, and one stands
## right behind the waterfall (BEHIND_FALLS), so its water seems to pour out of the mountain. Laid out by
## _hash01, the same every time.
const OUTER_MARGIN := 40
const RANGE_DEPTH := 10  # tiles past the edge the mountains reach
const MOUNTAIN_FROM := 3
const MOUNTAIN_CHANCE := 0.3
const BEHIND_FALLS := ["cenji/ROCK_11_CliffLarge@0", 1, 1.1]  # [picture, tiles past the map's back edge, size]


func _add_surroundings() -> void:
	if Data.area != D.OUTDOOR:
		return
	var g_paint := func(ci: CanvasItem) -> void:
		var g := Geo.new(ci.position)
		var w := Data.map_w
		var h := Data.map_h
		for y in range(-OUTER_MARGIN, h + OUTER_MARGIN):
			for x in range(-OUTER_MARGIN, w + OUTER_MARGIN):
				if x >= 0 and y >= 0 and x < w and y < h:
					continue
				var pts := [iso_flat(x - 0.5, y - 0.5), iso_flat(x + 0.5, y - 0.5), iso_flat(x + 0.5, y + 0.5), iso_flat(x - 0.5, y + 0.5)]
				if GRASS_SMOOTH:
					g.quad_cols(pts, [_grass_at(x, y), _grass_at(x + 1, y), _grass_at(x + 1, y + 1), _grass_at(x, y + 1)])
				else:
					g.poly(pts, tile_color(D.T.GRASS, x + 1000, y + 1000))  # (its pattern wants positive numbers)
		g.commit(ci)
	_new_layer(self, 0.0, g_paint, false)
	var mountains := _nature_kind("mountain")
	var hills := _nature_kind("foothill")
	if mountains.is_empty() or hills.is_empty():
		return
	var w := Data.map_w
	var h := Data.map_h
	var back: Array = Data.world.get("back_mountains", [])
	var falls: Dictionary = Data.world.get("waterfall", {})
	var fx := int(falls.get("x", -100))
	if not falls.is_empty() and Data.nature().has(BEHIND_FALLS[0]):
		var fy := -int(BEHIND_FALLS[1])
		var fk := float(BEHIND_FALLS[2])
		_sprite_at(float(fx + fy) + 0.2, BEHIND_FALLS[0], iso_flat(fx, fy), fk)
	for y in range(-RANGE_DEPTH, h + RANGE_DEPTH):
		for x in range(-RANGE_DEPTH, w + RANGE_DEPTH):
			if x >= 0 and y >= 0 and x < w and y < h:
				continue
			var dist := maxi(maxi(-x, x - (w - 1)), maxi(-y, y - (h - 1)))  # tiles past the edge
			var front := x >= w or y >= h  # the mountain side
			var north := y < 0 and back.size() == 2 and x >= int(back[0]) and x <= int(back[1])
			if north and not front:
				if absi(x - fx) <= 2 and y >= -int(BEHIND_FALLS[1]) - 1:
					continue  # room for the mountain behind the falls
				var nr := _hash01(x, y, 500)
				var npick := _hash01(x, y, 501)
				var nfoot := iso_flat(x, y) + Vector2((_hash01(x, y, 502) - 0.5) * 20.0, (_hash01(x, y, 503) - 0.5) * 10.0)
				if nr < MOUNTAIN_CHANCE + 0.1:
					var nname: String = mountains[int(npick * mountains.size()) % mountains.size()]
					_sprite_at(float(x + y) + 0.2, nname, nfoot, 0.8 + 0.05 * float(dist) + 0.2 * _hash01(x, y, 504))
				continue
			var r := _hash01(x, y, 500)
			var pick := _hash01(x, y, 501)
			var foot := iso_flat(x, y) + Vector2((_hash01(x, y, 502) - 0.5) * 20.0, (_hash01(x, y, 503) - 0.5) * 10.0)
			var depth := float(x + y) + 0.2
			if front and dist >= MOUNTAIN_FROM and r < MOUNTAIN_CHANCE:
				var name: String = mountains[int(pick * mountains.size()) % mountains.size()]
				var k := 0.55 + 0.07 * float(dist - MOUNTAIN_FROM) + 0.2 * _hash01(x, y, 504)  # the range rises further out
				var e: Dictionary = Data.nature()[name].iso
				var sc: float = float(e.scale) * k
				_add_prop(depth, func(g: Geo) -> void: g.ell(foot + Vector2(0, 2), 40.0 * k, 16.0 * k, Color(0, 0, 0, 0.16)))
				wall_pics.append([depth + 0.01, e.tex, Rect2(foot - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)])  # fades like the town wall
				continue
			var name := ""
			var k := 1.0
			if front:
				if dist >= 2 and dist < MOUNTAIN_FROM + 2 and r < 0.6:  # rocks at the mountains' foot
					name = hills[int(pick * hills.size()) % hills.size()]
					k = 0.7 + 0.35 * _hash01(x, y, 504)
			elif dist >= 2 and r < 0.12:  # open grass with scattered rocks
				name = hills[int(pick * hills.size()) % hills.size()]
				k = 0.7 + 0.3 * _hash01(x, y, 504)
			if name == "":
				continue
			_add_prop(depth, func(g: Geo) -> void: g.ell(foot + Vector2(0, 2), 26.0 * k, 10.0 * k, Color(0, 0, 0, 0.16)))
			_sprite_at(depth, name, foot, k)


## The tops of all water tiles, each corner carrying its tile coordinates as UV (water_tiles.gdshader).
func _paint_water_tops(ci: CanvasItem) -> void:
	var hw := TW / 2.0
	var hh := TH / 2.0
	for y in Data.map_h:
		for x in Data.map_w:
			if Data.tile(x, y) != D.T.WATER:
				continue
			var c: Vector2 = iso(x, y) + Vector2(0, 6) - ci.position  # water lies a little lower (paint_ground)
			var pts := PackedVector2Array([c + Vector2(0, -hh), c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(-hw, 0)])
			var uvs := PackedVector2Array([Vector2(x - 0.5, y - 0.5), Vector2(x + 0.5, y - 0.5), Vector2(x + 0.5, y + 0.5), Vector2(x - 0.5, y + 0.5)])
			ci.draw_polygon(pts, PackedColorArray([Color.WHITE]), uvs)


## Emberhold's ground (VISUAL_IDEAS.md 5, owner's pick F): big flagstones on the squares and cobbled
## streets, drawn by shaders/town_ground.gdshader. False brings back the plain paving tiles.
const TOWN_GROUND := true


## The town's paving and street tiles (inside world.json "town"), each corner carrying its map position
## as UV and the street flag in the colour, for shaders/town_ground.gdshader.
func _paint_town_ground(ci: CanvasItem) -> void:
	var tw: Dictionary = Data.world.get("town", {})
	if tw.is_empty():
		return
	var hw := TW / 2.0
	var hh := TH / 2.0
	for y in range(int(tw.y0), int(tw.y1) + 1):
		for x in range(int(tw.x0), int(tw.x1) + 1):
			var tl := Data.tile(x, y)
			if tl != D.T.TOWN and tl != D.T.PATH:
				continue
			var c: Vector2 = iso(x, y) - ci.position
			var pts := PackedVector2Array([c + Vector2(0, -hh), c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(-hw, 0)])
			var uvs := PackedVector2Array([Vector2(x - 0.5, y - 0.5), Vector2(x + 0.5, y - 0.5), Vector2(x + 0.5, y + 0.5), Vector2(x - 0.5, y + 0.5)])
			var col := Color(1, 0, 0) if tl == D.T.PATH else Color(0, 0, 0)
			ci.draw_polygon(pts, PackedColorArray([col, col, col, col]), uvs)


## The lake with a smooth, rounded shore (VISUAL_IDEAS.md 2: the tiles made it blocky). Walking still
## follows the tiles; only the drawing changes. Two blurred maps, one of the water tiles and one of the
## water and sand tiles together, are sampled on a fine mesh (LAKE_SUB cells per tile side) and handed
## to shaders/lake.gdshader in the vertex colour; it draws water where the first is over 0.5 and sand
## where the second is, so straight shores stay on the tile edges and the corners round off by about
## LAKE_SIGMA tiles. The ground under the lake and beach is grass (paint_ground).
const LAKE_SUB := 4
const LAKE_SIGMA := 0.6
const LAKE_STYLE := 1  # 0 the shore only; 1 with foam, shallow water and wet sand

var smooth_lake := true


## How much of tile set `ind` lies around point (u, v) of the map (in tiles), 0 .. 1.
func _lake_field(ind: Dictionary, u: float, v: float) -> float:
	var sum := 0.0
	var tot := 0.0
	var k2 := 2.0 * LAKE_SIGMA * LAKE_SIGMA
	for ty in range(roundi(v) - 2, roundi(v) + 3):
		for tx in range(roundi(u) - 2, roundi(u) + 3):
			var k := exp(-((u - tx) * (u - tx) + (v - ty) * (v - ty)) / k2)
			tot += k
			if ind.has(Vector2i(tx, ty)):
				sum += k
	return sum / tot


func _paint_lake(ci: CanvasItem) -> void:
	var water := {}
	var shore := {}
	var lo := Vector2i(Data.map_w, Data.map_h)
	var hi := Vector2i(-1, -1)
	for y in Data.map_h:
		for x in Data.map_w:
			var tl := Data.tile(x, y)
			if tl != D.T.WATER and tl != D.T.SAND:
				continue
			var t := Vector2i(x, y)
			shore[t] = true
			if tl == D.T.WATER:
				water[t] = true
			lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
			hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	if hi.x < 0:
		return
	lo -= Vector2i.ONE
	hi += Vector2i.ONE
	var n := Vector2i((hi.x - lo.x + 1) * LAKE_SUB + 1, (hi.y - lo.y + 1) * LAKE_SUB + 1)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	for j in n.y:
		for i in n.x:
			var u := lo.x - 0.5 + float(i) / LAKE_SUB
			var v := lo.y - 0.5 + float(j) / LAKE_SUB
			pts.append(iso_flat(u, v) - ci.position)
			cols.append(Color(_lake_field(water, u, v), _lake_field(shore, u, v), 0.0, 1.0))
			uvs.append(Vector2(u, v))
	var idx := PackedInt32Array()
	for j in n.y - 1:
		for i in n.x - 1:
			var a := j * n.x + i
			var quad := [a, a + 1, a + n.x + 1, a + n.x]
			if quad.all(func(q: int) -> bool: return cols[q].g < 0.3):
				continue  # nothing of the lake here
			idx.append_array(PackedInt32Array([a, a + 1, a + n.x + 1, a, a + n.x + 1, a + n.x]))
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols, uvs)


## The grass's colour (VISUAL_IDEAS.md 3: the tiles made a two-green checkerboard). Every tile corner
## gets its own colour from two layers of smooth noise (big patches and smaller ones), and the tile
## blends between its corners, so the shades flow across tiles with no edges (owner's pick of four:
## painted tufts, and grass worn by the roads and shaded under trees, were also tried). The tall grass's
## ground uses the same colours, darker. GRASS_SMOOTH false brings back the old tile pattern.
const GRASS_SMOOTH := true

var grass_corner := {}  # Vector2i corner -> Color


## Smooth value noise, 0 .. 1.
func _vnoise(u: float, v: float, salt: int) -> float:
	var i := floori(u)
	var j := floori(v)
	var fu := u - i
	var fv := v - j
	fu = fu * fu * (3.0 - 2.0 * fu)
	fv = fv * fv * (3.0 - 2.0 * fv)
	var a := lerpf(_hash01(i, j, salt), _hash01(i + 1, j, salt), fu)
	var b := lerpf(_hash01(i, j + 1, salt), _hash01(i + 1, j + 1, salt), fu)
	return lerpf(a, b, fv)


## The grass colour at the corner (i - 0.5, j - 0.5) of the map, the top corner of tile (i, j).
func _grass_at(i: int, j: int) -> Color:
	var key := Vector2i(i, j)
	if grass_corner.has(key):
		return grass_corner[key]
	var u := i - 0.5
	var v := j - 0.5
	var n1 := _vnoise(u / 6.0, v / 6.0, 801)
	var n2 := _vnoise(u / 2.2, v / 2.2, 802)
	var col := hsl(86.0 + 16.0 * n1, 0.33 + 0.08 * n2, 0.395 + 0.075 * n1 + 0.035 * n2)
	grass_corner[key] = col
	return col


## Props in the town's streets (VISUAL_IDEAS.md 5): market stalls, the forge's anvil, lamp posts, benches,
## signs, fences, crates and barrels, flower boxes and vines on the houses. world.json "town_props": the
## picture ("p", a townprop in bake.gd), its tile x, y, "turn" (0, 90, 180, 270), and optionally "dx", "dy"
## (an offset in tiles), "k" (size), "solid" (false: it can be walked past, default true), "also" (more
## tiles it blocks) and "shadow" (false for things on walls).
## The farm's fields (world.json "fields": x, y, w, h, crop wheat / cabbage / pumpkin, optional "gate": the
## [x, y] of a border tile whose fence is left open): crops in rows on tilled soil (_paint_fields), and a
## village fence round each field. The fields are solid; a town prop standing in one (the scarecrow) keeps
## its tile free of crops.
const FARM_FENCE := "village/Prop_WoodenFence_Single"
const CROP_SPOTS := {
	"wheat": [Vector2(-0.3, -0.25), Vector2(0.0, -0.25), Vector2(0.3, -0.25), Vector2(-0.3, 0.2), Vector2(0.0, 0.2), Vector2(0.3, 0.2)],
	"cabbage": [Vector2(-0.24, -0.24), Vector2(0.24, -0.24), Vector2(-0.24, 0.24), Vector2(0.24, 0.24)],
	"pumpkin": [Vector2(-0.2, -0.18), Vector2(0.22, 0.2)],
}


func _add_farm() -> void:
	if Data.area != D.OUTDOOR:
		return
	var taken := {}
	for p in Data.world.get("town_props", []):
		taken[Vector2i(int(p.x), int(p.y))] = true
	for f in Data.world.get("fields", []):
		var crop := "Farm" + String(f.crop).capitalize()
		var spots: Array = CROP_SPOTS.get(String(f.crop), CROP_SPOTS.wheat)
		var gate := Vector2i(-99, -99)
		if f.has("gate"):
			gate = Vector2i(int(f.gate[0]), int(f.gate[1]))
		var x0 := int(f.x)
		var y0 := int(f.y)
		var x1 := x0 + int(f.w) - 1
		var y1 := y0 + int(f.h) - 1
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var t := Vector2i(x, y)
				decor_solid[t] = true
				# the fence on the field's border, on the edge of its outer tiles
				for side in [[y == y0, Vector2(0, -0.46), 0], [y == y1, Vector2(0, 0.46), 0], [x == x0, Vector2(-0.46, 0), 90], [x == x1, Vector2(0.46, 0), 90]]:
					if side[0] and t != gate:
						var off: Vector2 = side[1]
						var fname := "%s@%d" % [FARM_FENCE, side[2]]
						if Data.nature().has(fname):
							_sprite_at(x + y + off.x + off.y + 0.1, fname, iso(x + off.x, y + off.y), 1.25)
				if taken.has(t):
					continue
				for i in spots.size():
					var sp: Vector2 = spots[i] + Vector2(_hash01(x, y, 700 + i) - 0.5, _hash01(x, y, 710 + i) - 0.5) * 0.1
					var turn: int = [0, 120, 240][int(_hash01(x, y, 720 + i) * 3.0) % 3]
					var name := "farm/%s@%d" % [crop, turn]
					if Data.nature().has(name):
						_sprite_at(x + y + sp.x + sp.y + 0.1, name, iso(x + sp.x, y + sp.y), 0.85 + 0.3 * _hash01(x, y, 730 + i))


## Tilled soil on the fields: each tile in the soil colour with furrows running along x.
func _paint_fields(g: Geo) -> void:
	var soil := Pal.DIRT.darkened(0.35)
	for f in Data.world.get("fields", []):
		for y in range(int(f.y), int(f.y) + int(f.h)):
			for x in range(int(f.x), int(f.x) + int(f.w)):
				var inset := 0.04
				g.poly([iso(x - 0.5 + inset, y - 0.5 + inset), iso(x + 0.5 - inset, y - 0.5 + inset), iso(x + 0.5 - inset, y + 0.5 - inset), iso(x - 0.5 + inset, y + 0.5 - inset)], soil)
				for k in 4:
					var v := y - 0.5 + (k + 0.5) / 4.0
					g.line(iso(x - 0.46, v + 0.05), iso(x + 0.46, v + 0.05), soil.darkened(0.3), 2.0)
					g.line(iso(x - 0.46, v - 0.04), iso(x + 0.46, v - 0.04), soil.lightened(0.12), 1.0)


func _add_town_props() -> void:
	if Data.area != D.OUTDOOR:
		return
	for p in Data.world.get("town_props", []):
		var name := "%s@%d" % [p.p, int(p.get("turn", 0))]
		if not Data.nature().has(name):
			continue
		var u := float(p.x) + float(p.get("dx", 0.0))
		var v := float(p.y) + float(p.get("dy", 0.0))
		var foot := iso(u, v)
		var k := float(p.get("k", 1.0))
		var lift := float(p.get("lift", 0.0))  # pixels up the wall (a vine hangs from under the eaves)
		var e: Dictionary = Data.nature()[name].iso
		var depth := u + v + 0.1 + float(p.get("dd", 0.0))  # dd: drawn later (on a wide house's wall)
		if p.get("shadow", true):
			var rw: float = float(e.w) * float(e.scale) * k * 0.36
			_add_prop(depth, func(g: Geo) -> void: g.ell(foot + Vector2(0, 1), rw, rw * 0.42, Color(0, 0, 0, 0.18)))
		_sprite_at(depth, name, foot - Vector2(0, lift), k)
		if p.get("solid", true):
			decor_solid[Vector2i(int(p.x), int(p.y))] = true
			for t in p.get("also", []):
				decor_solid[Vector2i(int(t[0]), int(t[1]))] = true


## Life on the lake (VISUAL_IDEAS.md 2): lily pads on the open water, reeds and a few mossy rocks
## where the water meets the beach, and a wooden jetty (world.json "jetty": its first tile in the water,
## the direction it runs out and its length; its tiles can be walked on).
const LAKE_PROPS := true
const REED_CHANCE := 0.3
const LAKE_ROCK_CHANCE := 0.09
const JETTY_HALF := 0.27  # half its width, in tiles

var jetty := {}


func _load_jetty() -> void:
	jetty.clear()
	var j: Dictionary = Data.world.get("jetty", {})
	if j.is_empty() or Data.area != D.OUTDOOR:
		return
	var d := Vector2i(int(j.dir[0]), int(j.dir[1]))
	for i in int(j.len):
		jetty[Vector2i(int(j.x), int(j.y)) + d * i] = true


## Near the waterfall's pool, where nothing floats or grows.
func _near_falls(u: float, v: float) -> bool:
	var f: Dictionary = Data.world.get("waterfall", {})
	return not f.is_empty() and absf(u - float(f.x)) < 3.0 and v < float(f.y) + 2.5


func _near_jetty(u: float, v: float) -> bool:
	for t in jetty:
		if absf(u - t.x) < 1.6 and absf(v - t.y) < 1.6:
			return true
	var j: Dictionary = Data.world.get("jetty", {})
	if not j.is_empty():  # its foot on the beach
		var foot := Vector2(float(j.x) - float(j.dir[0]), float(j.y) - float(j.dir[1]))
		return absf(u - foot.x) < 1.6 and absf(v - foot.y) < 1.6
	return false


func _paint_lily_pads(g: Geo) -> void:
	for y in Data.map_h:
		for x in Data.map_w:
			if Data.tile(x, y) != D.T.WATER or _hash01(x, y, 620) > 0.3 or _near_falls(x, y) or _near_jetty(x, y):
				continue
			var open := true
			for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
				if Data.tile(x + d.x, y + d.y) != D.T.WATER:
					open = false
			if not open:
				continue
			for i in 1 + int(_hash01(x, y, 621) * 3.0):
				var u := x - 0.35 + 0.7 * _hash01(x, y, 630 + i)
				var v := y - 0.35 + 0.7 * _hash01(x, y, 640 + i)
				var r := 5.5 + 3.0 * _hash01(x, y, 650 + i)
				var notch := TAU * _hash01(x, y, 660 + i)
				var c := iso_flat(u, v)
				g.ell(c + Vector2(0, 1.5), r + 1.0, (r + 1.0) * 0.5, Color(0.1, 0.25, 0.3, 0.35))  # its shadow in the water
				_lily_pad(g, c, r, notch, Color("#3f7a3a"))
				_lily_pad(g, c + Vector2(-0.6, -0.4), r - 1.4, notch, Color("#64a24a"))
				if _hash01(x, y, 670 + i) < 0.3:  # a water lily
					var fc := c + Vector2(r * 0.15, -2.0)
					var petal := Color("#f4c6d8") if _hash01(x, y, 680 + i) < 0.6 else Color("#f6f1e4")
					for k in 6:
						var a := TAU * k / 6.0
						g.tri(fc, fc + Vector2(cos(a - 0.4), sin(a - 0.4) * 0.6) * 3.2, fc + Vector2(cos(a), sin(a) * 0.6) * 4.2, petal.darkened(0.12 if k % 2 else 0.0))
						g.tri(fc, fc + Vector2(cos(a), sin(a) * 0.6) * 4.2, fc + Vector2(cos(a + 0.4), sin(a + 0.4) * 0.6) * 3.2, petal)
					g.ell(fc + Vector2(0, -0.5), 1.3, 0.9, Color("#e8b64c"))


## A lily pad: a flat round leaf with a wedge cut out, seen at the map's angle.
func _lily_pad(g: Geo, c: Vector2, r: float, notch: float, col: Color) -> void:
	var n := 14
	var a0 := notch + 0.42
	var a1 := notch + TAU - 0.42
	var prev := c + Vector2(cos(a0), sin(a0) * 0.5) * r
	for i in range(1, n + 1):
		var a := lerpf(a0, a1, float(i) / n)
		var p := c + Vector2(cos(a), sin(a) * 0.5) * r
		g.tri(c, prev, p, col)
		prev = p


## The jetty: planks on two beams, from the beach out over the water, on posts.
func _paint_jetty(g: Geo) -> void:
	var j: Dictionary = Data.world.get("jetty", {})
	if j.is_empty():
		return
	var d := Vector2(float(j.dir[0]), float(j.dir[1]))
	var side := Vector2(-d.y, d.x)
	var first := Vector2(float(j.x), float(j.y))
	var a := first - d * 0.85  # on the beach
	var b := first + d * (float(j.len) - 0.55)  # the far end
	var lift := Vector2(0, -3)
	var at := func(p: Vector2, s: float) -> Vector2: return iso_flat(p.x + side.x * s, p.y + side.y * s) + lift
	var wood := Color("#a77b52")
	var dark := Color("#5e4330")
	# posts down into the water, along both sides and at the end
	var steps := int((b - a).length() / 0.7)
	for i in range(1, steps + 1):
		var p := a + (b - a) * float(i) / steps
		for s in [-1.0, 1.0]:
			var q: Vector2 = at.call(p, s * (JETTY_HALF - 0.03))
			g.rect(Rect2(q.x - 1.5, q.y, 3, 9), dark)
	# the deck's sides facing the viewer (outward normal toward +x or +y)
	for e in [[a, b, side], [b, a, -side], [b, b, d], [a, a, -d]]:
		var n: Vector2 = e[2]
		if n.x + n.y <= 0.0:
			continue
		var p0: Vector2
		var p1: Vector2
		if e[0] == e[1]:  # an end
			p0 = at.call(e[0], -JETTY_HALF)
			p1 = at.call(e[0], JETTY_HALF)
		else:
			var s := JETTY_HALF if n == side else -JETTY_HALF
			p0 = at.call(e[0], s)
			p1 = at.call(e[1], s)
		g.poly([p0, p1, p1 + Vector2(0, 4), p0 + Vector2(0, 4)], dark.lightened(0.1))
	# the planks across it, with thin gaps
	g.poly([at.call(a, -JETTY_HALF), at.call(a, JETTY_HALF), at.call(b, JETTY_HALF), at.call(b, -JETTY_HALF)], dark)
	var planks := int((b - a).length() / 0.13)
	for i in planks:
		var p0 := a + (b - a) * (float(i) + 0.08) / planks
		var p1 := a + (b - a) * (float(i) + 0.92) / planks
		var col := wood.darkened(0.08 * float(int(_hash01(i, 0, 690) * 3.0)))
		g.poly([at.call(p0, -JETTY_HALF + 0.02), at.call(p0, JETTY_HALF - 0.02), at.call(p1, JETTY_HALF - 0.02), at.call(p1, -JETTY_HALF + 0.02)], col)


## Reeds and mossy rocks where the water meets the beach.
func _add_lake_props() -> void:
	var rocks := ["cenji/ROCK_06_BoulderMossy", "cenji/ROCK_02_Medium"]
	for y in Data.map_h:
		for x in Data.map_w:
			if Data.tile(x, y) != D.T.SAND:
				continue
			for di in 4:
				var d: Vector2i = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][di]
				if Data.tile(x + d.x, y + d.y) != D.T.WATER:
					continue
				var along := Vector2(-d.y, d.x) * (_hash01(x, y, 700 + di) - 0.5) * 0.7
				var spot := Vector2(x, y) + Vector2(d) * 0.45 + along
				if _near_falls(spot.x, spot.y) or _near_jetty(spot.x, spot.y):
					continue
				var r := _hash01(x, y, 710 + di)
				if r < REED_CHANCE:
					_add_prop(spot.x + spot.y + 0.1, _paint_reeds.bind(iso_flat(spot.x, spot.y), x * 4 + di + y * 7))
				elif r < REED_CHANCE + LAKE_ROCK_CHANCE:
					var base: String = rocks[int(_hash01(x, y, 720 + di) * rocks.size()) % rocks.size()]
					var name := _turn_of(base, x, y)
					if name != "":
						var k := (0.55 if base.ends_with("Mossy") else 0.9) * (0.8 + 0.4 * _hash01(x, y, 730 + di))
						var foot := iso_flat(spot.x + d.x * 0.15, spot.y + d.y * 0.15)
						_sprite_at(spot.x + spot.y + 0.1, name, foot, k)


## A clump of reeds: thin stems swaying at the tips (A_GRASS), a few with a brown cattail head.
func _paint_reeds(g: Geo, c: Vector2, seed: int) -> void:
	g.ell(c + Vector2(0, 1), 9, 3.5, Color(0.1, 0.2, 0.15, 0.22))
	var n := 6 + seed % 4
	for i in n:
		var h := 16.0 + 10.0 * _hash01(seed, i, 740)
		var bx := c.x - 8.0 + 16.0 * (float(i) + _hash01(seed, i, 741) * 0.6) / n
		var by := c.y + 1.0 - 3.0 * _hash01(seed, i, 742)
		var lean := (bx - c.x) * 0.35
		var col := hsl(95 + 15 * _hash01(seed, i, 743), 0.42, 0.30 + 0.1 * _hash01(seed, i, 744))
		var tip := Vector2(bx + lean, by - h)
		var sway := Vector2(A_GRASS, float(seed) + i * 0.7)
		g.tri(Vector2(bx - 1.3, by), tip, Vector2(bx + 1.3, by), col, Geo.STILL, sway, Geo.STILL)
		if i % 3 == 1:  # a cattail
			var t0 := Vector2(bx, by).lerp(tip, 0.62)
			var t1 := Vector2(bx, by).lerp(tip, 0.84)
			var w := 1.9
			g.poly([t0 + Vector2(-w, 0), t1 + Vector2(-w, 0), t1 + Vector2(w, 0), t0 + Vector2(w, 0)], Color("#6b4630"), sway)


## Jagged roads (owner's picture: straight stretches with sharp corners, not round bends). A straight
## road piece is drawn as two straight halves meeting at a corner in the middle of its tile, pushed
## sideways by up to ROAD_WIND tiles; nothing moves at the tile's ends, so it still meets the next
## piece. Side and size of the corner differ from tile to tile, so the road jogs irregularly.
const ROAD_WIND := 0.17


func t_links(name: String) -> Array:
	return Data.nature()[name].get("links", [])


## The axis a straight piece runs along ((1, 0) along the tile's x, (0, 1) along its y); ZERO for others.
func _road_bend(links: Array) -> Vector2i:
	if links.size() != 2:
		return Vector2i.ZERO
	if int(links[0][0]) != 0 and int(links[1][0]) != 0:
		return Vector2i(1, 0)
	if int(links[0][1]) != 0 and int(links[1][1]) != 0:
		return Vector2i(0, 1)
	return Vector2i.ZERO  # a curve


## How much (and to which side) the corner of the straight piece on tile (x, y) is pushed: -1 .. 1.
func _bend_sign(x: int, y: int) -> float:
	var side := 1.0 if _hash01(x, y, 300) < 0.5 else -1.0
	return side * (0.45 + 0.55 * _hash01(x, y, 301))


## How far a point of the tile (u, v in tiles, from its middle) moves sideways on a bent straight piece.
func _bend_shift(uv: Vector2, axis: Vector2i, sgn: float) -> Vector2:
	if axis == Vector2i.ZERO:
		return Vector2.ZERO
	var along := uv.x if axis.x != 0 else uv.y
	var d := ROAD_WIND * sgn * (1.0 - absf(2.0 * clampf(along, -0.5, 0.5)))  # straight up to the corner, then straight back
	return Vector2(0, d) if axis.x != 0 else Vector2(d, 0)


## The flat layer: ground patches and road pieces; bent road pieces are drawn as a fine mesh whose
## points are moved sideways (_bend_shift), which bends the flat picture like the road itself.
func _flat_pictures(ci: CanvasItem, list: Array) -> void:
	var ex := iso(1, 0) - iso(0, 0)  # one tile along x on screen
	var ey := iso(0, 1) - iso(0, 0)
	for sp in list:
		var r: Rect2 = sp[1]
		r.position -= ci.position
		if sp.size() <= 2:
			ci.draw_texture_rect(sp[0], r, false)
			continue
		var c: Vector2 = sp[2] - ci.position
		var axis: Vector2i = sp[3]
		var sgn: float = sp[4]
		var n := 24  # fine enough that the corner stays sharp
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for j in n + 1:
			for i in n + 1:
				var f := Vector2(float(i) / n, float(j) / n)
				var p := r.position + r.size * f
				var o := p - c  # screen offset from the tile's middle -> tile units
				var uv := Vector2((o.x / ex.x + o.y / ex.y) / 2.0, (o.y / ey.y + o.x / ey.x) / 2.0)
				var sh := _bend_shift(uv, axis, sgn)
				pts.append(p + ex * sh.x + ey * sh.y)
				uvs.append(f)
		var idx := PackedInt32Array()
		for j in n:
			for i in n:
				var a := j * (n + 1) + i
				idx.append_array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1])
		var cols := PackedColorArray()
		cols.resize(pts.size())
		cols.fill(Color.WHITE)
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols, uvs, PackedInt32Array(), PackedFloat32Array(), sp[0].get_rid())


## One flat picture with its foot (the model's origin) at `c`, drawn at `k` times the tile scale.
func _flat(name: String, c: Vector2, k: float) -> Array:
	var e: Dictionary = Data.nature()[name].iso
	var sc: float = float(e.scale) * k
	return [e.tex, Rect2(c - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)]


func _flat_pick(kind: String, x: int, y: int, c: Vector2, k: float) -> Array:
	var names := _nature_kind(kind)
	if names.is_empty():
		return []
	return _flat(names[int(_hash01(x, y, 104) * names.size()) % names.size()], c, k * (0.9 + _hash01(x, y, 105) * 0.2))


## Nature pictures of one kind ("tree", "tallgrass"), sorted by name so the choice per tile stays the same.
## The baked shrine picture for the shrine at (x, y): the arch opens toward the viewer, or turned by the
## shrine's "turn" in world.json (degrees; 45 opens it toward +x with the arch along y, parallel to the
## town's west wall, as the town shrine's, owner: "make the shrine parallel to the wall").
## Baked as "shrine/Shrine@<45 + turn>". "" if not baked.
func _shrine_picture(x: int, y: int) -> String:
	var turn := 0
	for sh in Data.world.get("shrines", []):
		if int(sh.x) == x and int(sh.y) == y:
			turn = int(sh.get("turn", 0))
	var want := "shrine/Shrine@%d" % (45 + turn)
	if Data.nature().has(want):
		return want
	if Data.nature().has("shrine/Shrine@45"):
		return "shrine/Shrine@45"
	var arch := _nature_kind("shrine")
	return "" if arch.is_empty() else arch[0]


func _nature_kind(kind: String, view := "iso") -> Array:
	var names: Array = []
	for n in Data.nature():
		if Data.nature()[n].kind == kind and Data.nature()[n].has(view):
			names.append(n)
	names.sort()
	return names


## Where the grass clumps stand on a tall-grass tile (from its centre): a 3 x 3 grid over the
## diamond, back to front.
const GRASS_SPOTS := [Vector2(0, -11), Vector2(-12, -6), Vector2(12, -6), Vector2(-23, 0), Vector2(0, -1),
	Vector2(23, 0), Vector2(-11, 6), Vector2(11, 6), Vector2(0, 11)]
const GRASS_H := 27.0  # px, a clump's height on the map: the grass in front reaches a little over the middle of a person (about 40 px)


## How big clump `i` of a tall-grass tile is drawn: every picture brought to about GRASS_H, +-10%,
## times _clump_look's size.
func _grass_scale(e: Dictionary, x: int, y: int, i: int) -> float:
	return GRASS_H * (0.9 + _hash01(x, y, 90 + i) * 0.2) / float(e.h) * float(_clump_look(x, y, i)[0])


## Tall grass with softer, livelier fields (VISUAL_IDEAS.md 4). TALL_STYLE 1: the fields' edges are
## ragged (clumps on the outer side are shorter, some missing; short loose clumps stray onto the grass
## next to them; the darker ground fades out); 2: also taller and shorter patches across a field and
## some golden, some deeper green; 3: also a few flowers poking out of the grass.
const TALL_STYLE := 3


func _tall(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < Data.map_w and y < Data.map_h and Data.tile(x, y) == D.T.TALL


## How many of the four tiles around corner (x - 0.5, y - 0.5) are tall grass, 0 .. 1.
func _tall_frac(x: int, y: int) -> float:
	return (float(_tall(x - 1, y - 1)) + float(_tall(x, y - 1)) + float(_tall(x - 1, y)) + float(_tall(x, y))) / 4.0


## Clump `i` of tall-grass tile (x, y): [size factor (0 = left out), tint].
func _clump_look(x: int, y: int, i: int) -> Array:
	var k := 1.0
	var tint := Color.WHITE
	if TALL_STYLE >= 1:
		var spot: Vector2 = GRASS_SPOTS[i]
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if _tall(x + d.x, y + d.y):
				continue
			var out := iso_flat(d.x, d.y).normalized()
			if spot.length() > 1.0 and spot.normalized().dot(out) > 0.3:  # on that open side
				if _hash01(x, y, 900 + i) < 0.4:
					return [0.0, tint]
				k = minf(k, 0.62 + 0.2 * _hash01(x, y, 910 + i))
	if TALL_STYLE >= 2:
		var u := x + spot_tiles(i).x
		var v := y + spot_tiles(i).y
		k *= 0.8 + 0.45 * _vnoise(u / 3.0, v / 3.0, 920)
		var t := _vnoise(u / 4.5 + 50.0, v / 4.5, 921)
		if t > 0.62:
			tint = Color.WHITE.lerp(Color(1.12, 1.03, 0.72), clampf((t - 0.62) * 3.0, 0.0, 1.0))
		elif t < 0.38:
			tint = Color.WHITE.lerp(Color(0.8, 0.9, 0.8), clampf((0.38 - t) * 3.0, 0.0, 1.0))
	return [k, tint]


## Where clump `i` stands, in tiles from the tile's centre.
func spot_tiles(i: int) -> Vector2:
	var p: Vector2 = GRASS_SPOTS[i]
	return Vector2(p.x / TW + p.y / TH, p.y / TH - p.x / TW)


## Short loose clumps straying from a tall-grass field onto the grass tile (x, y) next to it.
func _grass_fringe(depth: float, c: Vector2, x: int, y: int) -> void:
	if TALL_STYLE < 1 or Data.area != D.OUTDOOR or things.has(Vector2i(x, y)) or decor_solid.has(Vector2i(x, y)):
		return
	var names := _nature_kind("tallgrass")
	if names.is_empty():
		return
	for i in GRASS_SPOTS.size():
		var spot: Vector2 = GRASS_SPOTS[i]
		var near := false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if _tall(x + d.x, y + d.y) and spot.length() > 1.0 and spot.normalized().dot(iso_flat(d.x, d.y).normalized()) > 0.3:
				near = true
		if not near or _hash01(x, y, 930 + i) > 0.45:
			continue
		var e: Dictionary = Data.nature()[names[int(_hash01(x, y, 940 + i) * names.size()) % names.size()]].iso
		var foot: Vector2 = c + spot + Vector2((_hash01(x, y, 950 + i) - 0.5) * 6.0, (_hash01(x, y, 960 + i) - 0.5) * 3.0)
		var sc := GRASS_H * (0.4 + 0.25 * _hash01(x, y, 970 + i)) / float(e.h)
		var key := _key(depth + (0.4 if spot.y < -2.0 else 0.6))
		if not grass_paint.has(key):
			grass_paint[key] = []
		grass_paint[key].append([e.tex, Rect2(foot - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)])


## A tall-grass tile (where wild beasts hide): nine clumps of the pack's tall grass spread over the
## tile, back ones first, swaying in the wind (grass_sway.gdshader). The clumps behind the tile's
## centre are drawn behind someone standing there, the others in front, so the grass hides them up
## to a little over the middle. False if there are no pictures (the drawn blades are used).
func _nature_grass(depth: float, c: Vector2, x: int, y: int) -> bool:
	var names := _nature_kind("tallgrass")
	if names.is_empty():
		return false
	var has_chest := false  # a chest in the grass keeps only the clumps behind it, so it shows
	for b in Data.world.get("boxes", []):
		if int(b.x) == x and int(b.y) == y:
			has_chest = true
	for i in GRASS_SPOTS.size():
		var spot: Vector2 = GRASS_SPOTS[i]
		if has_chest and spot.y > -5.0:
			continue
		var key := _key(depth - 0.2 if spot.y < -2.0 else depth)
		if not grass_paint.has(key):
			grass_paint[key] = []
		var look := _clump_look(x, y, i)
		if float(look[0]) <= 0.0:
			continue
		var e: Dictionary = Data.nature()[names[int(_hash01(x, y, 60 + i) * names.size()) % names.size()]].iso
		var foot: Vector2 = c + spot + Vector2((_hash01(x, y, 70 + i) - 0.5) * 6.0, (_hash01(x, y, 80 + i) - 0.5) * 3.0)
		var sc := _grass_scale(e, x, y, i)
		grass_paint[key].append([e.tex, Rect2(foot - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc), look[1]])
	if TALL_STYLE >= 3 and not has_chest and _hash01(x, y, 980) < 0.1:  # a flower poking out of the grass
		var fl: Array = ["cenji/FLOWER_03_PurpleSpikes", "cenji/FLOWER_05_RedWildflower", "cenji/FLOWER_03_PurpleSpikes", "cenji/FLOWER_04_BlueBells"]
		var fname := _turn_of(fl[int(_hash01(x, y, 981) * fl.size()) % fl.size()], x, y)
		if fname != "":
			var i := 4 + int(_hash01(x, y, 982) * 4.0)  # one of the middle and front spots
			var e: Dictionary = Data.nature()[fname].iso
			var sc := 29.0 * (0.9 + 0.2 * _hash01(x, y, 983)) / float(e.h)
			var foot: Vector2 = c + GRASS_SPOTS[i] + Vector2(3, 1)
			var key := _key(depth + 0.05)
			if not grass_paint.has(key):
				grass_paint[key] = []
			grass_paint[key].append([e.tex, Rect2(foot - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)])
	return true


func _sprites(ci: CanvasItem, list: Array) -> void:
	for sp in list:
		var r: Rect2 = sp[1]
		ci.draw_texture_rect(sp[0], Rect2(r.position - ci.position, r.size), false, sp[2] if sp.size() > 2 else Color.WHITE)


# ---------- painters for the cached layers (they add triangles to a Geo) ----------

static func hsl(h: float, s: float, l: float, a := 1.0) -> Color:
	h = fposmod(h, 360.0) / 360.0
	var q := l * (1.0 + s) if l < 0.5 else l + s - l * s
	var p := 2.0 * l - q
	return Color(_hue(p, q, h + 1.0 / 3.0), _hue(p, q, h), _hue(p, q, h - 1.0 / 3.0), a)


static func _hue(p: float, q: float, tt: float) -> float:
	tt = fposmod(tt, 1.0)
	if tt < 1.0 / 6.0:
		return p + (q - p) * 6.0 * tt
	if tt < 0.5:
		return q
	if tt < 2.0 / 3.0:
		return p + (q - p) * (2.0 / 3.0 - tt) * 6.0
	return p


## Ground colours, around the palette's (palette.gd: GRASS, GRASS_DARK, WATER_DEEP, SAND, DIRT, PAVING),
## each tile a little lighter or darker so the ground is not flat.
func tile_color(tl: int, x: int, y: int) -> Color:
	var v := float((x * 92837 + y * 12347) % 7) / 7.0
	match tl:
		D.T.TALL:
			return hsl(100 + v * 8, 0.36, 0.33 + v * 0.04)
		D.T.WATER:
			return hsl(202, 0.47, 0.47)  # shimmers in the shader
		D.T.SAND:
			return hsl(44, 0.50, 0.69 + v * 0.04)
		D.T.PATH, D.T.SHRINE:
			return hsl(33, 0.34, 0.53 + v * 0.05)
		D.T.TOWN, D.T.WALL, D.T.CASTLE:
			return hsl(34, 0.12, 0.59 + v * 0.05)
	return hsl(91 + v * 10, 0.36, 0.42 + v * 0.05)


func diamond(c: Vector2, hw: float, hh: float) -> Array:
	return [c + Vector2(0, -hh), c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(-hw, 0)]


func paint_ground(g: Geo, x: int, y: int, tl: int) -> void:
	if tl >= D.T.FLOOR:
		paint_floor(g, x, y, tl)
		return
	if smooth_lake and Data.area == D.OUTDOOR and (tl == D.T.WATER or tl == D.T.SAND):
		tl = D.T.GRASS  # the lake and its beach are drawn over it (_paint_lake)
	var c := iso(x, y)
	var water := tl == D.T.WATER
	if water:
		c.y += 6
	var col := tile_color(D.T.GRASS if road_pieces.has(Vector2i(x, y)) else tl, x, y)  # a road piece lies on grass
	var anim := Vector2(A_WATER, x * 0.7 + y * 0.5) if water else Geo.STILL
	var hw := TW / 2.0
	var hh := TH / 2.0
	var d := 10.0
	# the tile's top at its own height (raised levels), with its four corners
	var t0 := Vector2i(x, y)
	if stairs.has(t0):
		if _stair_picture(t0) != "":  # the staircase picture stands on plain ground
			g.poly([iso_flat(x - 0.5, y - 0.5), iso_flat(x + 0.5, y - 0.5), iso_flat(x + 0.5, y + 0.5), iso_flat(x - 0.5, y + 0.5)], col)
		else:
			paint_stairs(g, x, y, col)
		return
	var lift := Vector2(0, 6) if water else Vector2(0, -tile_height(t0))
	var ct: Vector2 = iso_flat(x - 0.5, y - 0.5) + lift
	var cr: Vector2 = iso_flat(x + 0.5, y - 0.5) + lift
	var cb: Vector2 = iso_flat(x + 0.5, y + 0.5) + lift
	var cl: Vector2 = iso_flat(x - 0.5, y + 0.5) + lift
	var corners := []
	if GRASS_SMOOTH and Data.area == D.OUTDOOR and (col_tl(x, y, tl) in [D.T.GRASS, D.T.TREE, D.T.ROCK, D.T.HOUSE, D.T.WELL] or tl == D.T.TALL):
		corners = [_grass_at(x, y), _grass_at(x + 1, y), _grass_at(x + 1, y + 1), _grass_at(x, y + 1)]
		if TALL_STYLE >= 1:  # the tall grass's darker ground fades out over its edge
			corners = [corners[0].darkened(0.2 * _tall_frac(x, y)), corners[1].darkened(0.2 * _tall_frac(x + 1, y)),
				corners[2].darkened(0.2 * _tall_frac(x + 1, y + 1)), corners[3].darkened(0.2 * _tall_frac(x, y + 1))]
		elif tl == D.T.TALL:
			corners = corners.map(func(k: Color) -> Color: return k.darkened(0.2))
		col = (corners[0] + corners[1] + corners[2] + corners[3]) / 4.0
	g.poly([cl, cb, cb + Vector2(0, d), cl + Vector2(0, d)], col.darkened(0.38), anim)
	g.poly([cr, cb, cb + Vector2(0, d), cr + Vector2(0, d)], col.darkened(0.22), anim)
	if corners.is_empty():
		g.poly([ct, cr, cb, cl], col, anim)
	else:
		g.quad_cols([ct, cr, cb, cl], corners, anim)
	if levels.has(t0):
		_paint_cliffs(g, t0, ct, cr, cb, cl, col)
	if tl == D.T.TOWN and (not TOWN_GROUND or Data.area != D.OUTDOOR):
		var line := Color(0.24, 0.2, 0.16, 0.22)
		for k in [-0.5, 0.0, 0.5]:
			g.line(c + Vector2(-hw / 2 + k * hw, -hh / 2 + k * hh), c + Vector2(hw / 2 + k * hw, hh / 2 + k * hh), line, 1.0)
	elif water:
		g.line(c + Vector2(-10, -2), c + Vector2(2, -2), Color(1, 1, 1, 0.35), 1.5, Vector2(A_WAVE, x + y))


## The tile type whose colour a ground tile takes (a road piece lies on grass).
func col_tl(x: int, y: int, tl: int) -> int:
	return D.T.GRASS if road_pieces.has(Vector2i(x, y)) else tl


## The cliff walls of a raised tile on its two sides facing the viewer (+x: front right, +y: front left)
## where the neighbour is lower: earthy rock with a darker band, a grass lip along the top.
func _paint_cliffs(g: Geo, t0: Vector2i, ct: Vector2, cr: Vector2, cb: Vector2, cl: Vector2, grass: Color) -> void:
	var rock := Pal.ROCK
	# [neighbour, from corner, to corner, shade, corner keys (twice the world position) of from / to]
	var k0 := Vector2i(2 * t0.x + 1, 2 * t0.y - 1)
	var k1 := Vector2i(2 * t0.x + 1, 2 * t0.y + 1)
	var k2 := Vector2i(2 * t0.x - 1, 2 * t0.y + 1)
	for side in [[Vector2i(1, 0), cr, cb, 0.18, k0, k1], [Vector2i(0, 1), cb, cl, 0.36, k1, k2]]:
		var n: Vector2i = t0 + side[0]
		if stairs.has(n) and n + stairs[n] == t0:
			continue  # a staircase climbs up here
		var drop := tile_height(t0) - (tile_height(n) if not stairs.has(n) else 0.0)
		if drop <= 0.0:
			continue
		var a: Vector2 = side[1]
		var b: Vector2 = side[2]
		var down := Vector2(0, drop)
		var shade: float = side[3]
		_paint_rock_face(g, t0, side[0], a, b, down, shade, rock, grass, side[4], side[5])


## One cliff face from a to b (the top edge, on screen), drop pixels high: low-poly rock in flat-shaded
## facets, three columns by two rows, the points between them jittered (the ones on tile corners from
## the corner's own hash, so neighbouring faces meet), the middle row pushed out a little so the rock
## bulges; moss hanging from the lip, a grass lip with tufts hanging over the edge, and at the foot a
## soft shadow and a pebble or two (owner's pick, version C of four).
func _paint_rock_face(g: Geo, t0: Vector2i, dir: Vector2i, a: Vector2, b: Vector2, down: Vector2, shade: float,
		rock: Color, grass: Color, ka: Vector2i, kb: Vector2i) -> void:
	var out := iso_flat(dir.x, dir.y) - iso_flat(0, 0)
	out = out.normalized()
	var salt := 0 if dir.x == 1 else 50
	var cols := [0.0, 0.33 + (_hash01(t0.x, t0.y, 600 + salt) - 0.5) * 0.14, 0.67 + (_hash01(t0.x, t0.y, 601 + salt) - 0.5) * 0.14, 1.0]
	var mids := []  # the middle row: how far down, and how far it bulges out
	for c in 4:
		var hv: float
		var bv: float
		if c == 0 or c == 3:
			var k: Vector2i = ka if c == 0 else kb
			hv = _hash01(k.x, k.y, 610)
			bv = _hash01(k.x, k.y, 611)
		else:
			hv = _hash01(t0.x, t0.y, 612 + salt + c)
			bv = _hash01(t0.x, t0.y, 615 + salt + c)
		mids.append([0.38 + 0.26 * hv, 1.0 + 3.0 * bv])
	var top := []
	var mid := []
	var bot := []
	for c in 4:
		var p: Vector2 = a.lerp(b, cols[c])
		top.append(p)
		mid.append(p + down * float(mids[c][0]) + out * float(mids[c][1]))
		bot.append(p + down)
	var tone := func(i: int, lower: bool) -> Color:
		var t := shade + (_hash01(t0.x, t0.y, 630 + salt + i) - 0.5) * 0.16 + (0.06 if lower else 0.0)
		return rock.darkened(t) if t > 0.0 else rock.lightened(-t)
	for c in 3:
		# each cell is one block of rock in its own shade: an upper and a lower stone
		g.poly([top[c], top[c + 1], mid[c + 1], mid[c]], tone.call(c * 2, false))
		g.poly([mid[c], mid[c + 1], bot[c + 1], bot[c]], tone.call(c * 2 + 1, true))
		# the lit top edge of the lower stone
		g.line(mid[c], mid[c + 1], rock.lightened(0.08).darkened(shade * 0.5), 1.0)
		if _hash01(t0.x, t0.y, 660 + salt + c) < 0.35:
			# moss hanging from the lip over the upper stone
			var k := 0.35 + 0.35 * _hash01(t0.x, t0.y, 665 + salt + c)
			var l: Vector2 = top[c].lerp(top[c + 1], 0.1)
			var r: Vector2 = top[c].lerp(top[c + 1], 0.9)
			g.poly([l, r, r.lerp(mid[c + 1], k * 0.7), (l + r) * 0.5 + down * float(mids[c][0]) * k, l.lerp(mid[c], k * 0.8)],
				grass.darkened(0.2 + shade * 0.4).lerp(rock, 0.2))
	# the grass lip, and tufts hanging over the edge
	var lip := grass.darkened(0.1 + shade * 0.4)
	g.poly([a, b, b + Vector2(0, 3), a + Vector2(0, 3)], lip)
	var along := (b - a).normalized()
	for i in 5:
		if _hash01(t0.x, t0.y, 640 + salt + i) > 0.6:
			continue
		var p: Vector2 = a.lerp(b, (i + 0.3 + 0.4 * _hash01(t0.x, t0.y, 645 + salt + i)) / 5.0)
		var w := 2.0 + 2.0 * _hash01(t0.x, t0.y, 650 + salt + i)
		var l := 4.0 + 6.0 * _hash01(t0.x, t0.y, 655 + salt + i)
		g.tri(p - along * w + Vector2(0, 2), p + along * w + Vector2(0, 2), p + Vector2(along.x * 1.5, l), lip.darkened(0.08))
	# at the foot: a soft shadow on the ground, and a pebble or two
	g.poly([a + down, b + down, b + down + out * 6.0, a + down + out * 6.0], Color(0, 0, 0, 0.14))
	for i in 2:
		if _hash01(t0.x, t0.y, 670 + salt + i) > 0.45:
			continue
		var p: Vector2 = a.lerp(b, 0.15 + 0.7 * _hash01(t0.x, t0.y, 675 + salt + i)) + down + out * (2.5 + 3.0 * _hash01(t0.x, t0.y, 680 + salt + i))
		var r := 2.0 + 2.0 * _hash01(t0.x, t0.y, 685 + salt + i)
		g.poly([p + Vector2(-r, 0), p + Vector2(-r * 0.6, -r * 0.7), p + Vector2(r * 0.5, -r * 0.8), p + Vector2(r, -0.1 * r), p + Vector2(r * 0.4, r * 0.4), p + Vector2(-r * 0.5, r * 0.4)], rock.darkened(shade * 0.6))
		g.poly([p + Vector2(-r * 0.6, -r * 0.7), p + Vector2(r * 0.5, -r * 0.8), p + Vector2(r * 0.6, -r * 0.2), p + Vector2(-r * 0.4, -r * 0.2)], rock.lightened(0.12))


## A stone staircase on tile (x, y) climbing toward stairs[...] (the higher neighbour): the ground
## under it, then four steps from the far one to the near one, each a top and a front face, and the
## staircase's side walls facing the viewer.
func paint_stairs(g: Geo, x: int, y: int, ground_col: Color) -> void:
	var t0 := Vector2i(x, y)
	var up: Vector2i = stairs[t0]
	var top_h := LEVEL_H * level_of(t0 + up)
	var across := Vector2i(up.y, -up.x)
	var steps := 4
	var at := func(u: float, w: float, h: float) -> Vector2:
		# u along the climb (-0.5 at the foot .. 0.5 at the top), w across, h height in pixels
		return iso_flat(x + up.x * u + across.x * w, y + up.y * u + across.y * w) - Vector2(0, h)
	g.poly([at.call(-0.5, -0.5, 0.0), at.call(-0.5, 0.5, 0.0), at.call(0.5, 0.5, 0.0), at.call(0.5, -0.5, 0.0)], ground_col)
	var stone_top := Color("#aab0b8")
	var stone_front := Color("#7f868f")
	var stone_side := Color("#8e8a82")
	var faces_viewer := up.x < 0 or up.y < 0  # the foot is toward the viewer: the step fronts show
	# side walls (the profile of the steps), on the sides that face the viewer
	for w in [-0.5, 0.5]:
		var side_dir: Vector2i = across * (1 if w > 0 else -1)
		if side_dir.x > 0 or side_dir.y > 0:
			var prof: Array = [at.call(-0.5, w, 0.0)]
			for i in steps:
				var u0 := -0.5 + float(i) / steps
				var h1 := top_h * float(i + 1) / steps
				prof.append(at.call(u0, w, h1))
				prof.append(at.call(u0 + 1.0 / steps, w, h1))
			prof.append(at.call(0.5, w, 0.0))
			g.poly(prof, stone_side.darkened(0.2))
	var order: Array = range(steps)
	if faces_viewer:
		order.reverse()  # far (high) steps first
	for i in order:
		var u0 := -0.5 + float(i) / steps
		var u1 := u0 + 1.0 / steps
		var h0 := top_h * float(i) / steps
		var h1 := top_h * float(i + 1) / steps
		if faces_viewer:
			g.poly([at.call(u0, -0.5, h0), at.call(u0, 0.5, h0), at.call(u0, 0.5, h1), at.call(u0, -0.5, h1)], stone_front)
		g.poly([at.call(u0, -0.5, h1), at.call(u0, 0.5, h1), at.call(u1, 0.5, h1), at.call(u1, -0.5, h1)], stone_top)


func paint_blades(g: Geo, c: Vector2, x: int, y: int) -> void:
	for i in 5:
		var bx := c.x - 18 + i * 9 + ((x * 7 + y * 3 + i * 5) % 5)
		var by := c.y - 2 + ((i * 7 + x) % 6)
		g.tri(Vector2(bx - 2, by), Vector2(bx, by - 13), Vector2(bx + 2, by), hsl(110, 0.5, 0.28 + i * 0.02), Geo.STILL, Vector2(A_GRASS, x + i))


func paint_tree(g: Geo, c: Vector2, x: int, y: int) -> void:
	g.ell(c + Vector2(0, 2), 16, 6, Color(0, 0, 0, 0.25))
	g.rect(Rect2(c.x - 3, c.y - 18, 6, 18), Color.html("#6b4a2f"))
	var pine := (x * 13 + y * 7) % 3 == 0
	if pine:
		for i in 3:
			var w := 18.0 - i * 4
			var top := c.y - 22 - i * 11
			g.poly([Vector2(c.x - w, top + 14), Vector2(c.x, top - 12), Vector2(c.x + w, top + 14)], hsl(140, 0.45, 0.26 + i * 0.04))
	else:
		g.ell(c + Vector2(0, -32), 18, 16, hsl(110, 0.42, 0.3))
		g.ell(c + Vector2(-5, -37), 11, 9, hsl(105, 0.45, 0.38))


func paint_rock(g: Geo, c: Vector2) -> void:
	g.ell(c + Vector2(0, 2), 15, 6, Color(0, 0, 0, 0.25))
	g.poly([c + Vector2(-14, 2), c + Vector2(-10, -12), c + Vector2(2, -18), c + Vector2(13, -8), c + Vector2(14, 2)], Color.html("#7d8290"))
	g.poly([c + Vector2(-10, -12), c + Vector2(2, -18), c + Vector2(4, -8), c + Vector2(-6, -5)], Color.html("#a2a7b5"))


## A gate is an opening in the town wall: a walkable tile with wall on both sides.
func is_gate(x: int, y: int) -> bool:
	if Data.tile(x, y) in BLOCKING:
		return false
	var w := D.T.WALL
	return (Data.tile(x - 1, y) == w and Data.tile(x + 1, y) == w) or (Data.tile(x, y - 1) == w and Data.tile(x, y + 1) == w)


func paint_wall(g: Geo, c: Vector2, x: int, y: int) -> void:
	# Wall blocks next to a gate are drawn as taller posts with a flag.
	var gate := is_gate(x + 1, y) or is_gate(x - 1, y) or is_gate(x, y + 1) or is_gate(x, y - 1)
	var h := 30.0 if gate else 18.0
	var hw := TW / 2.0
	var hh := TH / 2.0
	g.poly([c + Vector2(-hw, 0), c + Vector2(0, hh), c + Vector2(0, hh - h), c + Vector2(-hw, -h)], Color.html("#8f8a82"))
	g.poly([c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(0, hh - h), c + Vector2(hw, -h)], Color.html("#77726b"))
	g.poly(diamond(c + Vector2(0, -h), hw, hh), Color.html("#b5afa5"))
	if gate:
		g.rect(Rect2(c.x - 2, c.y - h - 16, 2, 16), Color.html("#c0392b"))
		g.poly([c + Vector2(0, -h - 16), c + Vector2(11, -h - 12), c + Vector2(0, -h - 8)], Color.html("#e9c46a"))


func paint_house(g: Geo, h: Dictionary) -> void:
	# A house of w x 2 tiles (w from "w", default 2): the footprint corners in tile space,
	# lifted into a box with a gabled roof. The door faces +y (down-left on screen).
	var hw := float(h.get("w", 2))
	var x := float(h.x) - 0.5
	var y := float(h.y) - 0.5
	var wh := 50.0  # tall enough for a person-sized door
	var a := iso(x, y)
	var b := iso(x + hw, y)
	var c := iso(x + hw, y + 2)
	var d := iso(x, y + 2)
	var up := Vector2(0, -wh)
	var wall := Color.html(h.wall)
	g.ell((a + c) / 2.0 + Vector2(0, 6), 33 * (hw + 1), 22, Color(0, 0, 0, 0.22))
	g.poly([d, c, c + up, d + up], wall.darkened(0.12))
	g.poly([b, c, c + up, b + up], wall.darkened(0.25))
	# door and windows on the front-left face
	# The door sits in the middle of its tile's front edge, so it is straight ahead of
	# someone standing on the tile in front of it.
	var dt := door_tile(h)
	var door_base := iso(dt.x, dt.y + 0.5)
	# The face runs down-right at half a pixel per pixel, so offsets along it are (dx, dx / 2).
	# The door is a little taller than a villager (about 40 px), with a frame and a knob.
	var door := Color.html(h.door)
	g.poly([door_base + Vector2(-11, -5.5), door_base + Vector2(11, 5.5), door_base + Vector2(11, -37.5), door_base + Vector2(-11, -48.5)], wall.darkened(0.4))
	g.poly([door_base + Vector2(-9, -4.5), door_base + Vector2(9, 4.5), door_base + Vector2(9, -35.5), door_base + Vector2(-9, -44.5)], door)
	g.line(door_base + Vector2(0, 0), door_base + Vector2(0, -40), door.darkened(0.3), 1.0)
	g.ell(door_base + Vector2(5, -15), 1.6, 1.6, Color.html("#e9c46a"), Geo.STILL, 8)
	for i in int(hw):
		if int(h.x) + i == dt.x:
			continue
		var wp := iso(float(h.x) + i, dt.y + 0.5) + Vector2(0, -26)  # one window per other tile
		g.poly([wp + Vector2(-6, -3), wp + Vector2(6, 3), wp + Vector2(6, -9), wp + Vector2(-6, -15)], Color.html("#ffe9a8"))
		g.line(wp + Vector2(0, 0), wp + Vector2(0, -12), wall.darkened(0.3), 1.0)
		g.line(wp + Vector2(-6, -9), wp + Vector2(6, -3), wall.darkened(0.3), 1.0)
	# roof: ridge runs along the x axis
	var ridge_up := Vector2(0, -wh - 30)
	var r1 := iso(x, y + 1) + ridge_up
	var r2 := iso(x + hw, y + 1) + ridge_up
	var roof := Color.html(h.roof)
	g.poly([a + up, b + up, r2, r1], roof.darkened(0.15))
	g.poly([d + up + Vector2(0, 3), c + up + Vector2(0, 3), r2, r1], roof)
	g.poly([b + up, c + up + Vector2(0, 3), r2], roof.darkened(0.3))
	if h.has("icon"):
		# on the side of the door with more wall
		var right := dt.x < int(h.x) + int(hw) - 1
		paint_sign(g, door_base + (Vector2(21, -40) if right else Vector2(-21, -50)), String(h.icon), Color.html(h.get("em", "#ffd166")))


# ---------- inside rooms: floor, walls, furniture ----------
# Back walls (row 0 and column 0) are tall panels with windows and pictures; the front walls
# are low ledges so you can see into the room. Colours come from interiors.json.

const WOOD := Color("#8a5a33")
const ROOM_WALL_H := 84.0


func _room_color(key: String, fallback: String) -> Color:
	return Color.html(String(Data.world.get(key, fallback)))


func paint_floor(g: Geo, x: int, y: int, tl: int) -> void:
	var c := iso(x, y)
	var ex := Vector2(16, 8)
	var ey := Vector2(-16, 8)
	var fl := _room_color("floor", "#a97c50")
	var col := fl.lightened(float((x * 7 + y * 13) % 3) * 0.03)
	if tl == D.T.IWALL:
		col = fl.darkened(0.45)
	var d := Vector2(0, 8)
	g.poly([c - ex + ey, c + ex + ey, c + ex + ey + d, c - ex + ey + d], col.darkened(0.5))
	g.poly([c + ex - ey, c + ex + ey, c + ex + ey + d, c + ex - ey + d], col.darkened(0.35))
	g.poly(diamond(c, 32, 16), col)
	if tl != D.T.IWALL:
		for k in [-0.34, 0.34]:  # planks
			g.line(c - ex + ey * k * 2.0, c + ex + ey * k * 2.0, col.darkened(0.18), 1.0)
	if tl == D.T.RUG:
		var rug := _room_color("rug", "#b8442f")
		g.poly(diamond(c, 30, 15), rug)
		g.poly(diamond(c, 17, 8.5), rug.lightened(0.25))
		g.poly(diamond(c, 8, 4), rug.darkened(0.2))
	elif tl == D.T.STAIRS_DOWN:  # the stairwell: an opening in the floor with steps going down
		g.poly(diamond(c, 28, 14), Color.html("#2b2118"))
		var wood := WOOD.darkened(0.1)
		for i in 4:  # steps, lower and darker toward the far end of the opening
			var k := 0.75 - i * 0.22
			var o := c + Vector2(0, 2.5 * i)
			g.poly([o + Vector2(-28 * k, 0), o + Vector2(0, -14 * k), o + Vector2(28 * k, 0), o + Vector2(0, 14 * k)], wood.darkened(0.15 * i))
		g.poly([c + Vector2(-28, 0), c + Vector2(0, -14), c + Vector2(0, -11), c + Vector2(-22, 0)], fl.darkened(0.3))
		g.poly([c + Vector2(0, -14), c + Vector2(28, 0), c + Vector2(22, 0), c + Vector2(0, -11)], fl.darkened(0.2))
	elif tl == D.T.EXIT:
		g.poly(diamond(c, 30, 15), Color(1, 0.95, 0.7, 0.35))  # daylight through the doorway
		g.poly(diamond(c + Vector2(0, -2), 16, 8), Color.html("#6b4a2f"))  # door mat


func paint_iwall(g: Geo, c: Vector2, x: int, y: int) -> void:
	var wall := _room_color("wall", "#eadcbc")
	var trim := _room_color("trim", "#7a4a2e")
	var ex := Vector2(16, 8)
	var ey := Vector2(-16, 8)
	var up := Vector2(0, -ROOM_WALL_H)
	var a: Vector2
	var b: Vector2
	var shade := 0.0
	if y == 0 and x > 0 and x < Data.map_w - 1:
		a = c - ex + ey  # the edge facing the room (+y)
		b = c + ex + ey
		shade = 0.05
	elif x == 0 and y > 0 and y < Data.map_h - 1:
		a = c + ex - ey  # the edge facing the room (+x)
		b = c + ex + ey
		shade = 0.2
	else:
		if y == 0 or x == 0:
			return  # back corner
		# front walls: a low ledge, so the room stays visible
		var lo := Vector2(0, -10)
		g.poly([c - ex + ey, c + ex + ey, c + ex + ey + lo, c - ex + ey + lo], wall.darkened(0.15))
		g.poly([c + ex + ey, c + ex - ey, c + ex - ey + lo, c + ex + ey + lo], wall.darkened(0.3))
		g.poly([c - ex - ey + lo, c + ex - ey + lo, c + ex + ey + lo, c - ex + ey + lo], trim)
		return
	var face := wall.darkened(shade)
	if _wall_pics() == "":  # stone or timbered walls are pictures under this row (_room_stone)
		g.poly([a, b, b + up, a + up], face)
	g.poly([a, b, b + Vector2(0, -7), a + Vector2(0, -7)], trim)  # skirting board
	g.poly([a + up, b + up, b + up + Vector2(0, 6), a + up + Vector2(0, 6)], trim.lightened(0.1))
	var m := (a + b) / 2.0
	match (x + y) % 3:
		1:  # window with daylight
			var w0 := a.lerp(b, 0.25)
			var w1 := a.lerp(b, 0.75)
			g.poly([w0 + Vector2(0, -60), w1 + Vector2(0, -60), w1 + Vector2(0, -32), w0 + Vector2(0, -32)], trim)
			g.poly([w0 + Vector2(1.5, -58), w1 + Vector2(-1.5, -58), w1 + Vector2(-1.5, -34), w0 + Vector2(1.5, -34)], Color.html("#bfe6ff"))
			g.line(m + Vector2(0, -58), m + Vector2(0, -34), trim, 1.5)
		2:  # a small framed picture (unless a KayKit shelf or banner hangs there, _room_wall_decor)
			if _wall_decor_name(x, y) != "" or _behind_tall(x, y):
				return
			var p0 := a.lerp(b, 0.36)
			var p1 := a.lerp(b, 0.64)
			g.poly([p0 + Vector2(0, -56), p1 + Vector2(0, -56), p1 + Vector2(0, -40), p0 + Vector2(0, -40)], trim)
			var pic := Color.from_hsv(float((x * 37 + y * 11) % 10) / 10.0, 0.35, 0.8)
			g.poly([p0 + Vector2(1.5, -54.5), p1 + Vector2(-1.5, -54.5), p1 + Vector2(-1.5, -41.5), p0 + Vector2(1.5, -41.5)], pic)


## An upright box standing on the floor: half-extents ax, ay in tiles, from height h0 to h1.
## `off` moves it (in tiles) from the tile centre, e.g. toward the back wall.
func _box(g: Geo, c: Vector2, ax: float, ay: float, h0: float, h1: float, top: Color, left: Color, right: Color, off := Vector2.ZERO) -> void:
	var o := c + Vector2(32, 16) * off.x + Vector2(-32, 16) * off.y
	var ex := Vector2(32, 16) * ax
	var ey := Vector2(-32, 16) * ay
	var lo := Vector2(0, -h0)
	var hi := Vector2(0, -h1)
	var T := o - ex - ey
	var R := o + ex - ey
	var B := o + ex + ey
	var L := o - ex + ey
	g.poly([L + lo, B + lo, B + hi, L + hi], left)
	g.poly([B + lo, R + lo, R + hi, B + hi], right)
	g.poly([T + hi, R + hi, B + hi, L + hi], top)


# ---------- KayKit furniture (owner: "decorate the place with this pack"; tools/nature_bake bakes
# assets/kaykit/room/, kinds "room", "roomwall" and "roomstairs") ----------

## Per furniture tile: [picture, drawing scale, lift (px) of an optional piece set on top, its picture].
func _room_props(tl: int) -> Array:
	match tl:
		D.T.BED: return [["kaykit/room/bed_frame", 0.95]]
		D.T.TABLE: return [["kaykit/room/table_medium_tablecloth_decorated_B", 0.85]]
		D.T.SMALLTABLE: return [["kaykit/room/table_small_decorated_A", 0.95]]
		D.T.CHAIR: return [["kaykit/room/stool", 1.0]]
		D.T.SEAT: return [["kaykit/room/chair", 1.0]]
		D.T.BARREL: return [["kaykit/room/barrel_large", 0.7, 19.0, "kaykit/room/bottle_A_labeled_green"], ["kaykit/room/barrel_small_stack", 0.8]]
		D.T.CRATE: return [["kaykit/room/crates_stacked", 0.75]]
		D.T.KEG: return [["kaykit/room/keg_decorated", 0.7]]
		D.T.TRUNK: return [["kaykit/room/trunk_medium_A", 1.0, 10.0, "kaykit/room/plate_food_A"]]
		D.T.CANDLES: return [["kaykit/room/candle_triple", 1.0]]
		D.T.SHELF: return [["tavern/Cupboard", 1.0]]
		D.T.FIREPLACE: return [["tavern/Fireplace", 1.0]]
	return []


## One of the baked turns of `base` ("kaykit/room/chair" -> "kaykit/room/chair@90"), picked per tile.
## The way a bed at (x, y) runs from its pillow to its foot (the story's opening lays the hero in it).
## Measured on the baked pictures: at turn 0 the KayKit bed's pillow is at -y (up-right on screen), at
## turn 90 at -x (up-left); its turn is _turn_of's (only 0 and 90 are baked).
const BED_FOOT := {0: Vector2(0, 1), 90: Vector2(1, 0), 180: Vector2(0, -1), 270: Vector2(-1, 0)}
func bed_foot(x: int, y: int) -> Vector2:
	var name := _turn_of("kaykit/room/bed_frame", x, y)
	return BED_FOOT.get(int(name.get_slice("@", 1)), Vector2(1, 0)) if name != "" else Vector2(1, 0)


## The middle of the bed's mattress, in tiles from the tile's middle: the KayKit bed's mattress and
## pillow lie toward the back of its frame, behind a wide front rail. Measured in the hero's house
## (turn 90: 0.2 tile toward -y, judged on screenshots); turn 0 is its mirror image.
const BED_MID := {0: Vector2(-0.2, 0), 90: Vector2(0, -0.2)}
func bed_mid(x: int, y: int) -> Vector2:
	var name := _turn_of("kaykit/room/bed_frame", x, y)
	return BED_MID.get(int(name.get_slice("@", 1)), Vector2.ZERO) if name != "" else Vector2.ZERO


## Puts the hero at a spot in tiles (anywhere while a scene moves him; a whole tile to end on).
func place_hero(p: Vector2) -> void:
	hero_f = p
	step_from = p
	prog = 1.0
	px = roundi(p.x)
	py = roundi(p.y)
	from = Vector2i(px, py)
	to = from


func _turn_of(base: String, x: int, y: int) -> String:
	var turns: Array = []
	for d in [0, 90, 180, 270]:
		if Data.nature().has("%s@%d" % [base, d]):
			turns.append(d)
	if turns.is_empty():
		return ""
	return "%s@%d" % [base, turns[int(_hash01(x, y, 140) * turns.size()) % turns.size()]]


func _sprite_at(depth: float, name: String, foot: Vector2, k: float) -> void:
	var e: Dictionary = Data.nature()[name].iso
	var sc: float = float(e.scale) * k
	var key := _key(depth)
	if not sprite_paint.has(key):
		sprite_paint[key] = []
	sprite_paint[key].append([e.tex, Rect2(foot - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)])


## A furniture tile as a KayKit picture (with its shadow, and what stands on top); false if there is none.
func _room_furniture(s: float, c: Vector2, x: int, y: int, tl: int) -> bool:
	var opts := _room_props(tl)
	if opts.is_empty():
		return false
	var p: Array = opts[int(_hash01(x, y, 141) * opts.size()) % opts.size()]
	var name := _turn_of(String(p[0]), x, y)
	if name == "":
		return false
	if tl == D.T.SEAT:
		name = _seat_facing_table(String(p[0]), x, y, name)
	var foot := c
	if TO_WALL.has(String(p[0])) and (x == 1 or y == 1):
		# a tall piece against a back wall faces out of it: turn 0 faces +y (wall row 0), 90 faces +x
		var along_y := y == 1
		name = "%s@%d" % [p[0], 0 if along_y else 90]
		if not Data.nature().has(name):
			return false
		foot += (Vector2(32, -16) if along_y else Vector2(-32, -16)) * float(TO_WALL[p[0]])
	_add_prop(s + 0.2, func(g: Geo) -> void: g.ell(foot + Vector2(0, 3), 20, 8, Color(0, 0, 0, 0.2)))
	_sprite_at(s + 0.2, name, foot, float(p[1]))
	if tl == D.T.FIREPLACE and Data.world.get("fire", true):
		var at0 := name.ends_with("@0")
		var out := Vector2(-32, 16) if at0 else Vector2(32, 16)  # out of the opening, one tile
		var fire := foot + (FIRE_AT if at0 else Vector2(-FIRE_AT.x, FIRE_AT.y))
		campfires.append([s + 0.25, fire, _hash01(x, y, 401), out])
	if p.size() > 3:
		var top := _turn_of(String(p[3]), x, y)
		if top != "":
			_sprite_at(s + 0.21, top, c + Vector2(0, -float(p[2])), 1.0)
	return true


## The tall tavern pieces stand against a back wall, pushed this far toward it (tiles) from the tile's middle.
const TO_WALL := {"tavern/Cupboard": 0.16, "tavern/Fireplace": 0.0}
## The foot of the hearth's fire, on the logs in the opening, from the fireplace's foot in its @0 picture
## (map px, measured on the baked picture: the model is centred on its chimney, not on the opening);
## the @90 picture is its mirror image.
const FIRE_AT := Vector2(-7.5, 1.0)


## The fire in a room's fireplace (owner: "a better animation for fire in the fireplace"), drawn with
## map_fire.gdshader like the shrines' campfires: firelight on the floor in front of the hearth and a glow
## inside it, a bed of glowing coals, four flickering flames (back and sides smaller) and rising sparks.
## m is the middle of the fire, out one tile out of the opening (screen px).
func _paint_hearth_fire(ci: CanvasItem, m: Vector2, seed: float, out: Vector2) -> void:
	var f: Vector2 = m - ci.position
	var floor_glow: Vector2 = f + out * 0.4
	ci.draw_rect(Rect2(floor_glow + Vector2(-36, -16), Vector2(72, 32)), Color(seed, 1, 0))  # firelight on the floor
	ci.draw_rect(Rect2(f + Vector2(-15, -22), Vector2(30, 26)), Color(fposmod(seed + 0.5, 1.0), 1, 0))  # glow in the hearth
	ci.draw_rect(Rect2(f + Vector2(-6, -2), Vector2(12, 5)), Color(seed, 0, 0.5))  # the coals
	var side := Vector2(-out.x, out.y).normalized() * 3.5  # along the hearth (the wall's direction on screen)
	for fl in [[-side * 0.3 - out * 0.04, Vector2(6, 12), 0.53], [side, Vector2(6, 10), 0.37], [-side, Vector2(5, 9), 0.71], [Vector2(0, 1), Vector2(9, 17), 0.0]]:
		var base: Vector2 = f + fl[0]
		var size: Vector2 = fl[1]
		ci.draw_rect(Rect2(base - Vector2(size.x / 2, size.y), size), Color(fposmod(seed + fl[2], 1.0), 0, 0))
	ci.draw_rect(Rect2(f + Vector2(-8, -24), Vector2(16, 24)), Color(seed, 0, 1))  # sparks (map_fire.gdshader SPARKS_RECT)


## A chair next to a table is turned to face it. The KayKit chair model faces -X (its backrest is at
## +X), so its pictures face: turn 0 tile -x, 90 +y, 180 +x, 270 -y.
func _seat_facing_table(base: String, x: int, y: int, fallback: String) -> String:
	for d in [[Vector2i(0, 1), 90], [Vector2i(1, 0), 180], [Vector2i(0, -1), 270], [Vector2i(-1, 0), 0]]:
		var t: Vector2i = Vector2i(x, y) + (d[0] as Vector2i)
		if t.x < 0 or t.y < 0 or t.x >= Data.map_w or t.y >= Data.map_h:
			continue
		if Data.tile(t.x, t.y) in [D.T.TABLE, D.T.SMALLTABLE]:
			var name := "%s@%d" % [base, d[1]]
			if Data.nature().has(name):
				return name
	return fallback


## Back-wall tile (x, y) stands behind a tall piece (stairs, fireplace, shelves) that would cover
## anything hung on it, so nothing is.
func _behind_tall(x: int, y: int) -> bool:
	var front := Vector2i(x, 1) if y == 0 else Vector2i(1, y)
	return Data.tile(front.x, front.y) in [D.T.STAIRS_UP, D.T.FIREPLACE, D.T.SHELF, D.T.POTIONS]


## Rooms with "walls": "stone" have stone back walls (owner: "make the walls stone like the outside"),
## pictures made by tools/nature_bake/room_stone.py from the houses' stone; "walls": "timber" have
## half-timbered ones like the upper floors outside (owner: "make the inside to match"), made by
## room_timber.py. They are drawn just behind the wall's row so the windows, pictures and trim go over them.
func _wall_pics() -> String:
	if not Data.is_indoors():
		return ""
	return String(Data.world.get("walls", ""))


func _room_stone(s: float, c: Vector2, x: int, y: int) -> void:
	var kind := _wall_pics()
	if kind == "":
		return
	var side := ""
	var tl := Vector2.ZERO
	var n := 0
	if y == 0 and x > 0 and x < Data.map_w - 1:
		side = "row"
		tl = c + Vector2(-32, -ROOM_WALL_H)  # a = c - ex + ey = c + (-32, 0), the face's left end
		n = (2 * x) % 3  # the stone repeats every 1.5 tiles: the tile's offset into it
	elif x == 0 and y > 0 and y < Data.map_h - 1:
		side = "col"
		tl = c + Vector2(0, -ROOM_WALL_H)  # b = c + ex + ey = c + (0, 16), the face's left end
		n = (2 * y) % 3
	else:
		return
	var path := "res://art/rooms/%s_%s_%d.png" % [kind, side, n]
	if not ResourceLoader.exists(path):
		return
	var key := _key(s - 0.1)
	if not sprite_paint.has(key):
		sprite_paint[key] = []
	sprite_paint[key].append([load(path), Rect2(tl, Vector2(32, ROOM_WALL_H + 16))])


## The KayKit piece hung on back-wall tile (x, y) (where a framed picture would be), or "".
func _wall_decor_name(x: int, y: int) -> String:
	if not Data.is_indoors() or (x + y) % 3 != 2:
		return ""
	var back := (y == 0 and x > 0 and x < Data.map_w - 1) or (x == 0 and y > 0 and y < Data.map_h - 1)
	if not back:
		return ""
	if _behind_tall(x, y):
		return ""
	var base: String = ["kaykit/room/shelves_stocked", "kaykit/room/banner_patternA_red", "kaykit/room/shelf_small_candles"][(x * 5 + y * 3) % 3]
	var name := "%s@%d" % [base, 0 if y == 0 else 90]  # 0 faces +y (the wall along row 0), 90 faces +x
	return name if Data.nature().has(name) else ""


const WALL_DECOR_LIFT := {"kaykit/room/shelves_stocked": 16.0, "kaykit/room/banner_patternA_red": 12.0, "kaykit/room/shelf_small_candles": 34.0}


func _room_wall_decor(s: float, x: int, y: int) -> void:
	var name := _wall_decor_name(x, y)
	if name == "":
		return
	var face := iso(x, 0.5) if y == 0 else iso(0.5, y)  # the wall's face toward the room, at the floor
	_sprite_at(s + 0.3, name, face + Vector2(0, -float(WALL_DECOR_LIFT[name.get_slice("@", 0)])), 1.0)


const STAIRS_SCALE := 0.85  # the KayKit stairs (6 m long) fill two tiles


## Stairs up ("^" tiles, two in a row, climbing toward the wall at their top end): one KayKit picture,
## drawn with the bottom tile; its foot point is the top end, against the wall.
func _room_stairs(s: float, x: int, y: int) -> void:
	var t := Vector2i(x, y)
	var dir := Vector2i.ZERO
	for d in DIRS:
		var n: Vector2i = t + d
		if Data.tile(n.x, n.y) == D.T.STAIRS_UP:
			dir = d
	if dir == Vector2i.ZERO:
		return
	var top: Vector2i = t + dir
	if Data.tile(top.x + dir.x, top.y + dir.y) != D.T.IWALL:
		return  # this is the top tile; the bottom one draws the stairs
	var name := ""
	for d in [0, 90, 180, 270]:
		var n := "kaykit/room/stairs_wood_decorated@%d" % d
		var cl: Array = Data.nature().get(n, {}).get("climb", [])
		if cl.size() == 2 and Vector2i(int(cl[0]), int(cl[1])) == dir:
			name = n
	if name == "":
		return
	var foot := iso(top.x + dir.x * 0.5, top.y + dir.y * 0.5)
	_add_prop(s + 0.2, func(g: Geo) -> void: g.ell(iso(x, y), 30, 12, Color(0, 0, 0, 0.18)))
	_sprite_at(s + 0.2, name, foot, STAIRS_SCALE)


func _wood_box(g: Geo, c: Vector2, ax: float, ay: float, h0: float, h1: float, col: Color, off := Vector2.ZERO) -> void:
	_box(g, c, ax, ay, h0, h1, col.lightened(0.12), col.darkened(0.1), col.darkened(0.3), off)


func paint_furniture(g: Geo, c: Vector2, x: int, y: int, tl: int) -> void:
	var trim := _room_color("trim", "#7a4a2e")
	# the KayKit-only pieces, drawn like their nearest kin when there are no pictures
	tl = {D.T.SEAT: D.T.CHAIR, D.T.SMALLTABLE: D.T.TABLE, D.T.KEG: D.T.BARREL, D.T.TRUNK: D.T.CRATE}.get(tl, tl)
	g.ell(c + Vector2(0, 3), 22, 9, Color(0, 0, 0, 0.18))
	match tl:
		D.T.TABLE:
			for o in [Vector2(-0.3, -0.3), Vector2(0.3, -0.3), Vector2(-0.3, 0.3), Vector2(0.3, 0.3)]:
				_wood_box(g, c, 0.04, 0.04, 0, 17, WOOD.darkened(0.2), o)
			_wood_box(g, c, 0.4, 0.4, 17, 21, WOOD)
			g.ell(c + Vector2(4, -24), 4, 2.5, Color.html("#f4efe4"), Geo.STILL, 10)  # a cup
		D.T.CHAIR:
			for o in [Vector2(-0.12, -0.12), Vector2(0.12, -0.12), Vector2(-0.12, 0.12), Vector2(0.12, 0.12)]:
				_wood_box(g, c, 0.03, 0.03, 0, 11, WOOD.darkened(0.25), o)
			_wood_box(g, c, 0.17, 0.17, 11, 14, WOOD.lightened(0.05))
		D.T.BED:
			_wood_box(g, c, 0.42, 0.44, 0, 12, WOOD)
			_box(g, c, 0.4, 0.3, 12, 17, trim.lightened(0.25), trim, trim.darkened(0.25), Vector2(0, 0.12))
			_box(g, c, 0.3, 0.1, 12, 19, Color.html("#f8f4ea"), Color.html("#e2dccd"), Color.html("#cfc7b4"), Vector2(0, -0.3))
		D.T.SHELF, D.T.POTIONS:
			var wood := WOOD.darkened(0.15) if tl == D.T.SHELF else WOOD.lightened(0.1)
			var off := Vector2(0, -0.28)
			_wood_box(g, c, 0.44, 0.18, 0, 58, wood, off)
			var o := c + Vector2(-32, 16) * (-0.28 + 0.18)  # front face line of the shelf
			var fa := o + Vector2(-32, 16) * 0.0 + Vector2(-14, -7)
			var fb := o + Vector2(14, 7)
			for row in 3:
				var h := 12.0 + row * 16.0
				g.line(fa + Vector2(0, -h + 2), fb + Vector2(0, -h + 2), wood.darkened(0.35), 1.5)
				for i in 5:
					var bp := fa.lerp(fb, (i + 0.5) / 5.0)
					if tl == D.T.SHELF:
						var bc := Color.from_hsv(float((x * 3 + y * 5 + i * 7 + row) % 9) / 9.0, 0.5, 0.65)
						g.poly([bp + Vector2(-2, -h - 10), bp + Vector2(2, -h - 8), bp + Vector2(2, -h + 1), bp + Vector2(-2, -h - 1)], bc)
					else:
						var pc: Color = [Color.html("#ff5d5d"), Color.html("#5aa9ff"), Color.html("#5ee08a"), Color.html("#ffd166")][(i + row + x) % 4]
						g.ell(bp + Vector2(0, -h - 3), 2.6, 3.4, pc, Geo.STILL, 10)
						g.rect(Rect2(bp.x - 0.8, bp.y - h - 9, 1.6, 3), pc.darkened(0.3))
		D.T.FIREPLACE:
			var stone := Color.html("#9a958c")
			var off := Vector2(0, -0.25)
			_box(g, c, 0.42, 0.22, 0, 46, stone.lightened(0.1), stone, stone.darkened(0.25), off)
			_box(g, c, 0.46, 0.25, 46, 50, trim.lightened(0.1), trim, trim.darkened(0.25), off)
			_box(g, c, 0.18, 0.14, 50, ROOM_WALL_H, stone.lightened(0.05), stone.darkened(0.05), stone.darkened(0.3), Vector2(0, -0.32))
			var front := c + Vector2(-32, 16) * (-0.25 + 0.22)
			var f0 := front + Vector2(-9, -4.5)
			var f1 := front + Vector2(9, 4.5)
			g.poly([f0, f1, f1 + Vector2(0, -24), f0 + Vector2(0, -24)], Color.html("#2b2118"))
			var fire_mid := (f0 + f1) / 2.0
			if Data.world.get("fire", true):
				g.ell(fire_mid + Vector2(0, -6), 14, 10, Color(1, 0.6, 0.2, 0.3), Vector2(A_GLOW, 0))
				g.poly([fire_mid + Vector2(-7, 0), fire_mid + Vector2(0, -16), fire_mid + Vector2(7, 0)], Color.html("#ff7a45"), Vector2(A_BOB, 1.0))
				g.poly([fire_mid + Vector2(-4, 0), fire_mid + Vector2(0, -10), fire_mid + Vector2(4, 0)], Color.html("#ffd166"), Vector2(A_BOB, 2.5))
		D.T.BARREL:
			var bw := Color.html("#7a4a2a")
			g.ell(c, 12, 6, bw.darkened(0.3), Geo.STILL, 14)
			g.rect(Rect2(c.x - 12, c.y - 26, 12, 26), bw.darkened(0.05))
			g.rect(Rect2(c.x, c.y - 26, 12, 26), bw.darkened(0.3))
			g.ell(c + Vector2(0, -26), 12, 6, bw.lightened(0.15), Geo.STILL, 14)
			for h in [6.0, 20.0]:
				g.line(c + Vector2(-12, -h), c + Vector2(12, -h), Color.html("#3a2a1c"), 1.5)
		D.T.CRATE:
			var cw := Color.html("#b88a55")
			_wood_box(g, c, 0.3, 0.3, 0, 24, cw)
			var l0 := c + Vector2(-19, 0)
			var l1 := c + Vector2(0, 9.5)
			g.line(l0 + Vector2(0, -2), l1 + Vector2(0, -22), cw.darkened(0.35), 1.2)
			g.line(l0 + Vector2(0, -22), l1 + Vector2(0, -2), cw.darkened(0.35), 1.2)
		D.T.PLANT:
			var pot := Color.html("#b8613a")
			_box(g, c, 0.14, 0.14, 0, 12, pot.lightened(0.1), pot, pot.darkened(0.25))
			var leaf := Color.html("#4f9a4c")
			for i in 5:
				var a := -PI / 2 + (i - 2) * 0.55
				g.ell(c + Vector2(cos(a) * 9, -22 + sin(a) * 8), 6, 4, leaf.lightened(i * 0.04), Geo.STILL, 10)
			if String(Data.world.get("name", "")).contains("Maren"):
				g.ell(c + Vector2(0, -30), 4, 4, Color.html("#e8f4ff"), Vector2(A_GLOW, 0))
		D.T.COUNTER:
			_wood_box(g, c, 0.45, 0.32, 0, 26, WOOD)
			_wood_box(g, c, 0.47, 0.34, 26, 29, WOOD.lightened(0.2))
			g.ell(c + Vector2(-6, -33), 3.5, 4, Color.html("#5ee08a"), Geo.STILL, 10)  # a jar
			g.rect(Rect2(c.x + 2, c.y - 33, 9, 4), Color.html("#f4efe4"))  # a book


# ---------- the castle and the town wall from the Kenney Castle Kit (owner's choice) ----------
# Baked pictures (kinds "castle", "townwall", "towncorner", "towngate"; tools/nature_bake). Without
# them the drawn castle and ramparts below are used.

## Draws part `src` of a picture at `dest` (map coordinates).
func _paint_region(ci: CanvasItem, tex: Texture2D, dest: Rect2, src: Rect2) -> void:
	ci.draw_texture_rect_region(tex, Rect2(dest.position - ci.position, dest.size), src)


func _wallish(x: int, y: int) -> bool:
	return Data.tile(x, y) == D.T.WALL or is_gate(x, y)


## The town wall tile (x, y) as a picture: a round tower at a corner, a square tower with a flag on
## both sides of a gate, otherwise a stretch of wall with its battlements on the outer side.
## Collected in wall_pics; the layers are made once `props` exists.
func _town_wall_picture(s: float, x: int, y: int) -> bool:
	var name := ""
	if is_gate(x + 1, y) or is_gate(x - 1, y) or is_gate(x, y + 1) or is_gate(x, y - 1):
		name = _first_of("towngate")
	elif (_wallish(x - 1, y) or _wallish(x + 1, y)) and (_wallish(x, y - 1) or _wallish(x, y + 1)):
		name = _first_of("towncorner")
	else:
		var out := Vector2i(0, 1)
		var tw: Dictionary = Data.world.get("town", {})
		if _wallish(x - 1, y) or _wallish(x + 1, y):  # runs along x: out is -y or +y
			if not tw.is_empty() and y * 2 <= int(tw.y0) + int(tw.y1):
				out = Vector2i(0, -1)
		else:  # runs along y: out is -x or +x
			out = Vector2i(1, 0)
			if not tw.is_empty() and x * 2 <= int(tw.x0) + int(tw.x1):
				out = Vector2i(-1, 0)
		for n in _nature_kind("townwall"):
			var o: Array = Data.nature()[n].get("out", [])
			if o.size() == 2 and Vector2i(int(o[0]), int(o[1])) == out:
				name = n
	if name == "":
		return false
	var e: Dictionary = Data.nature()[name].iso
	var sc: float = float(e.scale)
	wall_pics.append([s + 0.3, e.tex, Rect2(iso(x, y) - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)])
	return true


func _first_of(kind: String) -> String:
	var names := _nature_kind(kind)
	return names[0] if not names.is_empty() else ""


## The castle as one baked picture, centred on its footprint. Too big for one depth, it is cut into
## upright strips half a tile wide; each strip is sorted at the depth of the frontmost castle tile in
## its column, so people in front of any part of the castle are drawn over it and people behind it
## (outside the town wall) are hidden by it.
func _castle_picture(cs: Dictionary) -> bool:
	var name := _first_of("castle")
	if name == "":
		return false
	var e: Dictionary = Data.nature()[name].iso
	var sc: float = float(e.scale)
	var x0 := int(cs.x)
	var y0 := int(cs.y)
	var x1 := x0 + int(cs.w) - 1
	var y1 := y0 + int(cs.d) - 1
	var foot := iso((x0 + x1) / 2.0, (y0 + y1) / 2.0)
	var rect := Rect2(foot - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)
	shadow_pics.append([e.tex, rect, foot.y])
	var half := TW / 2.0
	var mid := (x0 + x1 - y0 - y1) / 2.0  # the footprint's middle column (x - y)
	var k0 := floori((rect.position.x - foot.x) / half)
	var k1 := ceili((rect.end.x - foot.x) / half)
	for k in range(k0, k1):
		var a := maxf(foot.x + k * half, rect.position.x)
		var b := minf(foot.x + (k + 1) * half, rect.end.x)
		if b <= a:
			continue
		# the castle tiles whose diamond covers this strip: columns x - y = mid + k and mid + k + 1
		var kk := clampi(k, int(x0 - y1 - mid), int(x1 - y0 - mid) - 1)
		var depth := -1.0
		for x in range(x0, x1 + 1):
			for y in range(y0, y1 + 1):
				var col := x - y - mid
				if col >= kk and col <= kk + 1:
					depth = maxf(depth, x + y)
		var dest := Rect2(a, rect.position.y, b - a, rect.size.y)
		var src := Rect2((a - rect.position.x) / sc, 0, (b - a) / sc, float(e.h))
		var l := _new_layer(props, depth + 0.45, _paint_region.bind(e.tex, dest, src), false)
		see_through.append([l, dest, depth + 0.45])
	return true


## Tall pictures (the town wall, the castle strips) in front of the hero turn see-through, so the
## hero is never lost behind them.
func _update_see_through(pf: Vector2) -> void:
	if see_through.is_empty():
		return
	var foot := iso(pf.x, pf.y)
	var hr := Rect2(foot.x - 12, foot.y - 40, 24, 38)
	var hd := pf.x + pf.y + 0.5
	for st in see_through:
		var a := 0.45 if st[2] > hd and (st[1] as Rect2).intersects(hr) else 1.0
		var l: Node2D = st[0]
		if not is_equal_approx(l.modulate.a, a):
			l.modulate.a = move_toward(l.modulate.a, a, 0.12)


# ---------- the drawn castle (used when there is no castle picture) ----------
# Too big to sort by one depth, so it is split into layers:
#  - each tile of the two visible walls is its own layer, sorted at that tile's depth;
#  - the lower part of the left, right and front towers likewise;
#  - everything above head height (roof platform, battlements, keep, tower tops) is one layer
#    sorted just after the tiles behind the castle, since nobody walking by reaches that high.

const CASTLE_WALL_H := 84.0
const CASTLE_TOWER_H := 124.0
const CASTLE_TOWER_R := 17.0


func _build_castle(cs: Dictionary) -> void:
	var x0 := int(cs.x)
	var y0 := int(cs.y)
	var w := int(cs.w)
	var dd := int(cs.d)
	var xr := x0 + w - 1  # column of the right (+x) wall
	var yf := y0 + dd - 1  # row of the front (+y) wall
	for x in range(x0, x0 + w):
		var painters: Array = [_castle_front_seg.bind(cs, x)]
		if x == xr:  # the front corner tile also carries the last piece of the right wall
			painters.append(_castle_right_seg.bind(cs, yf))
		_new_layer(props, x + yf + 0.45, _batched(painters))
	for y in range(y0, yf):
		_new_layer(props, xr + y + 0.45, _batched([_castle_right_seg.bind(cs, y)]))
	var c := _castle_corners(cs)
	_new_layer(props, x0 + yf + 0.47, _batched([_castle_tower.bind(cs, c.d, 0.0, CASTLE_WALL_H)]))
	_new_layer(props, xr + y0 + 0.47, _batched([_castle_tower.bind(cs, c.b, 0.0, CASTLE_WALL_H)]))
	_new_layer(props, xr + yf + 0.47, _batched([_castle_tower.bind(cs, c.c, 0.0, CASTLE_WALL_H)]))
	var behind := maxf(xr + y0 - 1, x0 - 1 + yf) + 0.5
	_new_layer(props, behind, _batched([_castle_top.bind(cs)]))


func _castle_corners(cs: Dictionary) -> Dictionary:
	var x := float(cs.x) - 0.5
	var y := float(cs.y) - 0.5
	var w := float(cs.w)
	var dd := float(cs.d)
	return {"a": iso(x, y), "b": iso(x + w, y), "c": iso(x + w, y + dd), "d": iso(x, y + dd)}


## The front (+y) wall in front of tile column x: stone, slit window, the gate in the middle, banners.
func _castle_front_seg(g: Geo, cs: Dictionary, x: int) -> void:
	var yf := float(cs.y) + float(cs.d) - 0.5
	var p0 := iso(x - 0.5, yf)
	var p1 := iso(x + 0.5, yf)
	var up := Vector2(0, -CASTLE_WALL_H)
	var wall := Color.html(cs.wall)
	g.poly([p0, p1, p1 + up, p0 + up], wall.darkened(0.12))
	g.line(p0 + Vector2(0, -28), p1 + Vector2(0, -28), wall.darkened(0.2), 1.0)
	g.line(p0 + Vector2(0, -56), p1 + Vector2(0, -56), wall.darkened(0.2), 1.0)
	var mid := (p0 + p1) / 2.0
	var center := int(cs.x) + int(cs.w) / 2
	if x == center:
		# arched gate with a portcullis
		var g0 := p0.lerp(p1, 0.12)
		var g1 := p0.lerp(p1, 0.88)
		var stone := wall.darkened(0.35)
		g.poly([g0 + Vector2(-3, 1), g1 + Vector2(3, 3), g1 + Vector2(3, -46), mid + Vector2(0, -62), g0 + Vector2(-3, -48)], stone)
		g.poly([g0, g1, g1 + Vector2(0, -43), mid + Vector2(0, -58), g0 + Vector2(0, -45)], Color.html("#2b2118"))
		for f in [0.25, 0.5, 0.75]:
			var gp := g0.lerp(g1, f)
			var top := -43.0 - (1.0 - absf(f - 0.5) * 2.0) * 13.0
			g.line(gp, gp + Vector2(0, top), Color.html("#6b5a48"), 1.5)
		g.line(g0 + Vector2(0, -16), g1 + Vector2(0, -14), Color.html("#6b5a48"), 1.5)
		g.line(g0 + Vector2(0, -32), g1 + Vector2(0, -30), Color.html("#6b5a48"), 1.5)
	elif absi(x - center) == 2:
		# hanging banner
		var ban := Color.html(cs.banner)
		g.poly([mid + Vector2(-7, -74), mid + Vector2(7, -67), mid + Vector2(7, -32), mid + Vector2(0, -24), mid + Vector2(-7, -38)], ban)
		g.ell(mid + Vector2(0, -50), 3.8, 3.8, Color.html(cs.trim), Geo.STILL, 10)
	elif (x - int(cs.x)) % 2 == 1:
		g.poly([mid + Vector2(-1.5, -56), mid + Vector2(1.5, -54.5), mid + Vector2(1.5, -38.5), mid + Vector2(-1.5, -40)], Color.html("#2b2118"))


## The right (+x) wall beside tile row y.
func _castle_right_seg(g: Geo, cs: Dictionary, y: int) -> void:
	var xr := float(cs.x) + float(cs.w) - 0.5
	var p0 := iso(xr, y - 0.5)
	var p1 := iso(xr, y + 0.5)
	var up := Vector2(0, -CASTLE_WALL_H)
	var wall := Color.html(cs.wall)
	g.poly([p0, p1, p1 + up, p0 + up], wall.darkened(0.28))
	g.line(p0 + Vector2(0, -28), p1 + Vector2(0, -28), wall.darkened(0.36), 1.0)
	g.line(p0 + Vector2(0, -56), p1 + Vector2(0, -56), wall.darkened(0.36), 1.0)
	if (y - int(cs.y)) % 2 == 1:
		var mid := (p0 + p1) / 2.0
		g.poly([mid + Vector2(-1.5, -54.5), mid + Vector2(1.5, -56), mid + Vector2(1.5, -40), mid + Vector2(-1.5, -38.5)], Color.html("#2b2118"))


## A round tower standing on `base`, drawn from height h0 to h1. The top part (h1 = tower height) adds
## the rim, battlements, cone roof and flag.
func _castle_tower(g: Geo, cs: Dictionary, base: Vector2, h0: float, h1: float) -> void:
	var r := CASTLE_TOWER_R
	var wall := Color.html(cs.wall)
	var lo := base + Vector2(0, -h0)
	var hi := base + Vector2(0, -h1)
	# body: a lit left half and a shaded right half, each with a rounded bottom edge
	var left: Array = [hi + Vector2(-r, 0), hi]
	var right: Array = [hi, hi + Vector2(r, 0)]
	for i in 7:
		var a := i * (PI / 2) / 6.0
		right.append(lo + Vector2(cos(a) * r, sin(a) * r * 0.5))
		var b := PI / 2 + a
		left.append(lo + Vector2(cos(b) * r, sin(b) * r * 0.5))
	g.poly(left, wall.darkened(0.08))
	g.poly(right, wall.darkened(0.3))
	if h0 < 1.0:
		g.poly([base + Vector2(-1.5, -56), base + Vector2(1.5, -56), base + Vector2(1.5, -40), base + Vector2(-1.5, -40)], Color.html("#2b2118"))
	if h1 >= CASTLE_TOWER_H - 0.5:
		var roof := Color.html(cs.roof)
		g.ell(hi, r, r * 0.5, wall.lightened(0.05), Geo.STILL, 16)
		for i in 5:
			var a := 0.15 * PI + i * 0.175 * PI
			var tp := hi + Vector2(cos(a) * r * 0.9, sin(a) * r * 0.45)
			g.rect(Rect2(tp.x - 2.5, tp.y - 6, 5, 6), wall.darkened(0.15))
		var apex := hi + Vector2(0, -36)
		g.poly([hi + Vector2(-r - 3, -4), hi + Vector2(0, -4), apex], roof)
		g.poly([hi + Vector2(0, -4), hi + Vector2(r + 3, -4), apex], roof.darkened(0.25))
		g.line(apex, apex + Vector2(0, -14), Color.html("#6b4a2f"), 1.5)
		g.poly([apex + Vector2(0, -14), apex + Vector2(12, -11), apex + Vector2(0, -8)], Color.html(cs.banner))


func _merlons(g: Geo, from: Vector2, to: Vector2, n: int, col: Color) -> void:
	for i in n:
		var a := from.lerp(to, (i + 0.15) / n)
		var b := from.lerp(to, (i + 0.65) / n)
		g.poly([a, b, b + Vector2(0, -8), a + Vector2(0, -8)], col)


## Everything above head height: back tower, roof platform, battlements, the keep, tower tops.
func _castle_top(g: Geo, cs: Dictionary) -> void:
	var c := _castle_corners(cs)
	var up := Vector2(0, -CASTLE_WALL_H)
	var wall := Color.html(cs.wall)
	var roof := Color.html(cs.roof)
	var w := int(cs.w)
	var dd := int(cs.d)
	_castle_tower(g, cs, c.a, 0.0, CASTLE_WALL_H)
	g.poly([c.a + up, c.b + up, c.c + up, c.d + up], wall.lightened(0.04))
	_merlons(g, c.a + up, c.b + up, w * 2, wall.darkened(0.2))
	_merlons(g, c.a + up, c.d + up, dd * 2, wall.darkened(0.05))
	_castle_tower(g, cs, c.a, CASTLE_WALL_H, CASTLE_TOWER_H)
	# the keep: a tall block in the middle with a pyramid roof
	var kx := float(cs.x) - 0.5 + 2.5
	var ky := float(cs.y) - 0.5 + 1.8
	var kw := float(w) - 5.0
	var kd := float(dd) - 3.6
	var kh := Vector2(0, -56)
	var A := iso(kx, ky) + up
	var B := iso(kx + kw, ky) + up
	var C := iso(kx + kw, ky + kd) + up
	var D := iso(kx, ky + kd) + up
	g.poly([D, C, C + kh, D + kh], wall.darkened(0.1))
	g.poly([B, C, C + kh, B + kh], wall.darkened(0.27))
	for f in [0.3, 0.7]:
		var wp := D.lerp(C, f) + Vector2(0, -34)
		g.poly([wp + Vector2(-2, -1), wp + Vector2(2, 1), wp + Vector2(2, -9), wp + Vector2(-2, -11)], Color.html("#2b2118"))
	var apex := (A + C) / 2.0 + kh + Vector2(0, -46)
	g.poly([A + kh, B + kh, apex], roof.darkened(0.1))
	g.poly([A + kh, D + kh, apex], roof.darkened(0.05))
	g.poly([D + kh, C + kh, apex], roof)
	g.poly([B + kh, C + kh, apex], roof.darkened(0.25))
	g.line(apex, apex + Vector2(0, -18), Color.html("#6b4a2f"), 1.5)
	g.poly([apex + Vector2(0, -18), apex + Vector2(16, -14), apex + Vector2(0, -10)], Color.html(cs.banner))
	# front battlements, then the upper parts of the side and front towers
	_merlons(g, c.d + up, c.c + up, w * 2, wall.darkened(0.12))
	_merlons(g, c.c + up, c.b + up, dd * 2, wall.darkened(0.28))
	for corner in [c.d, c.b, c.c]:
		_castle_tower(g, cs, corner, CASTLE_WALL_H, CASTLE_TOWER_H)


## The baked picture of a house (world.json "model", a picture from the Medieval Village MegaKit made by
## tools/nature_bake/houses_build.py): {tex, rect} with its foot at the middle of the footprint, or {}.
func _house_picture(h: Dictionary) -> Dictionary:
	var name := String(h.get("model", "")) + "@0"
	if not Data.nature().has(name):
		return {}
	var e: Dictionary = Data.nature()[name].iso
	var sc: float = float(e.scale)
	var hw := float(h.get("w", 2))
	var foot := iso(float(h.x) + (hw - 1.0) / 2.0, float(h.y) + 0.5)
	return {"tex": e.tex, "rect": Rect2(foot - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc), "foot": foot}


## A pictured house: its shadow, the picture, and the shop sign (if any) beside the door.
func _paint_house_picture(ci: CanvasItem, h: Dictionary, hp: Dictionary) -> void:
	var hw := float(h.get("w", 2))
	var under := Geo.new(ci.position)
	var mid := iso(float(h.x) + (hw - 1.0) / 2.0, float(h.y) + 0.5)
	under.ell(mid + Vector2(0, 8), 34 * (hw + 1), 24, Color(0, 0, 0, 0.22))
	under.commit(ci)
	var r: Rect2 = hp.rect
	ci.draw_texture_rect(hp.tex, Rect2(r.position - ci.position, r.size), false)
	if h.has("icon"):
		var g := Geo.new(ci.position)
		var dt := door_tile(h)
		var door_base := iso(dt.x, dt.y + 0.5)
		var right := dt.x < int(h.x) + int(hw) - 1  # on the side of the door with more wall
		paint_sign(g, door_base + (Vector2(26, -36) if right else Vector2(-26, -50)), String(h.icon), Color.html(h.get("em", "#ffd166")))
		g.commit(ci)


## A round hanging sign beside the door, so special buildings stand out.
func paint_sign(g: Geo, p: Vector2, icon: String, col: Color) -> void:
	var ink := Color.html("#2b2118")
	g.line(p + Vector2(0, -9), p + Vector2(0, -12), Color.html("#6b4a2f"), 1.5)
	g.ell(p, 8.5, 8.5, ink, Geo.STILL, 16)
	g.ell(p, 7, 7, col, Geo.STILL, 16)
	match icon:
		"coin":
			g.ell(p, 4, 4, ink, Geo.STILL, 12)
			g.ell(p, 2.8, 2.8, col.lightened(0.3), Geo.STILL, 12)
		"hammer":
			g.rect(Rect2(p.x - 0.9, p.y - 2, 1.8, 6.5), ink)
			g.rect(Rect2(p.x - 4, p.y - 4.5, 8, 3), ink)
		"plus":
			g.rect(Rect2(p.x - 1.3, p.y - 4.5, 2.6, 9), ink)
			g.rect(Rect2(p.x - 4.5, p.y - 1.3, 9, 2.6), ink)
		"shield":
			g.poly([p + Vector2(-4, -4), p + Vector2(4, -4), p + Vector2(4, 0), p + Vector2(0, 4.5), p + Vector2(-4, 0)], ink)
		"star":
			var pts: Array = []
			for i in 10:
				var r := 4.8 if i % 2 == 0 else 2.0
				var a := -PI / 2 + i * PI / 5
				pts.append(p + Vector2(cos(a), sin(a)) * r)
			for i in 10:
				g.tri(p, pts[i], pts[(i + 1) % 10], ink)


## The waterfall's picture with a stream added above it, running down the mountain behind it into the top
## of the falls (owner: the water should come from the mountain): the picture is made STREAM_H picture
## pixels taller, and the stream is painted in the model's own teal, so waterfall.gdshader turns it into the
## lake's colours with the same falling streaks. It starts narrow up on the mountain, jogs left and right
## down its ledges and widens to the width of the falls' top. Returns [texture, extra height] or [].
const STREAM_H := 150  # picture px (the picture is drawn at half size: 75 map px up the mountain)
const STREAM_TEAL := Color8(40, 160, 200)


func _falls_with_stream(tex: Texture2D) -> Array:
	var src := tex.get_image()
	if src == null:
		return []
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	var w := src.get_width()
	var h := src.get_height()
	# the top of the falls' water: the highest teal pixels, and the water's width a little below them
	var top := -1
	for py in h:
		for px in w:
			var c := src.get_pixel(px, py)
			if c.a > 0.8 and c.b - c.r > 0.15 and c.b >= c.g - 0.04:
				top = py
				break
		if top >= 0:
			break
	if top < 0:
		return []
	var row := mini(top + 10, h - 1)
	var x0 := w
	var x1 := -1
	for px in w:
		var c := src.get_pixel(px, row)
		if c.a > 0.8 and c.b - c.r > 0.15 and c.b >= c.g - 0.04:
			x0 = mini(x0, px)
			x1 = maxi(x1, px)
	if x1 < 0:
		return []
	var cx := (x0 + x1) / 2.0
	var half_end := (x1 - x0) / 2.0
	var img := Image.create(w, h + STREAM_H, false, Image.FORMAT_RGBA8)
	img.blit_rect(src, Rect2i(0, 0, w, h), Vector2i(0, STREAM_H))
	var end := STREAM_H + top + 10  # where the stream has the falls' width
	for py in end:
		var f := float(py) / float(end)  # 0 at the top of the stream, 1 where it meets the falls
		var mid := cx + sin(f * 9.0) * 6.0 * (1.0 - f)  # jogs down the ledges, straight at the falls
		var half := lerpf(3.0, half_end, f * f)
		for px in range(int(mid - half), int(mid + half) + 1):
			if px < 0 or px >= w:
				continue
			var a := clampf(half - absf(px - mid) + 0.5, 0.0, 1.0)
			var old := img.get_pixel(px, py)
			img.set_pixel(px, py, old.blend(Color(STREAM_TEAL, a)))
	return [ImageTexture.create_from_image(img), STREAM_H]


## The waterfall (world.json "waterfall": x, y, turn; owner: "add a waterfall here", on the lake's north
## shore): the Cenji pack's rocky multi-step waterfall, baked at twice the map's scale (about three tiles
## wide), its foot at the middle of tile (x, y) and its pool spilling into the lake; the tiles under it are
## water in the map. Its own layer, sorted at the depth of its front row, with shaders/waterfall.gdshader:
## its water in the lake's two colours (palette WATER_DEEP / WATER_LIGHT), with light streaks running down.
func _add_waterfall() -> void:
	var wf: Dictionary = Data.world.get("waterfall", {})
	if wf.is_empty() or Data.area != D.OUTDOOR:
		return
	var key := "cenji/HERO_06_MultiWaterfall@%d" % int(wf.get("turn", 0))
	if not Data.nature().has(key):
		return
	var e: Dictionary = Data.nature()[key].iso
	var x := int(wf.x)
	var y := int(wf.y)
	var sc: float = float(e.scale)
	var tex: Texture2D = e.tex
	var extra := 0.0
	if Data.world.has("back_mountains"):  # the water comes down the mountain behind the falls
		var st := _falls_with_stream(tex)
		if not st.is_empty():
			tex = st[0]
			extra = float(st[1])
	var rect := Rect2(iso(x, y) - Vector2(e.ax, e.ay + extra) * sc, Vector2(e.w, e.h + extra) * sc)  # on the map
	var m := ShaderMaterial.new()
	m.shader = WATERFALL_SHADER
	m.set_shader_parameter("deep", Pal.WATER_DEEP)
	m.set_shader_parameter("light", Pal.WATER_LIGHT)
	var l := _new_layer(props, x + y + 1.5, func(ci: CanvasItem) -> void:
		ci.draw_texture_rect(tex, Rect2(rect.position - ci.position, rect.size), false), false)
	l.material = m


## The campfire in a shrine's stone arch (owner: no crystal, fire on the logs): a warm glow on the
## ground and three flames on the logs, animated by map_fire.gdshader (COLOR.r = seed, COLOR.g = glow).
func _paint_campfire(ci: CanvasItem, c: Vector2, seed: float) -> void:
	var f: Vector2 = c - ci.position + Vector2(0, -2)  # the middle of the logs
	ci.draw_rect(Rect2(f + Vector2(-26, -11), Vector2(52, 22)), Color(seed, 1, 0))
	for fl in [[Vector2(-6, 1), Vector2(10, 16), 0.37], [Vector2(6, 1), Vector2(10, 15), 0.71], [Vector2(0, 0), Vector2(15, 25), 0.0]]:
		var base: Vector2 = f + fl[0]
		var size: Vector2 = fl[1]
		ci.draw_rect(Rect2(base - Vector2(size.x / 2, size.y), size), Color(fposmod(seed + fl[2], 1.0), 0, 0))


## The old shrine: a drawn pedestal with a floating crystal (used when there is no shrine picture).
func paint_shrine(g: Geo, c: Vector2) -> void:
	g.ell(c + Vector2(0, 2), 18, 7, Color(0, 0, 0, 0.25))
	g.poly([c + Vector2(-9, 0), c + Vector2(9, 0), c + Vector2(7, -20), c + Vector2(-7, -20)], Color.html("#9aa3b8"))
	g.ell(c + Vector2(0, -38), 16, 16, Color(0.45, 1.0, 0.85, 0.25), Vector2(A_GLOW, 0))
	var bob := Vector2(A_CRYSTAL, 0)
	g.poly([c + Vector2(0, -56), c + Vector2(8, -38), c + Vector2(0, -24), c + Vector2(-8, -38)], Color.html("#6ff2d0"), bob)
	g.poly([c + Vector2(0, -56), c + Vector2(8, -38), c + Vector2(0, -38)], Color.html("#c9fff1"), bob)


## The old drawn well (used when there is no well picture).
func paint_well(g: Geo, c: Vector2) -> void:
	g.ell(c + Vector2(0, 2), 16, 7, Color(0, 0, 0, 0.25))
	g.ell(c + Vector2(0, -6), 14, 7, Color.html("#8f8a82"))
	g.ell(c + Vector2(0, -7), 10, 5, Color.html("#2c5d8a"))
	g.rect(Rect2(c.x - 13, c.y - 30, 3, 24), Color.html("#6b4a2f"))
	g.rect(Rect2(c.x + 10, c.y - 30, 3, 24), Color.html("#6b4a2f"))
	g.poly([c + Vector2(-17, -28), c + Vector2(0, -40), c + Vector2(17, -28)], Color.html("#a8452f"))


func paint_chest(g: Geo, b: Dictionary) -> void:
	var pic := _chest_picture(b) != ""
	if not pic and int(b.id) in Game.state.get("opened", []):
		return  # a drawn chest vanishes once opened; a pictured one stays, open
	var c := iso(b.x, b.y)
	var locked := bool(b.lock)
	g.ell(c, 13, 5, Color(0, 0, 0, 0.25))
	if pic:
		return  # drawn as a picture (_paint_chest_picture)
	var w := 11.0
	var h := 10.0
	var side := Color.html("#45506a") if locked else Color.html("#7a4f2a")
	var front := Color.html("#38415a") if locked else Color.html("#663f20")
	var top := Color.html("#5d6b80") if locked else Color.html("#9a6a3a")
	g.poly([c + Vector2(-w, -3), c + Vector2(0, 2), c + Vector2(0, -h + 2), c + Vector2(-w, -h - 3)], side)
	g.poly([c + Vector2(w, -3), c + Vector2(0, 2), c + Vector2(0, -h + 2), c + Vector2(w, -h - 3)], front)
	g.poly([c + Vector2(-w, -h - 3), c + Vector2(0, -h + 2), c + Vector2(w, -h - 3), c + Vector2(0, -h - 8)], top)
	if locked:
		g.rect(Rect2(c.x - 2.5, c.y - h + 3, 5, 5), Color.html("#ffd166"))






## The picture for a chest, if there is one: the wooden (unlocked) chests use the wooden treasure
## chest, the locked ones the stone chest; without pictures they are drawn in code.
func _chest_picture(b: Dictionary) -> String:
	var names := _nature_kind("chest_locked" if bool(b.lock) else "chest")
	return "" if names.is_empty() else String(names[0])


## The chest's picture: closed, or, once opened, its lid swinging back frame by frame (the "open"
## frames baked from the model's lid bone), then standing open.
func _paint_chest_picture(ci: CanvasItem, b: Dictionary) -> void:
	var pic: Dictionary = Data.nature()[_chest_picture(b)]
	var e: Dictionary = pic.iso
	var frames: Array = pic.get("open", [])
	var id := int(b.id)
	if id in Game.state.get("opened", []) and not frames.is_empty():
		var i := frames.size()  # fully open
		if chest_anim.has(id):
			i = mini(int(chest_anim[id] / CHEST_FRAME_T), frames.size())
		if i > 0:
			e = frames[i - 1]
	var sc: float = float(e.scale)
	var foot: Vector2 = iso(int(b.x), int(b.y)) + Vector2(0, 2) - ci.position
	ci.draw_texture_rect(e.tex, Rect2(foot - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc), false)


# ---------- the fallen star (the meteor scene, main.gd _egg_scene) ----------

func meteor_tile() -> Vector2i:
	var m: Dictionary = Data.world.get("meteor", {})
	return Vector2i(int(m.get("x", -1)), int(m.get("y", -1)))


## Shake the fallen star until it splits open (sets the flag "meteor_open"); meteor_cracked is
## emitted once the eggs show.
func crack_meteor() -> void:
	meteor_crack = 0.0


func _update_meteor(delta: float) -> void:
	if meteor_layer == null:
		return
	if meteor_crack >= 0.0:
		var before := meteor_crack
		meteor_crack += delta
		if before < METEOR_CRACK_T and meteor_crack >= METEOR_CRACK_T:
			Game.state.flags["meteor_open"] = true
			Game.save_soon()
		if meteor_crack >= METEOR_CRACK_T + METEOR_SHOW_T:
			meteor_crack = -1.0
			meteor_cracked.emit()
		meteor_layer.queue_redraw()
	elif land_t >= 0.0 or eggs_t >= 0.0 or not burst.is_empty() or Vector2(meteor_tile()).distance_to(player_tile_f()) < 14.0:
		meteor_layer.queue_redraw()  # it glows, smokes and hums, the eggs rock


## The fallen star: closed, glowing in its cracks and humming (a slight wobble) until the hero has
## his blessing; then shaking harder while it cracks, a flash, and the open shell with the eggs
## left in it (the hatched one gone).
func _paint_meteor(ci: CanvasItem) -> void:
	if not star_down():
		return  # it has not fallen yet
	var mt := meteor_tile()
	var foot: Vector2 = iso(mt.x, mt.y) + Vector2(0, 2) - ci.position
	var fl: Dictionary = Game.state.get("flags", {})
	var open := bool(fl.get("meteor_open", false))
	ci.draw_colored_polygon(_ellipse(foot, 30, 12), Color(0.08, 0.05, 0.03, 0.35))
	var hot := 1.0 - land_t / HOT_T if land_t >= 0.0 else 0.0  # just landed: glowing hot and smoking
	var cracking := meteor_crack >= 0.0 and meteor_crack < METEOR_CRACK_T
	var hum := not open and not fl.has("prologue")
	var glow := 0.5 + 0.5 * sin(t * (9.0 if cracking else 2.4))
	if not open:  # an ember glow on the scorched ground round it
		var k := 0.35 + 0.15 * glow + (meteor_crack / METEOR_CRACK_T * 0.5 if cracking else 0.0) + hot * 2.2
		ci.draw_colored_polygon(_ellipse(foot + Vector2(0, -2), 40, 16), Color(Pal.EMBER, 0.18 * k))
	var rot := 0.0
	var off := Vector2.ZERO
	if cracking:
		var a := meteor_crack / METEOR_CRACK_T
		rot = sin(t * 47.0) * 0.05 * a
		off = Vector2(sin(t * 61.0), cos(t * 53.0)) * 2.2 * a
	elif hum:
		rot = sin(t * 3.1) * 0.012 * (0.4 + 0.6 * glow)
	var pic: Array = _flat("meteor/MeteorOpen@0" if open else "meteor/MeteorClosed@0", Vector2.ZERO, 1.0)
	ci.draw_set_transform(foot + off, rot)
	ci.draw_texture_rect(pic[0], pic[1], false)
	if cracking:  # light pours out of the cracks
		var a2 := meteor_crack / METEOR_CRACK_T
		ci.draw_colored_polygon(_ellipse(Vector2(0, -22), 30 * a2 + 6, 18 * a2 + 4), Color(Pal.WARN, 0.45 * a2 * (0.6 + 0.4 * glow)))
	ci.draw_set_transform(Vector2.ZERO)
	if open:
		var hatched := String(fl.get("hatched", ""))
		for e in EGGS:
			var ep: Vector2 = foot + e[2] + Vector2(0, -6)
			if burst.has(e[0]):
				_paint_egg_burst(ci, ep, e[0], burst[e[0]])
				continue
			if e[0] == hatched or fl.has("eggs_fled") or not Data.nature().has(e[1]):
				continue
			var er: float = sin(t * 2.6 + float(e[2].x) * 0.3) * 0.08 if hatched == "" else 0.0
			var eo := Vector2.ZERO
			if eggs_t >= 0.0:  # the two left rock harder and harder until they burst
				var u := clampf(eggs_t / EGGS_T, 0.0, 1.0)
				er = sin(t * (14.0 + 16.0 * u) + float(e[2].x)) * (0.1 + 0.3 * u)
				eo = Vector2(sin(t * 41.0 + float(e[2].x)), 0.0) * 1.5 * u
			var ept: Array = _flat(e[1], Vector2.ZERO, 1.0)
			ci.draw_set_transform(ep + eo, er)
			ci.draw_texture_rect(ept[0], ept[1], false)
		ci.draw_set_transform(Vector2.ZERO)
		if meteor_crack >= METEOR_CRACK_T:  # the flash as it splits: a white burst and a ring
			var f := (meteor_crack - METEOR_CRACK_T) / METEOR_SHOW_T
			ci.draw_colored_polygon(_ellipse(foot + Vector2(0, -20), 30 + 30 * f, 20 + 16 * f), Color(1, 0.97, 0.85, 0.75 * (1.0 - f)))
			ci.draw_arc(foot + Vector2(0, -10), 20 + 70 * f, 0, TAU, 40, Color(Pal.WARN, 0.8 * (1.0 - f)), 3.0)
	if hot > 0.0:  # smoke rises from the hot stone, drifting with the breeze
		for i in 7:
			var ph := fposmod(t * 0.3 + float(i) / 7.0, 1.0)
			var sp := foot + Vector2(sin(float(i) * 2.3 + t * 0.7) * 6.0 + ph * 22.0, -24.0 - ph * 95.0)
			ci.draw_circle(sp, 6.0 + ph * 13.0, Color(Pal.SMOKE.darkened(0.25 * (1.0 - ph)), (1.0 - ph) * 0.42 * hot))


# ---------- the star falls (main.gd _star_falls), the crowd, the beasts of the egg scene ----------
# After the blessing the ground shakes (QUAKE_T), a star streaks down from the sky beyond the west
# gate (FALL_T) and lands with a flash, a ring of dust and a hard shake (flag "meteor_landed"); the
# camera looks there meanwhile (cam_focus). The town then walks out and stands round it (world.json
# meteor "crowd": [id, x, y]) until the other two eggs have hatched and run away (flag "eggs_fled").

signal star_landed  # the dust has settled after the star came down
signal beast_out  # the chosen beast has hopped out of its egg
signal eggs_gone  # the other two beasts have run (and flown) away
const QUAKE_T := 1.9  # the ground shakes before anything shows in the sky
const FALL_T := 1.15  # the star streaks down
const SETTLE_T := 2.0  # the flash, the ring of dust, the shake dying away
const HOT_T := 45.0  # seconds the fallen stone glows hot and smokes
const EGGS_T := 1.3  # the eggs left rock harder and harder, then burst
const GO_STEP := 0.24  # seconds a tile for villagers hurrying out to see (children a little faster)
const BEAST_PX_PER_M := 32.0  # the hatchlings on the map: a baby, smaller than the hero (44)
const EGG_SHELL := {"emberpup": [Color("2e2a2c"), Color("d9722b")], "shadepaw": [Color("1d1a22"), Color("e8b64c")], "galefinch": [Color("8ec5ea"), Color("f4f2ff")]}
var fall := -1.0  # seconds since the ground began to shake (star_fall), -1 when not falling
var land_t := -1.0  # seconds since it landed (hot glow and smoke), -1 once cooled
var shake_amp := 0.0
var shake_vec := Vector2.ZERO  # main.gd adds it to the camera's offset
var cam_focus := Vector2.ZERO  # while cam_focus_on, main.gd's camera looks here instead of at the hero
var cam_focus_on := false
var cam_speed := 8.0  # main.gd's camera smoothing; slower while it pans to and from the star
var scene_barks := false  # speech bubbles show during a scene, while the hero cannot move
var sky_layer: Node2D = null
var eggs_t := -1.0  # seconds since the eggs left began to rock (flee_eggs), -1 when not
var burst := {}  # species -> seconds since its egg burst (shell pieces and a flash)
var scene_beasts := {}  # species -> the hatchling on the map: see _spawn_beast


func star_down() -> bool:
	return Game.state.get("flags", {}).has("meteor_landed")


## The town stands round the fallen star from the moment it lands until the other eggs are gone.
func crowd_gathered() -> bool:
	var f: Dictionary = Game.state.get("flags", {})
	return Data.area == D.OUTDOOR and f.has("meteor_landed") and not f.has("eggs_fled")


func crowd() -> Array:
	return Data.world.get("meteor", {}).get("crowd", [])


func in_crowd(id: String) -> bool:
	for c in crowd():
		if c[0] == id:
			return true
	return false


## The nearest of the four sides to a direction.
func _card(d: Vector2) -> Vector2i:
	if d == Vector2.ZERO:
		return Vector2i(0, 1)
	if absf(d.x) >= absf(d.y):
		return Vector2i(int(signf(d.x)), 0)
	return Vector2i(0, int(signf(d.y)))


func _clear_scene() -> void:
	fall = -1.0
	eggs_t = -1.0
	burst.clear()
	shake_amp = 0.0
	shake_vec = Vector2.ZERO
	cam_focus_on = false
	cam_speed = 8.0
	scene_barks = false
	sky_layer = null
	for sp in scene_beasts:
		if is_instance_valid(scene_beasts[sp].view):
			scene_beasts[sp].view.queue_free()
	scene_beasts.clear()


func bark(id: String, text: String, secs := 2.6) -> void:
	if npcs.has(id):
		npcs[id].bark = text.replace("{name}", String(Game.hero().get("name", "")))
		npcs[id].bark_left = secs


## The ground shakes, the star falls beyond the west gate and lands; star_landed when it settles.
func star_fall() -> void:
	fall = 0.0
	scene_barks = true
	cam_speed = 2.0


func _update_star(delta: float) -> void:
	if fall >= 0.0:
		var before := fall
		fall += delta
		var mt := meteor_tile()
		if fall < QUAKE_T:
			shake_amp = 1.0 + 3.0 * fall / QUAKE_T
			if before < 0.8 and fall >= 0.8:  # the camera turns to the sky over the west gate
				cam_focus = iso(mt.x, mt.y) + Vector2(0, -40)
				cam_focus_on = true
		elif fall < QUAKE_T + FALL_T:
			shake_amp = 3.0
		else:
			if before < QUAKE_T + FALL_T:  # it lands
				Game.state.flags["meteor_landed"] = true
				Game.save_soon()
				land_t = 0.0
				things[mt] = {"kind": "meteor"}
				shake_amp = 15.0
				if daynight:
					daynight.add_meteor_light()
			shake_amp *= exp(-delta * 2.4)
			if fall >= QUAKE_T + FALL_T + SETTLE_T:
				fall = -1.0
				shake_amp = 0.0
				star_landed.emit()
		if sky_layer:
			sky_layer.queue_redraw()
	if land_t >= 0.0:
		land_t += delta
		if land_t > HOT_T:
			land_t = -1.0
	# an earthquake shakes side to side more than up and down
	shake_vec = Vector2(sin(t * 31.0) + 0.5 * sin(t * 73.0), 0.55 * cos(t * 43.0)) * shake_amp * 0.7 if shake_amp > 0.05 else Vector2.ZERO
	if eggs_t >= 0.0:
		eggs_t += delta
		if eggs_t >= EGGS_T:
			eggs_t = -1.0
			_eggs_burst()
	for sp in burst.keys():
		burst[sp] += delta
	_update_beasts(delta)


## The falling star (a white-hot ball with a fiery tail and smoke behind it), then the flash, the ring
## of dust rolling out over the ground and the dust thrown up.
func _draw_sky() -> void:
	if fall < QUAKE_T:
		return
	var ci := sky_layer
	var mt := meteor_tile()
	var foot := iso(mt.x, mt.y) + Vector2(0, -6)
	var start := foot + Vector2(430, -660)
	var ft := fall - QUAKE_T
	if ft < FALL_T:
		var u := ft / FALL_T
		for i in range(22, -1, -1):  # smoke left behind, widening
			var uu := u - float(i) * 0.022
			if uu < 0.0:
				continue
			var k := 1.0 - float(i) / 22.0
			ci.draw_circle(start.lerp(foot, uu * uu) + Vector2(0, -3), 5.0 + 14.0 * (1.0 - k), Color(Pal.SMOKE, 0.28 * k))
		for i in range(12, -1, -1):  # the fiery tail, red at its end to yellow at the head
			var uu := u - float(i) * 0.012
			if uu < 0.0:
				continue
			var k := 1.0 - float(i) / 12.0
			ci.draw_circle(start.lerp(foot, uu * uu), 3.0 + 10.0 * k, Color(Pal.BAD.lerp(Pal.WARN, k), 0.35 + 0.6 * k))
		var p := start.lerp(foot, u * u)
		ci.draw_circle(p, 26.0, Color(Pal.WARN, 0.25))
		ci.draw_circle(p, 13.0, Color(1, 0.95, 0.75, 0.9))
		ci.draw_circle(p, 8.0, Color.WHITE)
		for i in 6:  # sparks flung off it
			var a := float(i) * 1.7 + t * 3.0
			var q := p + Vector2(cos(a), sin(a)) * (14.0 + fposmod(t * 90.0 + float(i) * 13.0, 30.0))
			ci.draw_circle(q, 1.6, Color(Pal.WARN, 0.8))
		return
	var it := ft - FALL_T  # since it landed
	if it < 0.7:  # the flash fills the screen
		ci.draw_rect(Rect2(foot - Vector2(3000, 3000), Vector2(6000, 6000)), Color(1, 0.96, 0.85, 0.85 * (1.0 - it / 0.7)))
	if it < 1.4:  # a ring of dust rolls out over the ground
		var e := it / 1.4
		ci.draw_set_transform(foot + Vector2(0, 6), 0.0, Vector2(1.0, 0.5))
		ci.draw_arc(Vector2.ZERO, 24.0 + 300.0 * e, 0.0, TAU, 64, Color(Pal.WARN, 0.75 * (1.0 - e)), 7.0 * (1.0 - e) + 1.0)
		ci.draw_arc(Vector2.ZERO, 16.0 + 210.0 * e, 0.0, TAU, 64, Color(Pal.DIRT, 0.5 * (1.0 - e)), 12.0 * (1.0 - e) + 1.0)
		ci.draw_set_transform(Vector2.ZERO)
	if it < SETTLE_T:  # dust thrown up all round it
		var e := it / SETTLE_T
		for i in 14:
			var a := float(i) / 14.0 * TAU + 0.3
			var d := Vector2(cos(a), sin(a) * 0.5) * (22.0 + 110.0 * sqrt(e) * (0.7 + 0.3 * sin(float(i) * 5.1)))
			ci.draw_circle(foot + d + Vector2(0, -26.0 * e), 9.0 + 16.0 * e, Color(Pal.DIRT.lerp(Pal.SMOKE, e), 0.55 * (1.0 - e)))


# ---------- the crowd: out to the star and home again ----------

## Everyone in the crowd hurries out to their spot round the star (world.json meteor "crowd").
func gather_start() -> void:
	for c in crowd():
		if not npcs.has(c[0]):
			continue
		var s: Dictionary = npcs[c[0]]
		_npc_send(s, _free_near(Vector2i(int(c[1]), int(c[2]))), false)
		s.wait = rng.randf_range(0.0, 1.4)


## The show is over: everyone walks home (where world.json puts them) and goes back to their day.
func gather_home() -> void:
	for c in crowd():
		if not npcs.has(c[0]):
			continue
		var s: Dictionary = npcs[c[0]]
		_npc_send(s, Vector2i(int(s.npc.x), int(s.npc.y)), true)
		s.wait = rng.randf_range(0.2, 2.0)


func _npc_send(s: Dictionary, goal: Vector2i, home: bool) -> void:
	s.go = true
	s.goal = goal
	s.going_home = home
	s.route = []
	s.radius = 0
	s.stuck = 0.0
	s.blocked = 0.0
	var child := float(s.npc.get("pal", {}).get("k", 1.0)) < 0.9
	s.step = GO_STEP * (0.85 if child else 1.0) * (1.6 if home else 1.0)  # out in a hurry, home at a stroll


## Everyone in the crowd is standing at their spot (or was never on the map).
func crowd_arrived() -> bool:
	for c in crowd():
		if npcs.has(c[0]) and npcs[c[0]].get("go", false):
			return false
	return true


## Anyone still on the way is put at their spot (main.gd, if the crowd takes too long).
func crowd_snap() -> void:
	for c in crowd():
		if npcs.has(c[0]) and npcs[c[0]].get("go", false):
			var s: Dictionary = npcs[c[0]]
			_npc_snap(c[0], s, s.goal)
			_npc_arrive(s)


## The crowd all turn toward a tile (the new beast).
func crowd_face(at: Vector2) -> void:
	for c in crowd():
		if npcs.has(c[0]) and not npcs[c[0]].get("go", false):
			npcs[c[0]].facing = _card(at - Vector2(npcs[c[0]].pos))


func _npc_go(id: String, s: Dictionary, delta: float) -> void:
	if s.wait > 0.0:
		s.wait -= delta
		return
	var goal: Vector2i = s.goal
	if s.pos == goal:
		_npc_arrive(s)
		return
	if s.route.is_empty():
		s.route = _go_path(s, false)
		if s.route.is_empty():
			s.stuck += 0.5
			s.wait = 0.5
			if s.stuck > 6.0:
				_npc_snap(id, s, goal)
			return
	var n: Vector2i = s.route[0]
	if _npc_can_step(s, n):
		s.route.pop_front()
		_npc_step(id, s, n)
		s.blocked = 0.0
		return
	# someone in the way: wait a moment, then find a way round them
	s.blocked += delta
	if s.blocked > 0.7:
		s.blocked = 0.0
		s.stuck += 0.7
		if n == goal:  # someone stands on their spot: take the nearest free one
			s.goal = _free_near(goal)
		var r := _go_path(s, true)
		if not r.is_empty():
			s.route = r
		if s.stuck > 7.0:
			_npc_snap(id, s, s.goal)


func _npc_arrive(s: Dictionary) -> void:
	s.go = false
	s.route = []
	s.home = s.pos
	s.step = float(s.npc.get("step", 0.5))
	s.wait = rng.randf_range(1.0, 3.0)
	if s.get("fetch", false):  # came to the hero: face him
		s.fetch = false
		s.radius = 0
		s.facing = _card(Vector2(Vector2i(px, py) - s.pos))
	elif s.get("going_home", false):
		s.radius = int(s.npc.get("wander", 0))
		s.facing = Vector2i(int(s.npc.face[0]), int(s.npc.face[1])) if s.npc.has("face") else Vector2i(0, 1)
	else:
		s.radius = 0
		s.facing = _card(Vector2(meteor_tile() - s.pos))


func _npc_snap(id: String, s: Dictionary, goal: Vector2i) -> void:
	var g := goal
	if things.has(g) or occupied.has(g) or g in hero_tiles():
		g = _free_near(goal)
	things.erase(s.pos)
	occupied.erase(s.from)
	s.pos = g
	s.from = g
	s.prog = 1.0
	s.route = []
	s.stuck = 0.0
	s.goal = g
	things[g] = {"kind": "npc", "npc": s.npc}


## A tile a villager can walk onto from `a` (on the way out to the star or home), ignoring other
## people unless `avoid`.
func _go_ok(a: Vector2i, b: Vector2i, avoid: bool, me: Vector2i) -> bool:
	if b.x < 0 or b.y < 0 or b.x >= Data.map_w or b.y >= Data.map_h:
		return false
	if (Data.tile(b.x, b.y) in BLOCKING and not jetty.has(b)) or decor_solid.has(b) or not level_ok(a, b):
		return false
	if things.has(b) and b != me:
		if things[b].kind != "npc" or avoid:
			return false
	if avoid and (occupied.has(b) or b in hero_tiles()):
		return false
	return true


func _go_path(s: Dictionary, avoid: bool) -> Array:
	var start: Vector2i = s.pos
	var goal: Vector2i = s.goal
	var came := {start: start}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == goal:
			break
		for dir in DIRS:
			var n: Vector2i = c + dir
			if not came.has(n) and _go_ok(c, n, avoid, start):
				came[n] = c
				queue.append(n)
	if not came.has(goal):
		return []
	var route := []
	var c2 := goal
	while c2 != start:
		route.push_front(c2)
		c2 = came[c2]
	return route


## The nearest tile to `p` where nobody and nothing stands.
func _free_near(p: Vector2i) -> Vector2i:
	var hero := hero_tiles()
	for r in range(0, 5):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var q := p + Vector2i(dx, dy)
				if walkable(q.x, q.y) and not q in hero and Data.tile(q.x, q.y) != D.T.TALL:
					return q
	return p


# ---------- the hatchlings on the map ----------

## Where on the map (in tiles) a point drawn `px` pixels from a tile's foot is, on flat ground.
func _px_to_tiles(px: Vector2) -> Vector2:
	return Vector2((px.x / (TW / 2.0) + px.y / (TH / 2.0)) / 2.0, (px.y / (TH / 2.0) - px.x / (TW / 2.0)) / 2.0)


func _egg_spot(sp: String) -> Vector2:
	for e in EGGS:
		if e[0] == sp:
			return Vector2(meteor_tile()) + _px_to_tiles(e[2] + Vector2(0, -4))
	return Vector2(meteor_tile())


## A hatchling on the map: its 3D model seen from the map's angle (beast3d.gd map view), at tile
## position p, `lift` pixels off the ground. `path`: points it runs or flies to ({p, lift, fade});
## `jump`: a hop {from, to, h, dur, t}; `stow`: it goes into a binding stone.
func _spawn_beast(sp: String, at: Vector2, lift: float) -> Dictionary:
	var b := {"sp": sp, "p": at, "lift": lift, "alpha": 1.0, "path": [], "speed": 4.0, "jump": {},
		"wait": 0.0, "view": null, "k": 1.0, "stow": -1.0, "out": false, "flee": false, "fly": false, "bob": 0.0, "look": Vector2(1, 1)}
	var path: String = Data.game.species.get(sp, {}).get("model", "")
	if path != "" and ResourceLoader.exists(path):
		var v := Beast3D.new()
		add_child(v)
		v.setup(sp, path, false, false, {"map": true})
		v.face(Vector2(1, 1), true)
		b.view = v
	b.layer = _new_layer(props, at.x + at.y + 0.5, _paint_scene_beast.bind(sp), false)
	scene_beasts[sp] = b
	return b


func _jump(b: Dictionary, to: Vector2, to_lift: float, h: float, dur: float) -> void:
	b.jump = {"from": b.p, "from_lift": b.lift, "to": to, "to_lift": to_lift, "h": h, "dur": dur, "t": 0.0}


## The chosen beast bursts out of its egg and hops down in front of the stone; beast_out after.
func hatch_out(sp: String) -> void:
	burst[sp] = 0.0
	var b := _spawn_beast(sp, _egg_spot(sp), 8.0)
	b.out = true
	_jump(b, Vector2(meteor_tile()) + Vector2(0.75, 0.75), 0.0, 26.0, 0.6)


## The beast that hatched for the hero (or {}).
func hero_beast() -> Dictionary:
	for sp in scene_beasts:
		if not scene_beasts[sp].flee:
			return scene_beasts[sp]
	return {}


## Put the hero's hatchling back on the map (a game loaded in the middle of the scene).
func show_hero_beast(sp: String) -> void:
	if not scene_beasts.has(sp) and meteor_layer:
		_spawn_beast(sp, Vector2(meteor_tile()) + Vector2(0.75, 0.75), 0.0)


## It goes into a binding stone: it shrinks into a sparkle of gold and is gone.
func stow_beast() -> void:
	var b := hero_beast()
	if not b.is_empty():
		b.stow = 0.0


## The other two eggs rock, burst, and the beasts in them run (or fly) away; eggs_gone after.
func flee_eggs() -> void:
	eggs_t = 0.0
	scene_barks = true


func _eggs_burst() -> void:
	var hatched := String(Game.state.flags.get("hatched", ""))
	var runs := 0
	var mt := Vector2(meteor_tile())
	for e in EGGS:
		var sp: String = e[0]
		if sp == hatched or not Data.game.species.has(sp):
			continue
		burst[sp] = 0.0
		var b := _spawn_beast(sp, _egg_spot(sp), 8.0)
		b.flee = true
		_jump(b, b.p, 8.0, 18.0, 0.4)  # pops up out of the shell
		b.wait = 0.9  # and looks round for a moment
		if Data.game.species[sp].get("type", "") == "Flying":
			b.fly = true
			b.speed = 2.4
			b.path = [{"p": mt + Vector2(0.3, -0.3), "lift": 46.0}, {"p": mt + Vector2(-5.0, -8.0), "lift": 330.0, "fade": true}]
		elif runs == 0:  # off into the tall grass to the north
			runs += 1
			b.speed = 3.3
			b.path = [{"p": mt + Vector2(1.4, -0.45), "lift": 0.0}, {"p": mt + Vector2(1.5, -2.6), "lift": 0.0}, {"p": mt + Vector2(1.2, -8.0), "lift": 0.0, "fade": true}]
		else:  # down the road to the west
			runs += 1
			b.speed = 3.6
			b.path = [{"p": mt + Vector2(-0.5, 1.45), "lift": 0.0}, {"p": mt + Vector2(-2.0, 2.0), "lift": 0.0}, {"p": mt + Vector2(-12.0, 2.0), "lift": 0.0, "fade": true}]
		b.look = Vector2(b.path[0].p) - b.p
	var cries := ["Hey!", "Whoa!", "Look out!", "Come back!", "They're getting away!"]
	var who := crowd().duplicate()
	who.shuffle()
	for i in mini(4, who.size()):  # a few of the crowd cry out
		bark(String(who[i][0]), String(cries[i % cries.size()]), 2.2)


func _update_beasts(delta: float) -> void:
	var hero := player_tile_f()
	var gone := false
	for sp in scene_beasts.keys():
		var b: Dictionary = scene_beasts[sp]
		var moving := false
		if not b.jump.is_empty():
			var j: Dictionary = b.jump
			j.t += delta
			var u := clampf(j.t / j.dur, 0.0, 1.0)
			b.p = Vector2(j.from).lerp(j.to, u)
			b.lift = lerpf(j.from_lift, j.to_lift, u) + sin(u * PI) * j.h
			if u >= 1.0:
				b.jump = {}
				if b.out:
					b.out = false
					beast_out.emit()
		elif b.wait > 0.0:
			b.wait -= delta
		elif not b.path.is_empty():
			var w: Dictionary = b.path[0]
			var to: Vector2 = w.p
			var d: Vector2 = to - b.p
			var dl: float = (w.lift - b.lift) / 32.0  # height counts like distance (32 px a tile)
			var dist := sqrt(d.length_squared() + dl * dl)
			var step: float = b.speed * delta
			if w.get("fade", false):
				if not b.has("fade_len"):
					b.fade_len = maxf(dist, 0.01)
				b.alpha = clampf(dist / b.fade_len, 0.0, 1.0)
			if dist <= step:
				b.p = to
				b.lift = w.lift
				b.path.pop_front()
			else:
				b.p += d / dist * step
				b.lift += dl * 32.0 / dist * step
			if d.length() > 0.05:
				b.look = d
			moving = true
		elif b.flee:
			gone = true
			_free_beast(sp)
			continue
		if b.stow >= 0.0:
			b.stow += delta
			b.k = maxf(0.0, 1.0 - b.stow / 0.7)
			if b.stow > 1.0:
				_free_beast(sp)
				continue
		if b.view:
			if b.flee or moving:
				b.view.face(b.look)
			else:
				b.view.face(hero - b.p)  # it watches the hero
			if b.fly:
				b.view.flap_speed = 28.0
				b.view.flap_amount = 0.55
			b.view.animate(t, 0.0, 0.0)
		b.bob = absf(sin(t * 17.0)) * 3.0 if moving and not b.fly else (absf(sin(t * 3.0)) * 1.2 if b.jump.is_empty() else 0.0)
		b.layer.position = _depth_pos(b.p.x + b.p.y + 0.5)
		b.layer.z_index = 9 if b.lift > 40.0 else 0  # flying high: over everything
		b.layer.queue_redraw()
	if gone:
		var left := false
		for sp in scene_beasts:
			left = left or scene_beasts[sp].flee
		if not left:
			Game.state.flags["eggs_fled"] = true
			Game.save_soon()
			scene_barks = false
			if meteor_layer:
				meteor_layer.queue_redraw()
			eggs_gone.emit()


func _free_beast(sp: String) -> void:
	var b: Dictionary = scene_beasts[sp]
	if is_instance_valid(b.view):
		b.view.queue_free()
	if is_instance_valid(b.layer):
		b.layer.queue_free()
	scene_beasts.erase(sp)


func _paint_scene_beast(ci: CanvasItem, sp: String) -> void:
	var b: Dictionary = scene_beasts.get(sp, {})
	if b.is_empty():
		return
	ci.draw_set_transform(-ci.position)
	var foot := iso(b.p.x, b.p.y)
	var sh: float = b.alpha / (1.0 + b.lift / 30.0)
	ci.draw_colored_polygon(_ellipse(foot, 9.0 * b.k, 3.6 * b.k), Color(0, 0, 0, 0.3 * sh))
	var up := foot - Vector2(0, b.lift + float(b.get("bob", 0.0)))
	if b.view:
		var k: float = BEAST_PX_PER_M * b.k / b.view.px_per_m()
		ci.draw_texture_rect(b.view.get_texture(), Rect2(up - b.view.feet_px() * k, Vector2(b.view.size) * k), false, Color(1, 1, 1, b.alpha))
	else:
		Art.new(ci).creature(sp, up.x, up.y, 0.4 * b.k, b.look.x - b.look.y < 0.0, t, {"alpha": b.alpha})
	if b.stow >= 0.0:  # a sparkle of gold as it goes into the stone
		var e: float = clampf(b.stow / 1.0, 0.0, 1.0)
		var c := up + Vector2(0, -12)
		ci.draw_circle(c, 6.0 + 16.0 * e, Color(Pal.GOLD, 0.45 * (1.0 - e)))
		for i in 8:
			var a := float(i) / 8.0 * TAU + e * 2.0
			ci.draw_circle(c + Vector2(cos(a), sin(a)) * (6.0 + 22.0 * e), 1.8, Color(Pal.TEXT_WARM, 1.0 - e))


## An egg bursting: a flash and pieces of shell flying out and falling.
func _paint_egg_burst(ci: CanvasItem, ep: Vector2, sp: String, bt: float) -> void:
	if bt > 0.9:
		return
	var cols: Array = EGG_SHELL.get(sp, [Color.WHITE, Color.WHITE])
	if bt < 0.35:
		ci.draw_circle(ep + Vector2(0, -6), 6.0 + 40.0 * bt, Color(1, 0.97, 0.85, 0.9 * (1.0 - bt / 0.35)))
	for i in 7:
		var a := -PI * (0.1 + 0.8 * float(i) / 6.0)
		var v := Vector2(cos(a), sin(a)) * (36.0 + 10.0 * float(i % 3))
		var q := ep + Vector2(0, -6) + v * bt + Vector2(0, 110.0 * bt * bt)
		var r := 2.6 + float(i % 2)
		var rot := bt * 9.0 + float(i)
		var pts := PackedVector2Array([q + Vector2(cos(rot), sin(rot)) * r, q + Vector2(cos(rot + 2.3), sin(rot + 2.3)) * r, q + Vector2(cos(rot + 4.1), sin(rot + 4.1)) * r * 0.8])
		ci.draw_colored_polygon(pts, Color(cols[i % 2], 1.0 - bt / 0.9))


## Moves the opening lids on; each opening chest's layer is redrawn until its lid is fully open.
func _update_chest_anim(delta: float) -> void:
	for id in chest_anim.keys():
		chest_anim[id] += delta
		if chest_layer_of.has(id):
			chest_layer_of[id].queue_redraw()
		if chest_anim[id] > CHEST_FRAME_T * 6:
			chest_anim.erase(id)


# ---------- people (redrawn every frame) ----------

func _paint_npc(ci: CanvasItem, n: Dictionary) -> void:
	var s: Dictionary = npcs.get(n.id, {})
	if s.is_empty():
		return
	ci.draw_set_transform(-ci.position)
	var p := _npc_tile_f(s)
	var sp := iso(p.x, p.y)
	var f: Vector2i = s.facing
	if n.has("beast"):  # a pet: drawn as a small beast, facing left or right on screen
		Art.new(ci).creature(n.beast, sp.x, sp.y, float(n.get("scale", 0.4)), f.x < 0 or f.y > 0, t, {"phase": float(s.home.x)})
		return
	var pic := _npc_picture(n.id, f, s)
	if not pic.is_empty():
		var k := 0.72 if float(n.pal.get("k", 1.0)) < 0.9 else 1.0
		Art.new(ci).ell(sp.x, sp.y, 10.0 * k, 4.0 * k, Color(0, 0, 0, 0.3))
		var r: Rect2 = pic[1]
		r.position.y -= _walk_bob(s) * k
		ci.draw_texture_rect(pic[0], r, false)
		return
	Art.new(ci).person(sp.x, sp.y, t, n.pal, f.x + f.y > 0, s.prog < 1.0, float(s.home.x), float(n.pal.get("k", 1.0)))


## How far a walking villager's body rises (px): a little down while the legs are apart (the stride, first
## half of each tile) and up as the legs pass under the body (second half), nothing when standing.
func _walk_bob(s: Dictionary) -> float:
	var q: float = s.prog
	if q >= 1.0:
		return 0.0
	if q < STRIDE_PART:
		return -0.7 * sin(PI * q / STRIDE_PART)
	return 1.8 * sin(PI * (q - STRIDE_PART) / (1.0 - STRIDE_PART))


const STRIDE_PART := 0.55  ## the share of each tile's step shown as a stride


## The baked picture of villager `id` (tools/nature_bake/npc_build.py and bake.gd: "npc/<id>_<frame>@<turn>")
## for its facing and walk, as [texture, rect], or [] when there is none (the villager is then drawn in code).
## Walking, the first part of each step (`STRIDE_PART`) shows a stride (left or right leg forward, by turns
## from tile to tile) and the rest the standing pose as the legs pass, so a stroll runs A, stand, B, stand.
func _npc_picture(id: String, f: Vector2i, s: Dictionary) -> Array:
	var turn := 0 if f.y > 0 else (90 if f.x > 0 else (180 if f.y < 0 else 270))
	var frame := "stand"
	if s.prog < STRIDE_PART:
		var to: Vector2i = s.pos
		frame = "stepA" if (to.x + to.y) % 2 == 0 else "stepB"
	var name := "npc/%s_%s@%d" % [id, frame, turn]
	if not Data.nature().has(name):
		return []
	var p := _npc_tile_f(s)
	return _flat(name, iso(p.x, p.y), 1.0)


## Keeps the hero's 3D view in step with the class, the facing and walking; null when the class
## has no model (the hero is then drawn in code).
func _update_hero3d(delta: float) -> void:
	var cls := String(Game.hero().get("cls", "")) if Game.state.has("hero") else ""
	var info: Dictionary = Data.game.classes.get(cls, {})
	var path: String = info.get("model", "")
	if path == "" or not ResourceLoader.exists(path):
		if hero3d:
			hero3d.queue_free()
			hero3d = null
		return
	if hero3d == null or hero3d.sp != "hero_" + cls:
		if hero3d:
			hero3d.queue_free()
		hero3d = Beast3D.new()
		add_child(hero3d)
		var opts := info.duplicate()
		opts["map"] = true
		hero3d.setup("", path, false, false, opts)
		hero3d.sp = "hero_" + cls
		hero3d.face(look, true)
	hero3d.face(look)
	hero3d.stride = move_toward(hero3d.stride, 1.0 if prog < 1.0 or free_moving else 0.0, delta * 8.0)
	hero3d.running = running
	# with the stick the legs keep pace with the walk (a light push, a slow stroll)
	hero3d.pace = clampf(hero_vel.length() * (RUN_STEP_TIME if running else STEP_TIME), STICK_SLOW, 1.0) if free_moving else 1.0
	hero3d.talking = talking
	hero3d.animate(t, 0.0, 0.0)


## Zzz drifting up from the sleeping hero's head (the story's opening): three letters, each rising,
## swaying, growing and fading in turn.
func _paint_zzz(ci: CanvasItem, pp: Vector2) -> void:
	var font := ThemeDB.fallback_font
	for i in 3:
		var f := fposmod(t * 0.45 + i / 3.0, 1.0)
		var at := pp + Vector2(-14.0 + 10.0 * f + sin(f * TAU + i) * 3.0, -10.0 - 30.0 * f)
		var size := int(9 + 8 * f)
		var col := Pal.TEXT
		col.a = asleep * minf(1.0, sin(f * PI) * 1.6)
		var out := Pal.SHADE
		out.a = col.a * 0.8
		ci.draw_string_outline(font, at, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, size, 2, out)
		ci.draw_string(font, at, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


# ---------- the blessing (the story's opening) ----------
# Elder Maren blesses him: he kneels, a column of golden light comes down on him with sparks spiralling
# up round him, a flash (main.gd: the screen goes white and the class, and so the model, changes under
# it), then the light lifts and the sparks burst outward in the colour of his blessing.
# main.gd tweens bless_t from 0 to BLESS_END; -1 is off.
const BLESS_FLASH := 2.6  # s: the flash, when he is blessed
const BLESS_END := 4.4
const BLESS_SPARKS := 16
var bless_t := -1.0
var bless_col := Pal.GOLD  # the sparks' colour: the blessing's own (main.gd)


func _paint_blessing(ci: CanvasItem, pp: Vector2, front: bool) -> void:
	var bt := bless_t
	var rise := clampf(bt / BLESS_FLASH, 0.0, 1.0)  # the light grows until the flash
	var after := clampf((bt - BLESS_FLASH) / (BLESS_END - BLESS_FLASH), 0.0, 1.0)  # then lifts
	var power := rise * rise * (1.0 - after)
	var glow := Pal.GOLD.lerp(Pal.TEXT, 0.35)
	if not front:
		# a ring of light on the ground, and the column coming down from the sky
		var col := glow
		col.a = 0.7 * power
		var top := pp.y - 300.0 * clampf(bt / 0.7, 0.0, 1.0)  # it comes down first
		for layer in 2:
			var w := (16.0 + 8.0 * sin(t * 9.0) * 0.3) * (1.6 if layer == 0 else 0.7) * (0.6 + 0.4 * rise) * (1.0 + after * 0.8)
			var c_bot := col
			c_bot.a = col.a * (0.5 if layer == 0 else 0.9)
			var c_top := c_bot
			c_top.a = 0.0
			ci.draw_polygon(PackedVector2Array([Vector2(pp.x - w, top), Vector2(pp.x + w, top), Vector2(pp.x + w, pp.y), Vector2(pp.x - w, pp.y)]),
				PackedColorArray([c_top, c_top, c_bot, c_bot]))
		ci.draw_set_transform(pp - ci.position, 0.0, Vector2(1.0, 0.5))
		for i in 3:
			var r := 18.0 + i * 7.0 + 4.0 * sin(t * 4.0 + i) + after * 30.0
			var rc := glow
			rc.a = power * (0.7 - i * 0.2)
			ci.draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, rc, 2.0 - i * 0.5, true)
		ci.draw_circle(Vector2.ZERO, 16.0, Color(glow, 0.25 * power))
		ci.draw_set_transform(-ci.position)
	# sparks: spiralling up round him until the flash, then bursting outward and fading
	for i in BLESS_SPARKS:
		var a0 := float(i) / BLESS_SPARKS * TAU
		var p: Vector2
		var alpha := 0.0
		if bt < BLESS_FLASH:
			var h := fposmod(bt * 34.0 + i * 13.0, 72.0)
			var a := a0 + bt * 3.2
			var r := 22.0 * (1.0 - h / 100.0)
			if (sin(a) > 0.0) != front:
				continue
			p = pp + Vector2(cos(a) * r, sin(a) * r * 0.5 - h)
			alpha = rise * sin(h / 72.0 * PI)
		else:
			if front == (i % 2 == 1):
				continue
			var e := bt - BLESS_FLASH
			var a := a0 + 0.3
			var r := 14.0 + e * 70.0 / (1.0 + e)
			p = pp + Vector2(cos(a) * r, sin(a) * r * 0.5 - 30.0 - 18.0 * sin(i * 1.7) + e * 12.0)
			alpha = 1.0 - after
		var sc := bless_col.lerp(Pal.TEXT, 0.4) if i % 3 == 0 else bless_col
		_sparkle(ci, p, 3.0 + 1.5 * sin(t * 12.0 + i), Color(sc, alpha))


## A little four-pointed star.
func _sparkle(ci: CanvasItem, p: Vector2, s: float, col: Color) -> void:
	if col.a <= 0.01:
		return
	ci.draw_polygon(PackedVector2Array([p + Vector2(0, -s * 1.6), p + Vector2(s * 0.35, 0), p + Vector2(0, s * 1.6), p + Vector2(-s * 0.35, 0)]), PackedColorArray([col]))
	ci.draw_polygon(PackedVector2Array([p + Vector2(-s * 1.6, 0), p + Vector2(0, s * 0.35), p + Vector2(s * 1.6, 0), p + Vector2(0, -s * 0.35)]), PackedColorArray([col]))


## The hero's picture on the map as [texture, Rect2, foot y] (for his shadow), [] if he is drawn in code.
func hero_picture() -> Array:
	if not hero3d or not Game.state.has("hero"):
		return []
	var pp := player_screen_pos()
	var k := HERO_PX_PER_M / hero3d.px_per_m()
	return [hero3d.get_texture(), Rect2(pp - hero3d.feet_px() * k, Vector2(hero3d.size) * k), pp.y]


func _paint_hero(ci: CanvasItem) -> void:
	if not Game.state.has("hero"):
		return
	ci.draw_set_transform(-ci.position)
	var pp := player_screen_pos()
	if hero3d:
		var a := Art.new(ci)
		if hero_lift < 1.0:
			a.ell(pp.x, pp.y, 10, 4, Color(0, 0, 0, 0.3))
		var k := HERO_PX_PER_M / hero3d.px_per_m()
		if bless_t >= 0.0:
			_paint_blessing(ci, pp, false)
		ci.draw_texture_rect(hero3d.get_texture(), Rect2(pp - hero3d.feet_px() * k, Vector2(hero3d.size) * k), false)
		if bless_t >= 0.0:
			_paint_blessing(ci, pp, true)
		if asleep > 0.0:
			_paint_zzz(ci, pp)
		return
	Art.new(ci).person(pp.x, pp.y, t, Rules.hero_palette(Game.hero()), look.x + look.y > 0, prog < 1.0 or free_moving)
