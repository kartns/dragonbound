extends Node2D
## The isometric overworld: draws the island in code (no sprites yet),
## moves the hero tile by tile and rolls wild encounters in tall grass.

signal message(text: String)
signal moved

const D := preload("res://scripts/data.gd")
const TW := 64.0
const TH := 32.0
const STEP_TIME := 0.16
const ENCOUNTER_CHANCE := 0.13
const BLOCKING := [D.T.TREE, D.T.ROCK, D.T.WATER, D.T.HOUSE, D.T.WELL, D.T.WALL]
const HERO_PAL := {"skin": "#f1c27d", "hair": "#4a2f20", "shirt": "#b8342a", "trim": "#e9c46a", "pants": "#2b2d42"}

var t := 0.0
var rng := RandomNumberGenerator.new()
# Hero: current tile, tile moving from/to, progress of the current step, queued path.
var px := 0
var py := 0
var from := Vector2i.ZERO
var to := Vector2i.ZERO
var prog := 1.0
var path: Array[Vector2i] = []


func _ready() -> void:
	rng.randomize()
	px = int(Game.state.px)
	py = int(Game.state.py)
	if not walkable(px, py):
		var s: Dictionary = Data.world.start
		px = int(s.x)
		py = int(s.y)
	from = Vector2i(px, py)
	to = from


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
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var target := screen_to_tile(get_global_mouse_position())
		var npc := Data.npc_at(target.x, target.y)
		if not npc.is_empty():
			message.emit("%s: (dialogue comes in a later step)" % npc.name)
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
	if prog >= 1.0:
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
			_try_step(Vector2i(px, py) + dir)
		elif not path.is_empty():
			_try_step(path.pop_front())
	queue_redraw()


func _try_step(n: Vector2i) -> void:
	if not walkable(n.x, n.y):
		path.clear()
		return
	from = Vector2i(px, py)
	to = n
	px = n.x
	py = n.y
	prog = 0.0


func _arrive() -> void:
	Game.state.px = px
	Game.state.py = py
	Game.save_game()
	moved.emit()
	var tl := Data.tile(px, py)
	if tl == D.T.SHRINE:
		message.emit("The shrine restores your flight.")
	elif tl == D.T.TALL and not Data.in_town(px, py) and rng.randf() < ENCOUNTER_CHANCE:
		path.clear()
		var sp := Data.pick_wild_species(rng)
		var info := Data.species(sp)
		message.emit("A wild %s (%s) appears! Battles are the next step of the port." % [info.n, info.el])


# ---------- drawing ----------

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
			return hsl(205, 0.62, 0.44 + sin(t * 2.0 + x * 0.7 + y * 0.5) * 0.04)
		D.T.SAND:
			return hsl(43, 0.52, 0.67 + v * 0.05)
		D.T.PATH, D.T.SHRINE:
			return hsl(34, 0.28, 0.56 + v * 0.05)
		D.T.TOWN, D.T.WALL:
			return hsl(30, 0.10, 0.62 + v * 0.05)
	return hsl(96 + v * 12, 0.40, 0.41 + v * 0.05)


func poly(points: Array, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), col)


func ell(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 18:
		var a := TAU * i / 18.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


func diamond(c: Vector2, hw: float, hh: float) -> Array:
	return [c + Vector2(0, -hh), c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(-hw, 0)]


func ground(x: int, y: int, tl: int) -> void:
	var c := iso(x, y)
	if tl == D.T.WATER:
		c.y += 6
	var col := tile_color(tl, x, y)
	var hw := TW / 2.0
	var hh := TH / 2.0
	var d := 10.0
	poly([c + Vector2(-hw, 0), c + Vector2(0, hh), c + Vector2(0, hh + d), c + Vector2(-hw, d)], col.darkened(0.38))
	poly([c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(0, hh + d), c + Vector2(hw, d)], col.darkened(0.22))
	poly(diamond(c, hw, hh), col)
	if tl == D.T.TOWN:
		var line := Color(0.24, 0.2, 0.16, 0.22)
		for k in [-0.5, 0.0, 0.5]:
			draw_line(c + Vector2(-hw / 2 + k * hw, -hh / 2 + k * hh), c + Vector2(hw / 2 + k * hw, hh / 2 + k * hh), line, 1.0)
	elif tl == D.T.WATER:
		var o := sin(t * 1.5 + x + y) * 6.0
		draw_line(c + Vector2(-10 + o, -2), c + Vector2(2 + o, -2), Color(1, 1, 1, 0.35), 1.5)


func blades(c: Vector2, x: int, y: int) -> void:
	for i in 5:
		var bx := c.x - 18 + i * 9 + ((x * 7 + y * 3 + i * 5) % 5)
		var by := c.y - 2 + ((i * 7 + x) % 6)
		var sway := sin(t * 2.0 + x + i) * 2.0
		draw_colored_polygon(PackedVector2Array([Vector2(bx - 2, by), Vector2(bx + sway, by - 13), Vector2(bx + 2, by)]), hsl(110, 0.5, 0.28 + i * 0.02))


func tree(c: Vector2, x: int, y: int) -> void:
	ell(c + Vector2(0, 2), 16, 6, Color(0, 0, 0, 0.25))
	draw_rect(Rect2(c.x - 3, c.y - 18, 6, 18), Color.html("#6b4a2f"))
	var pine := (x * 13 + y * 7) % 3 == 0
	if pine:
		for i in 3:
			var w := 18.0 - i * 4
			var top := c.y - 22 - i * 11
			poly([Vector2(c.x - w, top + 14), Vector2(c.x, top - 12), Vector2(c.x + w, top + 14)], hsl(140, 0.45, 0.26 + i * 0.04))
	else:
		ell(c + Vector2(0, -32), 18, 16, hsl(110, 0.42, 0.3))
		ell(c + Vector2(-5, -37), 11, 9, hsl(105, 0.45, 0.38))


func rock(c: Vector2) -> void:
	ell(c + Vector2(0, 2), 15, 6, Color(0, 0, 0, 0.25))
	poly([c + Vector2(-14, 2), c + Vector2(-10, -12), c + Vector2(2, -18), c + Vector2(13, -8), c + Vector2(14, 2)], Color.html("#7d8290"))
	poly([c + Vector2(-10, -12), c + Vector2(2, -18), c + Vector2(4, -8), c + Vector2(-6, -5)], Color.html("#a2a7b5"))


func wall_block(c: Vector2, x: int, y: int) -> void:
	var gate := false
	for g in [Vector2i(19, 16), Vector2i(26, 20)]:
		if absi(g.x - x) + absi(g.y - y) == 1:
			gate = true
	var h := 30.0 if gate else 18.0
	var hw := TW / 2.0
	var hh := TH / 2.0
	poly([c + Vector2(-hw, 0), c + Vector2(0, hh), c + Vector2(0, hh - h), c + Vector2(-hw, -h)], Color.html("#8f8a82"))
	poly([c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(0, hh - h), c + Vector2(hw, -h)], Color.html("#77726b"))
	poly(diamond(c + Vector2(0, -h), hw, hh), Color.html("#b5afa5"))
	if gate:
		draw_rect(Rect2(c.x - 2, c.y - h - 16, 2, 16), Color.html("#c0392b"))
		poly([c + Vector2(0, -h - 16), c + Vector2(11, -h - 12), c + Vector2(0, -h - 8)], Color.html("#e9c46a"))


func house(h: Dictionary) -> void:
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
	ell((a + c) / 2.0 + Vector2(0, 6), 66, 22, Color(0, 0, 0, 0.22))
	poly([d, c, c + up, d + up], wall.darkened(0.12))
	poly([b, c, c + up, b + up], wall.darkened(0.25))
	# door and windows on the front-left face
	var door_base := d.lerp(c, 0.5)
	poly([door_base + Vector2(-7, -3), door_base + Vector2(7, 3), door_base + Vector2(7, -19), door_base + Vector2(-7, -25)], Color.html(h.door))
	for f in [0.2, 0.8]:
		var wp := d.lerp(c, f) + Vector2(0, -20)
		poly([wp + Vector2(-5, -2), wp + Vector2(5, 3), wp + Vector2(5, -7), wp + Vector2(-5, -12)], Color.html("#ffe9a8"))
	# roof: ridge runs along the x axis
	var ridge_up := Vector2(0, -wh - 26)
	var r1 := iso(x, y + 1) + ridge_up
	var r2 := iso(x + 2, y + 1) + ridge_up
	var roof := Color.html(h.roof)
	poly([a + up, b + up, r2, r1], roof.darkened(0.15))
	poly([d + up + Vector2(0, 3), c + up + Vector2(0, 3), r2, r1], roof)
	poly([b + up, c + up + Vector2(0, 3), r2], roof.darkened(0.3))


func shrine(c: Vector2) -> void:
	ell(c + Vector2(0, 2), 18, 7, Color(0, 0, 0, 0.25))
	poly([c + Vector2(-9, 0), c + Vector2(9, 0), c + Vector2(7, -20), c + Vector2(-7, -20)], Color.html("#9aa3b8"))
	var bob := sin(t * 2.0) * 3.0
	var glow := 0.25 + 0.15 * sin(t * 3.0)
	ell(c + Vector2(0, -38 + bob), 16, 16, Color(0.45, 1.0, 0.85, glow))
	poly([c + Vector2(0, -56 + bob), c + Vector2(8, -38 + bob), c + Vector2(0, -24 + bob), c + Vector2(-8, -38 + bob)], Color.html("#6ff2d0"))
	poly([c + Vector2(0, -56 + bob), c + Vector2(8, -38 + bob), c + Vector2(0, -38 + bob)], Color.html("#c9fff1"))


func well(c: Vector2) -> void:
	ell(c + Vector2(0, 2), 16, 7, Color(0, 0, 0, 0.25))
	ell(c + Vector2(0, -6), 14, 7, Color.html("#8f8a82"))
	ell(c + Vector2(0, -7), 10, 5, Color.html("#2c5d8a"))
	draw_rect(Rect2(c.x - 13, c.y - 30, 3, 24), Color.html("#6b4a2f"))
	draw_rect(Rect2(c.x + 10, c.y - 30, 3, 24), Color.html("#6b4a2f"))
	poly([c + Vector2(-17, -28), c + Vector2(0, -40), c + Vector2(17, -28)], Color.html("#a8452f"))


func chest(c: Vector2, locked: bool) -> void:
	ell(c, 13, 5, Color(0, 0, 0, 0.25))
	var w := 11.0
	var h := 10.0
	var side := Color.html("#45506a") if locked else Color.html("#7a4f2a")
	var front := Color.html("#38415a") if locked else Color.html("#663f20")
	var top := Color.html("#5d6b80") if locked else Color.html("#9a6a3a")
	poly([c + Vector2(-w, -3), c + Vector2(0, 2), c + Vector2(0, -h + 2), c + Vector2(-w, -h - 3)], side)
	poly([c + Vector2(w, -3), c + Vector2(0, 2), c + Vector2(0, -h + 2), c + Vector2(w, -h - 3)], front)
	poly([c + Vector2(-w, -h - 3), c + Vector2(0, -h + 2), c + Vector2(w, -h - 3), c + Vector2(0, -h - 8)], top)
	if locked:
		draw_rect(Rect2(c.x - 2.5, c.y - h + 3, 5, 5), Color.html("#ffd166"))


func gem(c: Vector2) -> void:
	var b := sin(t * 3.0 + c.x) * 2.0
	poly([c + Vector2(0, -20 + b), c + Vector2(6, -12 + b), c + Vector2(0, -4 + b), c + Vector2(-6, -12 + b)], Color.html("#ffd166"))


func person(c: Vector2, pal: Dictionary, moving: bool) -> void:
	var bob := absf(sin(t * 12.0)) * 2.0 if moving else 0.0
	var p := c + Vector2(0, -bob)
	ell(c + Vector2(0, 1), 10, 4, Color(0, 0, 0, 0.28))
	draw_rect(Rect2(p.x - 5, p.y - 10, 4, 10), Color.html(pal.get("pants", "#2b2d42")))
	draw_rect(Rect2(p.x + 1, p.y - 10, 4, 10), Color.html(pal.get("pants", "#2b2d42")))
	poly([p + Vector2(-7, -10), p + Vector2(7, -10), p + Vector2(6, -24), p + Vector2(-6, -24)], Color.html(pal.get("shirt", "#b8342a")))
	draw_rect(Rect2(p.x - 7, p.y - 13, 14, 2), Color.html(pal.get("trim", "#e9c46a")))
	draw_circle(p + Vector2(0, -30), 6.5, Color.html(pal.get("skin", "#f1c27d")))
	ell(p + Vector2(0, -34), 7, 4, Color.html(pal.get("hair", "#4a2f20")))
	if pal.has("hat"):
		poly([p + Vector2(-8, -34), p + Vector2(0, -48), p + Vector2(8, -34)], Color.html(pal.hat))
	if pal.has("beard"):
		ell(p + Vector2(0, -25), 5, 3, Color.html(pal.beard))


func _draw() -> void:
	var cam_center := player_screen_pos()
	var half := get_viewport_rect().size / get_viewport().get_canvas_transform().get_scale() / 2.0 + Vector2(TW, 2 * TH)
	var ents: Array = []  # [depth, callable]
	for s in Data.map_w + Data.map_h - 1:
		for x in range(maxi(0, s - Data.map_h + 1), mini(s, Data.map_w - 1) + 1):
			var y := s - x
			var c := iso(x, y)
			if absf(c.x - cam_center.x) > half.x or absf(c.y - cam_center.y) > half.y + 60:
				continue
			var tl := Data.tile(x, y)
			ground(x, y, tl)
			match tl:
				D.T.TREE:
					ents.append([s, tree.bind(c, x, y)])
				D.T.ROCK:
					ents.append([s, rock.bind(c)])
				D.T.WALL:
					ents.append([s, wall_block.bind(c, x, y)])
				D.T.SHRINE:
					ents.append([s, shrine.bind(c)])
				D.T.WELL:
					ents.append([s + 0.3, well.bind(c)])
				D.T.TALL:
					ents.append([s + 0.6, blades.bind(c, x, y)])
	for h in Data.world.houses:
		ents.append([float(h.x) + float(h.y) + 2.5, house.bind(h)])
	for b in Data.world.boxes:
		ents.append([float(b.x) + float(b.y) + 0.3, chest.bind(iso(b.x, b.y), bool(b.lock))])
	for g in Data.world.gems:
		ents.append([float(g.x) + float(g.y) + 0.3, gem.bind(iso(g.x, g.y))])
	for n in Data.world.npcs:
		if int(n.x) >= 0:
			ents.append([float(n.x) + float(n.y) + 0.5, person.bind(iso(n.x, n.y), n.pal, false)])
	var pf := player_tile_f()
	ents.append([pf.x + pf.y + 0.5, person.bind(iso(pf.x, pf.y), HERO_PAL, prog < 1.0)])
	ents.sort_custom(func(a, b): return a[0] < b[0])
	for e in ents:
		e[1].call()
