extends Node2D
## The isometric overworld: draws the island in code (no sprites yet),
## moves the hero tile by tile and rolls wild encounters in tall grass.
##
## Drawing is cached: the ground is one layer and the props are grouped by depth
## (one layer per diagonal row), each built once and sent to the GPU as a single
## triangle batch (see geo.gd). Only the people are redrawn every frame. A Y-sorted
## parent keeps the hero behind trees and walls and inside tall grass. Water, grass,
## gems and shrines animate in shaders/world_anim.gdshader.

signal message(text: String)
signal moved
signal encounter
signal npc_talk(npc: Dictionary)  # the action button was pressed facing a villager

const D := preload("res://scripts/data.gd")
const Art := preload("res://scripts/art.gd")
const Rules := preload("res://scripts/rules.gd")
const Geo := preload("res://scripts/geo.gd")
const Layer := preload("res://scripts/layer.gd")
const ANIM_SHADER := preload("res://shaders/world_anim.gdshader")
const TW := 64.0
const TH := 32.0
const STEP_TIME := 0.16
const ENCOUNTER_CHANCE := 0.13
const BLOCKING := [D.T.TREE, D.T.ROCK, D.T.WATER, D.T.HOUSE, D.T.WELL, D.T.WALL, D.T.CASTLE, D.T.SHRINE]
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
var active := false
var pending_face := Vector2i(-1, -1)  # after a tap on a thing: turn to face it on arrival
var things := {}  # Vector2i -> {kind: npc / chest / gem / find / shrine, ...}; see refresh_things()
var cooldown := 0
var facing := Vector2i(0, 1)

# Cached drawing
var anim_mat := ShaderMaterial.new()
var props: Node2D  # Y-sorted: prop rows, houses, villagers, hero
var rows := {}  # depth key (depth * 10, rounded) -> Layer
var row_paint := {}  # depth key -> Array of Callable(g: Geo)
var npc_layers: Array = []  # [layer, npc] pairs
var hero_layer: Node2D
var bubble_layer: Node2D  # speech bubbles, drawn above everything

# Villagers at runtime: npc id -> {npc, pos, from, prog, facing, home, radius, step, wait,
# bark_t, bark, bark_left}. Villagers with "wander" in world.json stroll around their home tile.
var npcs := {}
var occupied := {}  # tile -> npc id: the tile a walking villager is just leaving
var talking_id := ""  # the villager in a conversation with the hero (stands still, faces the hero)
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


func _ready() -> void:
	rng.randomize()
	anim_mat.shader = ANIM_SHADER
	_reset_npcs()
	_build_layers()
	sync_from_state()


func sync_from_state() -> void:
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
	path.clear()
	pending_face = Vector2i(-1, -1)
	# A loaded or new game has its own opened chests and collected pickups.
	for layer in rows.values():
		layer.queue_redraw()


func teleport(x: int, y: int) -> void:
	Game.state.px = x
	Game.state.py = y
	sync_from_state()


# ---------- coordinates ----------

func iso(x: float, y: float) -> Vector2:
	return Vector2((x - y) * TW / 2.0, (x + y) * TH / 2.0)


func screen_to_tile(p: Vector2) -> Vector2i:
	var a := p.x / (TW / 2.0)
	var b := p.y / (TH / 2.0)
	return Vector2i(roundi((a + b) / 2.0), roundi((b - a) / 2.0))


func player_tile_f() -> Vector2:
	return Vector2(from).lerp(Vector2(to), prog)


func player_screen_pos() -> Vector2:
	var p := player_tile_f()
	return iso(p.x, p.y)


func walkable(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= Data.map_w or y >= Data.map_h:
		return false
	if Data.tile(x, y) in BLOCKING:
		return false
	return not things.has(Vector2i(x, y)) and not occupied.has(Vector2i(x, y))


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
	for g in Data.world.gems:
		if not (int(g.id) in st.get("collected", [])):
			things[Vector2i(int(g.x), int(g.y))] = {"kind": "gem", "gem": g}
	for f in Data.world.finds:
		if not (int(f.id) in st.get("found", [])):
			things[Vector2i(int(f.x), int(f.y))] = {"kind": "find", "find": f}
	for i in Data.world.shrines.size():
		var sh: Dictionary = Data.world.shrines[i]
		things[Vector2i(int(sh.x), int(sh.y))] = {"kind": "shrine", "index": i}


## The thing on the tile the hero faces, or {}.
func front_thing() -> Dictionary:
	if prog < 1.0:
		return {}
	return things.get(Vector2i(px, py) + facing, {})


## What the action button would do right now ("Talk", "Open"...), or "" if nothing is in front.
func action_label() -> String:
	match front_thing().get("kind", ""):
		"npc":
			return "Talk"
		"chest":
			return "Open"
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
		"chest":
			var b: Dictionary = th.box
			if b.lock and int(st.keys) <= 0:
				message.emit("A locked chest. You need a key.")
				return
			if b.lock:
				st.keys = int(st.keys) - 1
			st.opened.append(int(b.id))
			var it := {"k": b.k, "el": b.el, "t": int(b.tier)}
			st.items.append(it)
			message.emit("%s: %s %s!" % ["Unlocked the chest" if b.lock else "Opened the chest", Rules.item_name(it), Rules.stars(it)])
			_redraw_pickup_row(b)
		"gem":
			st.collected.append(int(th.gem.id))
			st.stones = int(st.stones) + 2
			message.emit("Found 2 binding stones!")
			_redraw_pickup_row(th.gem)
		"find":
			var f: Dictionary = th.find
			st.found.append(int(f.id))
			st.mats[f.el] = int(st.mats.get(f.el, 0)) + 1
			message.emit("Found %s!" % Data.game.mat_names[f.el])
			_redraw_pickup_row(f)
		"shrine":
			var si: int = th.index
			Game.heal_all()
			if int(st.stones) < 5:
				st.stones = 5
			var fresh := int(st.last_shrine) != si
			st.last_shrine = si
			message.emit("The shrine restores your beasts. You will return here if all of them faint." if fresh else "The shrine restores your beasts.")
	refresh_things()
	Game.save_game()
	moved.emit()  # refreshes the HUD counters


func _redraw_pickup_row(o: Dictionary) -> void:
	var key := _key(float(o.x) + float(o.y) + 0.3)
	if rows.has(key):
		rows[key].queue_redraw()


# ---------- villagers: walking, turning to the hero, speech bubbles ----------

func _reset_npcs() -> void:
	npcs.clear()
	occupied.clear()
	talking_id = ""
	for n in Data.world.npcs:
		if int(n.x) < 0:
			continue
		var home := Vector2i(int(n.x), int(n.y))
		var step := float(n.get("step", 0.5))
		npcs[n.id] = {
			"npc": n, "pos": home, "from": home, "prog": 1.0, "facing": Vector2i(0, 1), "home": home,
			"radius": int(n.get("wander", 0)), "step": step, "wait": rng.randf_range(0.5, 3.0),
			"bark_t": rng.randf_range(3.0, 12.0), "bark": "", "bark_left": 0.0,
		}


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
				var barks: Array = Data.game.get("dialogue", {}).get(id, {}).get("barks", [])
				var dist: int = absi(s.pos.x - hero.x) + absi(s.pos.y - hero.y)
				if active and not barks.is_empty() and dist <= 8 and showing < 2 and id != talking_id:
					s.bark = barks[rng.randi() % barks.size()]
					s.bark_left = 2.8
					showing += 1
		# walking
		if s.prog < 1.0:
			s.prog = minf(1.0, s.prog + delta / s.step)
			if s.prog >= 1.0:
				occupied.erase(s.from)
				s.from = s.pos
			continue
		var d: Vector2i = hero - s.pos
		var next_to_hero := absi(d.x) + absi(d.y) == 1
		if id == talking_id or next_to_hero:
			# stand still and turn toward the hero while they are next to you
			if next_to_hero:
				s.facing = d
			s.wait = maxf(s.wait, 1.0)
			continue
		if s.radius <= 0:
			continue
		s.wait -= delta
		if s.wait > 0.0:
			continue
		s.wait = rng.randf_range(s.step * 4.0, s.step * 12.0)
		var dir: Vector2i = DIRS[rng.randi() % 4]
		s.facing = dir
		var n: Vector2i = s.pos + dir
		if _npc_can_step(s, n):
			things.erase(s.pos)
			occupied[s.pos] = id
			s.from = s.pos
			s.pos = n
			s.prog = 0.0
			things[n] = {"kind": "npc", "npc": s.npc}


func _npc_can_step(s: Dictionary, n: Vector2i) -> bool:
	var home: Vector2i = s.home
	if absi(n.x - home.x) + absi(n.y - home.y) > s.radius:
		return false
	if not walkable(n.x, n.y) or Data.tile(n.x, n.y) == D.T.PATH:  # villagers keep off the roads
		return false
	if n == Vector2i(px, py) or n == from or (not path.is_empty() and path[0] == n):
		return false
	return true


var _bubble_sb := StyleBoxFlat.new()


func _paint_bubbles(ci: CanvasItem) -> void:
	if not active:
		return
	var font := ThemeDB.fallback_font
	for id in npcs:
		var s: Dictionary = npcs[id]
		if s.bark_left <= 0.0:
			continue
		var p := _npc_tile_f(s)
		var k := float(s.npc.pal.get("k", 1.0))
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
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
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
			if not came.has(n) and walkable(n.x, n.y):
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
		prog = min(1.0, prog + delta / STEP_TIME)
		if prog >= 1.0:
			_arrive()
	if prog >= 1.0 and active:
		var dir := Vector2i.ZERO
		if Input.is_action_pressed("move_up"):
			dir = Vector2i(0, -1)
		elif Input.is_action_pressed("move_down"):
			dir = Vector2i(0, 1)
		elif Input.is_action_pressed("move_left"):
			dir = Vector2i(-1, 0)
		elif Input.is_action_pressed("move_right"):
			dir = Vector2i(1, 0)
		if dir != Vector2i.ZERO:
			path.clear()
			pending_face = Vector2i(-1, -1)
			facing = dir  # walking into something just turns you toward it
			_try_step(Vector2i(px, py) + dir)
		elif not path.is_empty():
			_try_step(path.pop_front())
		elif pending_face.x >= 0:
			_face_pending()
	if visible:
		if Game.state.has("hero"):
			_update_npcs(delta)
		var pf := player_tile_f()
		hero_layer.position = _depth_pos(pf.x + pf.y + 0.5)
		hero_layer.queue_redraw()
		for pair in npc_layers:
			var p := _npc_tile_f(npcs.get(pair[1].id, {}))
			pair[0].position = _depth_pos(p.x + p.y + 0.5)
			pair[0].queue_redraw()
		bubble_layer.queue_redraw()


func _try_step(n: Vector2i) -> void:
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


func _arrive() -> void:
	var st := Game.state
	st.px = px
	st.py = py
	Game.save_soon()
	moved.emit()
	var tl := Data.tile(px, py)
	if cooldown > 0:
		cooldown -= 1
	elif tl == D.T.TALL and not Data.in_town(px, py) and rng.randf() < ENCOUNTER_CHANCE:
		path.clear()
		encounter.emit()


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
	# Ground: every tile in back-to-front order, one batch.
	var ground: Array = []
	for s in Data.map_w + Data.map_h - 1:
		for x in range(maxi(0, s - Data.map_h + 1), mini(s, Data.map_w - 1) + 1):
			var y := s - x
			var tl := Data.tile(x, y)
			ground.append(paint_ground.bind(x, y, tl))
			var c := iso(x, y)
			match tl:
				D.T.TREE:
					_add_prop(s, paint_tree.bind(c, x, y))
				D.T.ROCK:
					_add_prop(s, paint_rock.bind(c))
				D.T.WALL:
					_add_prop(s, paint_wall.bind(c, x, y))
				D.T.SHRINE:
					_add_prop(s, paint_shrine.bind(c))
				D.T.WELL:
					_add_prop(s + 0.3, paint_well.bind(c))
				D.T.TALL:
					_add_prop(s + 0.6, paint_blades.bind(c, x, y))
	_new_layer(self, 0.0, _batched(ground))
	props = Node2D.new()
	props.y_sort_enabled = true
	add_child(props)
	# Pickups share the rows; their painters skip what has been taken, and a row is
	# redrawn when something on it is picked up.
	for b in Data.world.boxes:
		_add_prop(float(b.x) + float(b.y) + 0.3, paint_chest.bind(b))
	for f in Data.world.finds:
		_add_prop(float(f.x) + float(f.y) + 0.3, paint_find.bind(f))
	for gm in Data.world.gems:
		_add_prop(float(gm.x) + float(gm.y) + 0.3, paint_gem.bind(gm))
	for key in row_paint:
		rows[key] = _new_layer(props, key / 10.0, _batched(row_paint[key]))
	for h in Data.world.houses:
		# A depth between the tiles behind the house and the tiles in front of it
		# (works for footprints whose sides differ by less than 2 tiles: 2x2 and 3x2).
		_new_layer(props, float(h.x) + float(h.y) + (float(h.get("w", 2)) + 2.0 - 1.0) / 2.0, _batched([paint_house.bind(h)]))
	if Data.world.has("castle"):
		_build_castle(Data.world.castle)
	for n in Data.world.npcs:
		if int(n.x) >= 0:
			npc_layers.append([_new_layer(props, float(n.x) + float(n.y) + 0.5, _paint_npc.bind(n), false), n])
	hero_layer = _new_layer(props, 0.0, _paint_hero, false)
	bubble_layer = _new_layer(self, 0.0, _paint_bubbles, false)
	bubble_layer.z_index = 10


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


func tile_color(tl: int, x: int, y: int) -> Color:
	var v := float((x * 92837 + y * 12347) % 7) / 7.0
	match tl:
		D.T.TALL:
			return hsl(104 + v * 8, 0.46, 0.32 + v * 0.04)
		D.T.WATER:
			return hsl(205, 0.62, 0.44)  # shimmers in the shader
		D.T.SAND:
			return hsl(43, 0.52, 0.67 + v * 0.05)
		D.T.PATH, D.T.SHRINE:
			return hsl(34, 0.28, 0.56 + v * 0.05)
		D.T.TOWN, D.T.WALL, D.T.CASTLE:
			return hsl(30, 0.10, 0.62 + v * 0.05)
	return hsl(96 + v * 12, 0.40, 0.41 + v * 0.05)


func diamond(c: Vector2, hw: float, hh: float) -> Array:
	return [c + Vector2(0, -hh), c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(-hw, 0)]


func paint_ground(g: Geo, x: int, y: int, tl: int) -> void:
	var c := iso(x, y)
	var water := tl == D.T.WATER
	if water:
		c.y += 6
	var col := tile_color(tl, x, y)
	var anim := Vector2(A_WATER, x * 0.7 + y * 0.5) if water else Geo.STILL
	var hw := TW / 2.0
	var hh := TH / 2.0
	var d := 10.0
	g.poly([c + Vector2(-hw, 0), c + Vector2(0, hh), c + Vector2(0, hh + d), c + Vector2(-hw, d)], col.darkened(0.38), anim)
	g.poly([c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(0, hh + d), c + Vector2(hw, d)], col.darkened(0.22), anim)
	g.poly(diamond(c, hw, hh), col, anim)
	if tl == D.T.TOWN:
		var line := Color(0.24, 0.2, 0.16, 0.22)
		for k in [-0.5, 0.0, 0.5]:
			g.line(c + Vector2(-hw / 2 + k * hw, -hh / 2 + k * hh), c + Vector2(hw / 2 + k * hw, hh / 2 + k * hh), line, 1.0)
	elif water:
		g.line(c + Vector2(-10, -2), c + Vector2(2, -2), Color(1, 1, 1, 0.35), 1.5, Vector2(A_WAVE, x + y))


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
	var wh := 34.0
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
	var door_base := d.lerp(c, 0.5)
	g.poly([door_base + Vector2(-7, -3), door_base + Vector2(7, 3), door_base + Vector2(7, -19), door_base + Vector2(-7, -25)], Color.html(h.door))
	for f in [0.18, 0.82]:
		var wp := d.lerp(c, f) + Vector2(0, -20)
		g.poly([wp + Vector2(-5, -2), wp + Vector2(5, 3), wp + Vector2(5, -7), wp + Vector2(-5, -12)], Color.html("#ffe9a8"))
	# roof: ridge runs along the x axis
	var ridge_up := Vector2(0, -wh - 26)
	var r1 := iso(x, y + 1) + ridge_up
	var r2 := iso(x + hw, y + 1) + ridge_up
	var roof := Color.html(h.roof)
	g.poly([a + up, b + up, r2, r1], roof.darkened(0.15))
	g.poly([d + up + Vector2(0, 3), c + up + Vector2(0, 3), r2, r1], roof)
	g.poly([b + up, c + up + Vector2(0, 3), r2], roof.darkened(0.3))
	if h.has("icon"):
		paint_sign(g, door_base + Vector2(14, -27), String(h.icon), Color.html(h.get("em", "#ffd166")))


# ---------- the castle ----------
# Too big to sort by one depth, so it is split into layers:
#  - each tile of the two visible walls is its own layer, sorted at that tile's depth;
#  - the lower part of the left, right and front towers likewise;
#  - everything above head height (roof platform, battlements, keep, tower tops) is one layer
#    sorted just after the tiles behind the castle, since nobody walking by reaches that high.

const CASTLE_WALL_H := 64.0
const CASTLE_TOWER_H := 100.0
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
	g.line(p0 + Vector2(0, -22), p1 + Vector2(0, -22), wall.darkened(0.2), 1.0)
	g.line(p0 + Vector2(0, -44), p1 + Vector2(0, -44), wall.darkened(0.2), 1.0)
	var mid := (p0 + p1) / 2.0
	var center := int(cs.x) + int(cs.w) / 2
	if x == center:
		# arched gate with a portcullis
		var g0 := p0.lerp(p1, 0.12)
		var g1 := p0.lerp(p1, 0.88)
		var stone := wall.darkened(0.35)
		g.poly([g0 + Vector2(-3, 1), g1 + Vector2(3, 3), g1 + Vector2(3, -30), mid + Vector2(0, -42), g0 + Vector2(-3, -32)], stone)
		g.poly([g0, g1, g1 + Vector2(0, -27), mid + Vector2(0, -38), g0 + Vector2(0, -29)], Color.html("#2b2118"))
		for f in [0.25, 0.5, 0.75]:
			var gp := g0.lerp(g1, f)
			var top := -27.0 - (1.0 - absf(f - 0.5) * 2.0) * 9.0
			g.line(gp, gp + Vector2(0, top), Color.html("#6b5a48"), 1.5)
		g.line(g0.lerp(g1, 0.0) + Vector2(0, -14), g1 + Vector2(0, -12), Color.html("#6b5a48"), 1.5)
	elif absi(x - center) == 2:
		# hanging banner
		var ban := Color.html(cs.banner)
		g.poly([mid + Vector2(-6, -55), mid + Vector2(6, -49), mid + Vector2(6, -22), mid + Vector2(0, -15), mid + Vector2(-6, -26)], ban)
		g.ell(mid + Vector2(0, -36), 3.2, 3.2, Color.html(cs.trim), Geo.STILL, 10)
	elif (x - int(cs.x)) % 2 == 1:
		g.poly([mid + Vector2(-1.5, -40), mid + Vector2(1.5, -38.5), mid + Vector2(1.5, -26.5), mid + Vector2(-1.5, -28)], Color.html("#2b2118"))


## The right (+x) wall beside tile row y.
func _castle_right_seg(g: Geo, cs: Dictionary, y: int) -> void:
	var xr := float(cs.x) + float(cs.w) - 0.5
	var p0 := iso(xr, y - 0.5)
	var p1 := iso(xr, y + 0.5)
	var up := Vector2(0, -CASTLE_WALL_H)
	var wall := Color.html(cs.wall)
	g.poly([p0, p1, p1 + up, p0 + up], wall.darkened(0.28))
	g.line(p0 + Vector2(0, -22), p1 + Vector2(0, -22), wall.darkened(0.36), 1.0)
	g.line(p0 + Vector2(0, -44), p1 + Vector2(0, -44), wall.darkened(0.36), 1.0)
	if (y - int(cs.y)) % 2 == 1:
		var mid := (p0 + p1) / 2.0
		g.poly([mid + Vector2(-1.5, -38.5), mid + Vector2(1.5, -40), mid + Vector2(1.5, -28), mid + Vector2(-1.5, -26.5)], Color.html("#2b2118"))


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
		g.poly([base + Vector2(-1.5, -40), base + Vector2(1.5, -40), base + Vector2(1.5, -28), base + Vector2(-1.5, -28)], Color.html("#2b2118"))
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
	var kh := Vector2(0, -50)
	var A := iso(kx, ky) + up
	var B := iso(kx + kw, ky) + up
	var C := iso(kx + kw, ky + kd) + up
	var D := iso(kx, ky + kd) + up
	g.poly([D, C, C + kh, D + kh], wall.darkened(0.1))
	g.poly([B, C, C + kh, B + kh], wall.darkened(0.27))
	for f in [0.3, 0.7]:
		var wp := D.lerp(C, f) + Vector2(0, -30)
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


func paint_shrine(g: Geo, c: Vector2) -> void:
	g.ell(c + Vector2(0, 2), 18, 7, Color(0, 0, 0, 0.25))
	g.poly([c + Vector2(-9, 0), c + Vector2(9, 0), c + Vector2(7, -20), c + Vector2(-7, -20)], Color.html("#9aa3b8"))
	g.ell(c + Vector2(0, -38), 16, 16, Color(0.45, 1.0, 0.85, 0.25), Vector2(A_GLOW, 0))
	var bob := Vector2(A_CRYSTAL, 0)
	g.poly([c + Vector2(0, -56), c + Vector2(8, -38), c + Vector2(0, -24), c + Vector2(-8, -38)], Color.html("#6ff2d0"), bob)
	g.poly([c + Vector2(0, -56), c + Vector2(8, -38), c + Vector2(0, -38)], Color.html("#c9fff1"), bob)


func paint_well(g: Geo, c: Vector2) -> void:
	g.ell(c + Vector2(0, 2), 16, 7, Color(0, 0, 0, 0.25))
	g.ell(c + Vector2(0, -6), 14, 7, Color.html("#8f8a82"))
	g.ell(c + Vector2(0, -7), 10, 5, Color.html("#2c5d8a"))
	g.rect(Rect2(c.x - 13, c.y - 30, 3, 24), Color.html("#6b4a2f"))
	g.rect(Rect2(c.x + 10, c.y - 30, 3, 24), Color.html("#6b4a2f"))
	g.poly([c + Vector2(-17, -28), c + Vector2(0, -40), c + Vector2(17, -28)], Color.html("#a8452f"))


func paint_chest(g: Geo, b: Dictionary) -> void:
	if int(b.id) in Game.state.get("opened", []):
		return
	var c := iso(b.x, b.y)
	var locked := bool(b.lock)
	g.ell(c, 13, 5, Color(0, 0, 0, 0.25))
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


func paint_gem(g: Geo, gm: Dictionary) -> void:
	if int(gm.id) in Game.state.get("collected", []):
		return
	var c := iso(gm.x, gm.y)
	g.poly([c + Vector2(0, -20), c + Vector2(6, -12), c + Vector2(0, -4), c + Vector2(-6, -12)], Color.html("#ffd166"), Vector2(A_BOB, c.x))


func paint_find(g: Geo, f: Dictionary) -> void:
	if int(f.id) in Game.state.get("found", []):
		return
	var c := iso(f.x, f.y)
	var col := Data.nature_color(f.el)
	var bob := Vector2(A_BOB, c.x)
	g.ell(c + Vector2(0, -12), 8, 8, Color(col, 0.3), bob, 14)
	g.ell(c + Vector2(0, -12), 4, 4, col, bob, 10)


# ---------- people (redrawn every frame) ----------

func _paint_npc(ci: CanvasItem, n: Dictionary) -> void:
	var s: Dictionary = npcs.get(n.id, {})
	if s.is_empty():
		return
	ci.draw_set_transform(-ci.position)
	var p := _npc_tile_f(s)
	var sp := iso(p.x, p.y)
	var f: Vector2i = s.facing
	Art.new(ci).person(sp.x, sp.y, t, n.pal, f.x + f.y > 0, s.prog < 1.0, float(s.home.x), float(n.pal.get("k", 1.0)))


func _paint_hero(ci: CanvasItem) -> void:
	if not Game.state.has("hero"):
		return
	ci.draw_set_transform(-ci.position)
	var pp := player_screen_pos()
	Art.new(ci).person(pp.x, pp.y, t, Rules.hero_palette(Game.hero()), facing.x + facing.y > 0, prog < 1.0)
