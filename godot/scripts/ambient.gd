extends Node2D
## Ambient life on the island (owner: "birds flying off when you run past, butterflies, smoke from
## chimneys, leaves blowing, ripples where you step in water"). Outdoors only; world.gd makes one
## and calls attach() once its Y-sorted props exist, tick() every frame and on_step() when the hero
## arrives on a tile.
##
## - Sparrows (tools/nature_bake/ambient_build.py, baked "ambient/AmbientBird_<pose>@<turn>") sit
##   in small flocks on open ground, peck and hop; when the hero runs past (or walks right up to
##   them) they take off away from him, and come back a while later when he is far away.
## - Butterflies ("ambient/AmbientButterfly_<A|B|C>@<turn>", white wings tinted per butterfly)
##   flutter around the flower patches and keep a little away from the hero.
## - Smoke rises from the forge's chimney and thin wisps from the shrines' campfires, drifting
##   with the wind; leaves blow off the trees near the hero, with a gust now and then.
## - Rings spread on the water: where the hero walks along the shore or on the jetty, at the
##   waterfall's foot, and now and then where a fish comes up.
## This node itself is a flat layer just above the lake (the rings); `top` (over everything) holds
## the smoke, the leaves and the flying birds; each sitting bird and each butterfly is its own small
## layer in the Y-sort, so trees and houses hide them properly.
## Only things within NEAR tiles of the hero are moved and drawn.

const Pal := preload("res://scripts/palette.gd")
const D := preload("res://scripts/data.gd")

const NEAR := 16.0  # tiles from the hero within which things move and are drawn
const FLOCKS := 9  # sparrow flocks on the island
const FLOCK_GAP := 7  # tiles at least between two flocks
const SCARE_RUN := 3.2  # tiles: a running hero scares the birds from this far
const SCARE_WALK := 1.6  # walking, only when he comes this close
const FLY_SPEED := 4.0  # tiles per second, flying away
const CLIMB := 60.0  # pixels per second, flying away
const RETURN_AFTER := Vector2(25.0, 50.0)  # seconds before a flock comes back (if the hero is far)
const BUTTERFLIES := 16
const WIND := Vector2(22.0, 3.0)  # pixels per second: the breeze the smoke and leaves drift with
const CHIMNEYS := {"Forge": [Vector2(47, -112)]}  # per house design: each chimney's top in map pixels from the house picture's foot (measured on the baked picture)
const TINTS := [Pal.GOLD, Pal.MANA_SOFT, Pal.TEXT, Pal.BLOSSOM, Color(1.0, 0.62, 0.3)]  # the butterflies' wings

var w  # the world (world.gd)
var top: Node2D
var rng := RandomNumberGenerator.new()
var birds: Array = []  # {home, pos, z, state, timer, turn, pose, node, delay, from, flock}
var flies: Array = []  # {home, ph, tint, flee, pos, z, turn, frame, node}
var puffs: Array = []  # {p, v, age, life, size}
var leaves: Array = []  # {p, ground, v, age, ph, col, rest}
var rings: Array = []  # {p, age, life, r}
var smokers: Array = []  # [screen point, seconds between puffs, size, timer]
var trees: Array = []  # Vector2i of the trees inside the island
var water: Array = []  # Vector2i of the water tiles
var falls_foot := Vector2.INF
var hero := Vector2.ZERO  # the hero's tile, fractional
var leaf_timer := 0.0
var gust_timer := 10.0
var gust := 0.0  # 0..1 while a gust blows
var fish_timer := 3.0
var falls_timer := 0.0
var has_bird := false
var has_fly := false


func attach() -> void:
	rng.seed = 7
	has_bird = Data.nature().has("ambient/AmbientBird_perch@0")
	has_fly = Data.nature().has("ambient/AmbientButterfly_A@0")
	top = Node2D.new()
	top.z_index = 9  # over everything on the map, under the speech bubbles
	top.draw.connect(_draw_top)
	w.add_child(top)
	_find_tiles()
	if has_bird:
		_place_birds()
	if has_fly:
		_place_butterflies()
	_find_smokers()


# ---------- setting out ----------

func _find_tiles() -> void:
	for y in Data.map_h:
		for x in Data.map_w:
			var tl := Data.tile(x, y)
			if tl == D.T.TREE and x > 0 and y > 0 and x < Data.map_w - 1 and y < Data.map_h - 1:
				trees.append(Vector2i(x, y))
			elif tl == D.T.WATER:
				water.append(Vector2i(x, y))
	var falls: Dictionary = Data.world.get("waterfall", {})
	if not falls.is_empty():
		falls_foot = w.iso(float(falls.x), float(falls.y) + 0.7)


## Open ground a bird can sit on: grass or a town square, nothing on it, nobody's spot.
func _open(t: Vector2i) -> bool:
	var tl := Data.tile(t.x, t.y)
	if not (tl == D.T.GRASS or tl == D.T.TOWN):
		return false
	return w.walkable(t.x, t.y) and not w.things.has(t) and not w.decor_solid.has(t)


func _place_birds() -> void:
	var spots: Array = []
	for y in range(1, Data.map_h - 1):
		for x in range(1, Data.map_w - 1):
			var t := Vector2i(x, y)
			if _open(t) and _open(t + Vector2i(1, 0)) and _open(t + Vector2i(0, 1)):
				spots.append([w._hash01(x, y, 700), t])
	spots.sort_custom(func(a, b): return a[0] < b[0])
	var homes: Array = []
	for s in spots:
		var t: Vector2i = s[1]
		if homes.size() >= FLOCKS:
			break
		if homes.any(func(h): return absi(h.x - t.x) + absi(h.y - t.y) < FLOCK_GAP):
			continue
		homes.append(t)
	for fi in homes.size():
		var c: Vector2 = Vector2(homes[fi]) + Vector2(0.5, 0.5)
		for i in 3 + int(w._hash01(int(c.x), int(c.y), 701) * 3.0):
			var home := c + Vector2(rng.randf_range(-0.55, 0.55), rng.randf_range(-0.55, 0.55))
			var b := {"home": home, "pos": home, "z": 0.0, "state": "sit", "timer": rng.randf_range(0.2, 2.0),
				"turn": [0, 90, 180, 270][rng.randi() % 4], "pose": "perch", "delay": 0.0, "vel": Vector2.ZERO,
				"from": home, "flock": fi, "hop": 0.0}
			b.node = _ysorted(_draw_bird.bind(b))
			birds.append(b)


func _place_butterflies() -> void:
	var spots: Array = []
	for t in w.decor:
		if Data.tile(t.x, t.y) != D.T.GRASS:
			continue
		for d in w.decor[t]:
			if d.size() > 3 and d[3] == "flower":
				spots.append([w._hash01(t.x, t.y, 710), t])
				break
	spots.sort_custom(func(a, b): return a[0] < b[0])
	var homes: Array = []
	for s in spots:
		var t: Vector2i = s[1]
		if homes.size() >= BUTTERFLIES:
			break
		if homes.any(func(h): return absi(h.x - t.x) + absi(h.y - t.y) < 4):
			continue
		homes.append(t)
	for i in homes.size():
		var f := {"home": Vector2(homes[i]), "ph": rng.randf() * TAU, "tint": TINTS[i % TINTS.size()],
			"flee": Vector2.ZERO, "pos": Vector2(homes[i]), "z": 14.0, "turn": 0, "frame": "A"}
		f.node = _ysorted(_draw_fly.bind(f))
		flies.append(f)


func _find_smokers() -> void:
	for h in Data.world.houses:
		var design := String(h.get("model", "")).get_file().get_slice("_", 0)
		for c in CHIMNEYS.get(design, []):
			var hw := float(h.get("w", 2))
			var p: Vector2 = w.iso(float(h.x) + (hw - 1.0) / 2.0, float(h.y) + 0.5) + c
			smokers.append([p, 0.32, 1.0, 0.0])
	for cf in w.campfires:
		if cf.size() == 3:  # a shrine's campfire (a room's hearth has a fourth value)
			smokers.append([cf[1] + Vector2(0, -30), 0.55, 0.55, 0.0])


## A small layer of its own in the Y-sort, drawn by `paint` (with its position taken back off).
func _ysorted(paint: Callable) -> Node2D:
	var n := Node2D.new()
	n.draw.connect(func(): paint.call(n))
	n.visible = false
	w.props.add_child(n)
	return n


# ---------- every frame ----------

func tick(delta: float) -> void:
	hero = w.player_tile_f()
	_tick_birds(delta)
	_tick_flies(delta)
	_tick_smoke(delta)
	_tick_leaves(delta)
	_tick_rings(delta)
	top.queue_redraw()
	queue_redraw()


func _near(p: Vector2) -> bool:
	return p.distance_squared_to(hero) < NEAR * NEAR


func on_step(t: Vector2i) -> void:
	if w.jetty.has(t):  # the planks sit on the water: rings round the posts
		for s in [-1, 1]:
			_ring(w.iso(float(t.x) + s * 0.3, float(t.y) - s * 0.3) + Vector2(0, 6), 12.0)
		return
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = t + d
		if Data.tile(n.x, n.y) == D.T.WATER and not w.jetty.has(n):
			_ring(w.iso(float(t.x) + d.x * 0.62, float(t.y) + d.y * 0.62), 13.0)


# ---------- sparrows ----------

func _tick_birds(delta: float) -> void:
	var moving: bool = w.prog < 1.0
	var scare := SCARE_RUN if (w.running and moving) else SCARE_WALK
	var scared_flocks := {}
	for b in birds:
		if b.state == "sit" and _near(b.pos) and b.pos.distance_to(hero) < scare:
			scared_flocks[b.flock] = true
	for b in birds:
		b.timer -= delta
		match b.state:
			"sit":
				if scared_flocks.has(b.flock):  # the whole flock goes, one after another
					b.state = "startle"
					b.timer = rng.randf_range(0.0, 0.25)
					continue
				if b.hop > 0.0:
					b.hop = maxf(0.0, b.hop - delta * 4.0)
					b.pos = b.from.lerp(b.home, 1.0 - b.hop)
					b.z = sin(b.hop * PI) * 4.0
				if b.timer <= 0.0:
					var r := rng.randf()
					if b.pose == "peck":
						b.pose = "perch"
						b.timer = rng.randf_range(0.6, 2.2)
					elif r < 0.5:
						b.pose = "peck"
						b.timer = rng.randf_range(0.15, 0.35)
					elif r < 0.75:  # a little hop to a new spot nearby
						b.from = b.pos
						var c: Vector2 = b.home + Vector2(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.25, 0.25))
						var step: Vector2 = c - b.from
						b.home = c
						b.hop = 1.0
						b.turn = _turn_of(step)
						b.timer = rng.randf_range(0.5, 1.6)
					else:
						b.turn = [0, 90, 180, 270][rng.randi() % 4]
						b.timer = rng.randf_range(0.5, 1.5)
			"startle":
				if b.timer <= 0.0:
					var away: Vector2 = (b.pos - hero).normalized()
					if away == Vector2.ZERO:
						away = Vector2(1, -1).normalized()
					b.vel = away.rotated(rng.randf_range(-0.6, 0.6)) * FLY_SPEED * rng.randf_range(0.85, 1.15)
					b.turn = _turn_of(b.vel)
					b.state = "fly"
					b.timer = 3.0
					b.from = b.home
			"fly":
				b.pos += b.vel * delta
				b.z += CLIMB * delta * (1.0 + (3.0 - b.timer) * 0.5)
				if b.timer <= 0.0:
					b.state = "gone"
					b.timer = rng.randf_range(RETURN_AFTER.x, RETURN_AFTER.y)
			"gone":
				if b.timer <= 0.0 and b.from.distance_to(hero) > 7.0:
					b.state = "land"  # back in from where it flew off, gliding down
					b.timer = 1.8
					b.home = b.from
					var dir: Vector2 = b.vel.normalized()
					b.pos = b.home + dir * 3.5
					b.vel = -dir * 3.5 / 1.8
					b.turn = _turn_of(b.vel)
				elif b.timer <= 0.0:
					b.timer = 5.0
			"land":
				var k: float = clampf(1.0 - b.timer / 1.8, 0.0, 1.0)
				b.pos += b.vel * delta
				b.z = 90.0 * pow(1.0 - k, 2.0)
				if b.timer <= 0.0:
					b.pos = b.home
					b.z = 0.0
					b.state = "sit"
					b.pose = "perch"
					b.timer = rng.randf_range(0.5, 2.0)
		var sitting: bool = b.state == "sit" or b.state == "startle"
		b.node.visible = sitting and _near(b.pos)
		if b.node.visible:
			b.node.position = w._depth_pos(b.pos.x + b.pos.y + 0.45)
			b.node.queue_redraw()


## The picture turn that faces along `v` (tile units): turn 0 faces +y, 90 +x, 180 -y, 270 -x.
func _turn_of(v: Vector2) -> int:
	if absf(v.x) > absf(v.y):
		return 90 if v.x > 0 else 270
	return 0 if v.y > 0 else 180


func _bird_pic(b: Dictionary, pose: String) -> Array:
	var name := "ambient/AmbientBird_%s@%d" % [pose, b.turn]
	return w._flat(name, w.iso(b.pos.x, b.pos.y) - Vector2(0, b.z), 1.0)


func _draw_bird(n: Node2D, b: Dictionary) -> void:
	var g: Vector2 = w.iso(b.pos.x, b.pos.y)
	n.draw_set_transform(-n.position + g, 0.0, Vector2(1, 0.45))
	n.draw_circle(Vector2.ZERO, 3.6, Color(0, 0, 0, 0.22))
	n.draw_set_transform(-n.position)
	var pic := _bird_pic(b, b.pose)
	n.draw_texture_rect(pic[0], pic[1], false)


## The wing beat while flying: up, level, down, level.
func _wing(ph: float, speed := 14.0) -> String:
	return ["flyA", "flyB", "flyC", "flyB"][int(w.t * speed + ph) % 4]


# ---------- butterflies ----------

func _tick_flies(delta: float) -> void:
	for f in flies:
		var on := _near(f.home)
		f.node.visible = on
		if not on:
			continue
		var t: float = w.t
		var ph: float = f.ph
		var wander := Vector2(sin(t * 0.37 + ph) * 1.1 + sin(t * 0.91 + ph * 2.0) * 0.35, cos(t * 0.29 + ph) * 0.9 + sin(t * 0.77 + ph) * 0.3)
		var d: float = (f.home + wander + f.flee).distance_to(hero)
		var push := Vector2.ZERO
		if d < 1.6:  # keep a little away from the hero
			push = ((f.home + wander + f.flee) - hero).normalized() * (1.6 - d) * 3.0
		f.flee = (f.flee + push * delta).lerp(Vector2.ZERO, delta * 0.4)
		var p: Vector2 = f.home + wander + f.flee
		var v: Vector2 = p - f.pos
		if v.length() > 0.001:
			f.turn = _turn_of(v)
		f.pos = p
		f.z = 5.0 + sin(t * 2.1 + ph) * 3.0 + sin(t * 5.3 + ph) * 1.2
		var glide := sin(t * 0.6 + ph) > 0.85  # now and then a short glide, wings open
		f.frame = "A" if glide else ["A", "B", "C", "B"][int(t * 11.0 + ph * 3.0) % 4]
		f.node.position = w._depth_pos(f.pos.x + f.pos.y + 0.5)
		f.node.queue_redraw()


func _draw_fly(n: Node2D, f: Dictionary) -> void:
	var g: Vector2 = w.iso(f.pos.x, f.pos.y)
	n.draw_set_transform(-n.position + g, 0.0, Vector2(1, 0.45))
	n.draw_circle(Vector2.ZERO, 2.5, Color(0, 0, 0, 0.14))
	n.draw_set_transform(-n.position)
	var pic: Array = w._flat("ambient/AmbientButterfly_%s@%d" % [f.frame, f.turn], g - Vector2(0, f.z), 1.0)
	n.draw_texture_rect(pic[0], pic[1], false, f.tint)


# ---------- smoke ----------

func _tick_smoke(delta: float) -> void:
	for s in smokers:
		if hero.distance_to(_tile_of(s[0])) > NEAR + 4.0:
			continue
		s[3] -= delta
		if s[3] <= 0.0:
			s[3] = s[1] * rng.randf_range(0.7, 1.3)
			puffs.append({"p": s[0] + Vector2(rng.randf_range(-2, 2), 0), "v": Vector2(rng.randf_range(-3, 3), -rng.randf_range(16, 22)),
				"age": 0.0, "life": rng.randf_range(3.2, 4.4) * (0.8 + s[2] * 0.2), "size": s[2]})
	for p in puffs:
		p.age += delta
		p.p += (p.v + WIND * (0.3 + 0.9 * p.age / p.life) * (1.0 + gust)) * delta
	puffs = puffs.filter(func(p): return p.age < p.life)


## Roughly the tile under a screen point (for the distance check only).
func _tile_of(s: Vector2) -> Vector2:
	return Vector2(s.x / 64.0 + s.y / 32.0, s.y / 32.0 - s.x / 64.0)


# ---------- leaves ----------

func _tick_leaves(delta: float) -> void:
	gust_timer -= delta
	if gust_timer <= 0.0:
		gust_timer = rng.randf_range(9.0, 18.0)
		gust = 1.0
		for i in rng.randi_range(5, 9):
			_leaf()
	gust = maxf(0.0, gust - delta * 0.45)
	leaf_timer -= delta
	if leaf_timer <= 0.0:
		leaf_timer = rng.randf_range(0.5, 1.2)
		_leaf()
	for l in leaves:
		l.age += delta
		if l.rest > 0.0:  # lying on the ground, fading
			l.rest -= delta
			continue
		var sway := sin(l.age * 2.6 + l.ph)
		l.p += (Vector2(WIND.x * (0.8 + gust * 2.2) + sway * 14.0, l.v + absf(sway) * 6.0)) * delta
		if l.p.y >= l.ground:
			l.rest = 1.6
	leaves = leaves.filter(func(l): return l.age < 14.0 and (l.rest == -1.0 or l.rest > 0.0))


func _leaf() -> void:
	if trees.is_empty():
		return
	for i in 10:  # a tree near the hero
		var t: Vector2i = trees[rng.randi() % trees.size()]
		if Vector2(t).distance_to(hero) > 10.0:
			continue
		var base: Vector2 = w.iso(float(t.x), float(t.y))
		var cols := [Pal.LEAF, Pal.LEAF.darkened(0.2), Pal.LEAF.lightened(0.15), Pal.GOLD.darkened(0.15), Pal.DIRT]
		leaves.append({"p": base + Vector2(rng.randf_range(-28, 28), -rng.randf_range(50, 105)), "ground": base.y + rng.randf_range(4, 40),
			"v": rng.randf_range(10, 17), "age": 0.0, "ph": rng.randf() * TAU, "col": cols[rng.randi() % cols.size()] if rng.randf() < 0.85 else cols[3], "rest": -1.0})
		return


# ---------- rings on the water ----------

func _ring(p: Vector2, r: float, life := 1.4) -> void:
	rings.append({"p": p, "age": 0.0, "life": life, "r": r})


func _tick_rings(delta: float) -> void:
	fish_timer -= delta
	if fish_timer <= 0.0 and not water.is_empty():
		fish_timer = rng.randf_range(1.5, 4.0)
		for i in 6:
			var t: Vector2i = water[rng.randi() % water.size()]
			if Vector2(t).distance_to(hero) > 12.0 or w.jetty.has(t):
				continue
			if falls_foot != Vector2.INF and w.iso(float(t.x), float(t.y)).distance_to(falls_foot) < 70.0:
				continue
			var p: Vector2 = w.iso(float(t.x) + rng.randf_range(-0.3, 0.3), float(t.y) + rng.randf_range(-0.3, 0.3))
			_ring(p, 14.0, 1.8)
			_ring(p, 7.0, 1.2)
			break
	if falls_foot != Vector2.INF and _tile_of(falls_foot).distance_to(hero) < NEAR:
		falls_timer -= delta
		if falls_timer <= 0.0:
			falls_timer = rng.randf_range(0.35, 0.7)
			_ring(falls_foot + Vector2(rng.randf_range(-26, 26), rng.randf_range(0, 10)), rng.randf_range(8, 14), 1.2)
	for r in rings:
		r.age += delta
	rings = rings.filter(func(r): return r.age < r.life)


# ---------- drawing ----------

func _draw() -> void:  # the rings, flat on the water
	for r in rings:
		var k: float = r.age / r.life
		var rad: float = r.r * (0.25 + k * 0.9)
		draw_set_transform(r.p, 0.0, Vector2(1, 0.5))
		draw_arc(Vector2.ZERO, rad, 0, TAU, 24, Color(Pal.WATER_LIGHT.lightened(0.45), 0.75 * (1.0 - k)), 1.6 / (0.5 + k * 0.5))
	draw_set_transform(Vector2.ZERO)


func _draw_top() -> void:
	for p in puffs:  # smoke: a soft puff growing and fading as it rises
		var k: float = p.age / p.life
		var a: float = 0.55 * (1.0 - k) * minf(1.0, p.age * 3.0)
		var r: float = (2.5 + p.age * 2.4) * p.size
		top.draw_circle(p.p, r * 1.35, Color(Pal.SMOKE, a * 0.35))
		top.draw_circle(p.p, r, Color(Pal.SMOKE, a))
	for l in leaves:
		var a := 1.0 if l.rest < 0.0 else clampf(l.rest / 1.6, 0.0, 1.0)
		var ang: float = sin(l.age * 2.6 + l.ph) * 0.9 + l.age * 1.3 if l.rest < 0.0 else l.ph
		var sx := 1.0 if l.rest >= 0.0 else absf(cos(l.age * 3.1 + l.ph)) * 0.8 + 0.2  # it turns over as it falls
		var pts := PackedVector2Array()
		for q in [Vector2(-3.2, 0), Vector2(0, -1.5), Vector2(3.2, 0), Vector2(0, 1.5)]:
			pts.append(l.p + (q * Vector2(1, sx)).rotated(ang))
		top.draw_colored_polygon(pts, Color(l.col, a))
	for b in birds:  # birds in the air (the sitting ones are in the Y-sort)
		if (b.state == "fly" or b.state == "land") and _near(b.pos):
			var a := 1.0 if b.state == "land" else clampf(b.timer / 0.8, 0.0, 1.0)
			var pic := _bird_pic(b, _wing(b.home.x * 3.0))
			top.draw_texture_rect(pic[0], pic[1], false, Color(1, 1, 1, a))
