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
signal npc_tapped(npc: Dictionary)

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
const BLOCKING := [D.T.TREE, D.T.ROCK, D.T.WATER, D.T.HOUSE, D.T.WELL, D.T.WALL]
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
var pending_npc: Dictionary = {}
var cooldown := 0
var facing := Vector2i(0, 1)

# Cached drawing
var anim_mat := ShaderMaterial.new()
var props: Node2D  # Y-sorted: prop rows, houses, villagers, hero
var rows := {}  # depth key (depth * 10, rounded) -> Layer
var row_paint := {}  # depth key -> Array of Callable(g: Geo)
var npc_layers: Array = []
var hero_layer: Node2D


func _ready() -> void:
	rng.randomize()
	anim_mat.shader = ANIM_SHADER
	_build_layers()
	sync_from_state()


func sync_from_state() -> void:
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
	return Data.npc_at(x, y).is_empty()


# ---------- movement ----------

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var target := screen_to_tile(get_global_mouse_position())
		var npc := Data.npc_at(target.x, target.y)
		if not npc.is_empty():
			var near := absi(target.x - px) + absi(target.y - py) == 1
			if near:
				npc_tapped.emit(npc)
			else:
				var best: Array[Vector2i] = []
				for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q := find_path(Vector2i(px, py), target + dd)
					if not q.is_empty() and (best.is_empty() or q.size() < best.size()):
						best = q
				path = best
				pending_npc = npc
			return
		var p := find_path(Vector2i(px, py), target)
		if p.is_empty() and target != Vector2i(px, py):
			message.emit("You can't get there.")
		path = p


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
			pending_npc = {}
			var nxt := Vector2i(px, py) + dir
			var n := Data.npc_at(nxt.x, nxt.y)
			if not n.is_empty():
				facing = dir
				npc_tapped.emit(n)
			else:
				_try_step(nxt)
		elif not path.is_empty():
			_try_step(path.pop_front())
		elif not pending_npc.is_empty():
			var n2 := pending_npc
			pending_npc = {}
			if absi(int(n2.x) - px) + absi(int(n2.y) - py) == 1:
				npc_tapped.emit(n2)
	if visible:
		var pf := player_tile_f()
		hero_layer.position = _depth_pos(pf.x + pf.y + 0.5)
		hero_layer.queue_redraw()
		for l in npc_layers:
			l.queue_redraw()


func _try_step(n: Vector2i) -> void:
	if not walkable(n.x, n.y):
		path.clear()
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
	var changed := false  # something worth saving right away (otherwise just the position)
	for g in Data.world.gems:
		if int(g.x) == px and int(g.y) == py and not (int(g.id) in st.collected):
			st.collected.append(int(g.id))
			st.stones = int(st.stones) + 2
			changed = true
			message.emit("Found 2 binding stones!")
	for b in Data.world.boxes:
		if int(b.x) == px and int(b.y) == py and not (int(b.id) in st.opened):
			if b.lock and int(st.keys) <= 0:
				message.emit("Locked chest. You need a key.")
			else:
				if b.lock:
					st.keys = int(st.keys) - 1
				st.opened.append(int(b.id))
				var it := {"k": b.k, "el": b.el, "t": int(b.tier)}
				st.items.append(it)
				changed = true
				message.emit("%s: %s %s!" % ["Unlocked a chest" if b.lock else "Opened a chest", Rules.item_name(it), Rules.stars(it)])
	for f in Data.world.finds:
		if int(f.x) == px and int(f.y) == py and not (int(f.id) in st.found):
			st.found.append(int(f.id))
			st.mats[f.el] = int(st.mats.get(f.el, 0)) + 1
			changed = true
			message.emit("Found %s!" % Data.game.mat_names[f.el])
	if changed:
		var key := _key(px + py + 0.3)
		if rows.has(key):
			rows[key].queue_redraw()
	var tl := Data.tile(px, py)
	if tl == D.T.SHRINE:
		Game.heal_all()
		if int(st.stones) < 5:
			st.stones = 5
		var si := -1
		for i in Data.world.shrines.size():
			var sh: Dictionary = Data.world.shrines[i]
			if int(sh.x) == px and int(sh.y) == py:
				si = i
		var fresh := si >= 0 and int(st.last_shrine) != si
		if si >= 0:
			st.last_shrine = si
		changed = true
		message.emit("Shrine restored your beasts. You will return here if all your beasts faint." if fresh else "The shrine restores your beasts.")
	if changed:
		Game.save_game()
	else:
		Game.save_soon()
	moved.emit()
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
		_new_layer(props, float(h.x) + float(h.y) + 2.5, _batched([paint_house.bind(h)]))
	for n in Data.world.npcs:
		npc_layers.append(_new_layer(props, float(n.x) + float(n.y) + 0.5, _paint_npc.bind(n), false))
	hero_layer = _new_layer(props, 0.0, _paint_hero, false)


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
		D.T.TOWN, D.T.WALL:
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


func paint_wall(g: Geo, c: Vector2, x: int, y: int) -> void:
	var gate := false
	for gt in [Vector2i(19, 16), Vector2i(26, 20)]:
		if absi(gt.x - x) + absi(gt.y - y) == 1:
			gate = true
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
	# A 2x2 house: the footprint corners in tile space, lifted into a box with a gabled roof.
	var x := float(h.x) - 0.5
	var y := float(h.y) - 0.5
	var wh := 34.0
	var a := iso(x, y)
	var b := iso(x + 2, y)
	var c := iso(x + 2, y + 2)
	var d := iso(x, y + 2)
	var up := Vector2(0, -wh)
	var wall := Color.html(h.wall)
	g.ell((a + c) / 2.0 + Vector2(0, 6), 66, 22, Color(0, 0, 0, 0.22))
	g.poly([d, c, c + up, d + up], wall.darkened(0.12))
	g.poly([b, c, c + up, b + up], wall.darkened(0.25))
	# door and windows on the front-left face
	var door_base := d.lerp(c, 0.5)
	g.poly([door_base + Vector2(-7, -3), door_base + Vector2(7, 3), door_base + Vector2(7, -19), door_base + Vector2(-7, -25)], Color.html(h.door))
	for f in [0.2, 0.8]:
		var wp := d.lerp(c, f) + Vector2(0, -20)
		g.poly([wp + Vector2(-5, -2), wp + Vector2(5, 3), wp + Vector2(5, -7), wp + Vector2(-5, -12)], Color.html("#ffe9a8"))
	# roof: ridge runs along the x axis
	var ridge_up := Vector2(0, -wh - 26)
	var r1 := iso(x, y + 1) + ridge_up
	var r2 := iso(x + 2, y + 1) + ridge_up
	var roof := Color.html(h.roof)
	g.poly([a + up, b + up, r2, r1], roof.darkened(0.15))
	g.poly([d + up + Vector2(0, 3), c + up + Vector2(0, 3), r2, r1], roof)
	g.poly([b + up, c + up + Vector2(0, 3), r2], roof.darkened(0.3))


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
	if int(n.x) < 0:
		return
	ci.draw_set_transform(-ci.position)
	var np := iso(n.x, n.y)
	Art.new(ci).person(np.x, np.y, t, n.pal, true, false, float(n.x))


func _paint_hero(ci: CanvasItem) -> void:
	if not Game.state.has("hero"):
		return
	ci.draw_set_transform(-ci.position)
	var pp := player_screen_pos()
	Art.new(ci).person(pp.x, pp.y, t, Rules.hero_palette(Game.hero()), facing.x + facing.y > 0, prog < 1.0)
