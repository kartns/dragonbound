extends Node2D
## Day and night (owner: "day and night circles and shadows on every thing, the shadows depend on
## the sun position"). world.gd makes one in every area, just under the Y-sorted props, and calls
## attach() once everything is built.
##
## - The clock: Game.state.time, minutes since midnight, runs while the map shows: 15 real minutes
##   of day and 15 of night (owner's choice; DAY_RATE game minutes a second by day, NIGHT_RATE at
##   night). Settings can jump to a time of day.
## - The light: a CanvasModulate tints the whole map (TINTS: moonlit blue at night, pink at dawn,
##   warm after sunrise, white by day, golden, then red at sunset). Rooms stay as they are. The
##   interface and battles are on their own canvas layers and are not tinted.
## - Shadows: every baked picture outdoors (trees, houses, the castle, the town wall, props, rocks,
##   mountains) and the people cast a shadow on the ground: the picture's silhouette
##   (shaders/sun_shadow.gdshader) laid flat away from the sun, long in the morning and evening,
##   short at noon, turning with the sun from one side to the other; the moon casts faint ones at
##   night. The still ones are redrawn only when the sun has moved a little (REDRAW), the people's
##   every frame. Their colour (Pal.SHADOW) and strength follow the sun (the shader's `tint`). (A CanvasGroup, which would
##   keep overlapping shadows from getting darker, drew nothing in the Compatibility renderer.)
##   The pictures' own soft contact shadows stay.
## - Lamplight at night: lamp posts, house doors, the castle gate, the forge, the shrines' campfires
##   and the fallen star glow on `over`, a canvas layer above the map that the tint does not darken
##   (it also holds the speech bubbles, so they stay readable), and a faint light round the hero.

const Pal := preload("res://scripts/palette.gd")
const D := preload("res://scripts/data.gd")
const SHADOW_SHADER := preload("res://shaders/sun_shadow.gdshader")

const DAY_RATE := 840.0 / 900.0  # game minutes a real second by day (06:00 - 20:00 takes 15 minutes)
const NIGHT_RATE := 600.0 / 900.0  # at night (20:00 - 06:00 takes 15 minutes)
const SUNRISE := 5.5  # hours: the sun's path
const SUNSET := 19.5
const MOONRISE := 20.0
const MOONSET := 5.0
const SUN_STRENGTH := 0.36  # the shadows' opacity with the sun high
const MOON_STRENGTH := 0.14
const MAX_LEN := 1.6  # the longest shadow, times the picture's height
const SUN_HIGH := 48.0  # degrees: the sun's height at noon (lower than real, so noon shadows still show)
const MOON_HIGH := 40.0
const MIN_HEIGHT := 18.0  # pictures shorter than this (px) cast no shadow (flowers, pebbles)
# The tint through the day: [hour, colour]; blended between neighbours.
const TINTS := [
	[0.0, Pal.NIGHT], [4.6, Pal.NIGHT], [5.5, Pal.DAWN], [6.5, Pal.MORNING_SUN], [8.0, Color.WHITE],
	[17.0, Color.WHITE], [18.4, Pal.GOLDEN], [19.4, Pal.SUNSET], [20.3, Pal.DUSK], [21.2, Pal.NIGHT],
	[24.0, Pal.NIGHT],
]
# How much the lamps show: [hour, 0..1].
const LAMPS_ON := [[0.0, 1.0], [5.0, 1.0], [6.6, 0.0], [18.6, 0.0], [20.4, 1.0], [24.0, 1.0]]
const NO_SHADOW := ["Vine", "FlowerBox", "Stairs"]  # pictures that lie on a wall or are the ground

var w  # world.gd
var outdoor := false
var group: Node2D  # all the shadows
var stat: Node2D  # the shadows of everything that stands still (drawn once)
var dyn: Node2D  # the people's shadows (redrawn every frame)
var mat := ShaderMaterial.new()
var cm := CanvasModulate.new()
var over := CanvasLayer.new()  # above the tinted map, under the interface
var glow: Node2D  # the lamps
var hero_glow: Node2D
var casters: Array = []  # [texture, top part of the picture (Rect2), uv bottom (0..1), height px]
var lights: Array = []  # [point, radius, colour, core radius]
var glow_tex: GradientTexture2D
var sun := Vector2.ZERO  # the shadows' ground offset per px of height
var drawn_sun := Vector2(99, 99)  # the sun the still shadows were last drawn for
const DROP := 0.12
const REDRAW := 0.004  # redraw the still shadows when the sun has moved this much


func _init() -> void:
	add_child(cm)
	mat.shader = SHADOW_SHADER
	group = Node2D.new()
	add_child(group)
	stat = Node2D.new()
	stat.material = mat
	stat.draw.connect(_draw_static)
	group.add_child(stat)
	dyn = Node2D.new()
	dyn.material = mat
	dyn.draw.connect(_draw_people)
	group.add_child(dyn)
	over.layer = 1
	over.follow_viewport_enabled = true
	add_child(over)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow = Node2D.new()
	glow.material = add
	glow.draw.connect(_draw_lights)
	over.add_child(glow)
	hero_glow = Node2D.new()
	hero_glow.material = add
	hero_glow.draw.connect(_draw_hero_light)
	over.add_child(hero_glow)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.35))
	glow_tex = GradientTexture2D.new()
	glow_tex.gradient = g
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.5)
	glow_tex.fill_to = Vector2(1.0, 0.5)
	glow_tex.width = 64
	glow_tex.height = 64


## Called by world.gd once the area's layers are built: gathers the pictures that cast shadows and
## the lights.
func attach() -> void:
	outdoor = Data.area == D.OUTDOOR
	casters.clear()
	lights.clear()
	group.visible = outdoor
	if outdoor:
		var foot_of := {}  # texture -> its foot line as a share of its height
		for n in Data.nature():
			var e: Dictionary = Data.nature()[n]
			if not e.has("iso") or e.iso.get("tex") == null:
				continue
			var skip := false
			for s in NO_SHADOW:
				if s in n:
					skip = true
			if not skip:
				foot_of[e.iso.tex] = float(e.iso.ay) / float(e.iso.h)
		for key in w.sprite_paint:
			for sp in w.sprite_paint[key]:
				if foot_of.has(sp[0]):
					_cast(sp[0], sp[1], sp[1].position.y + sp[1].size.y * foot_of[sp[0]])
		for wp in w.wall_pics:
			if foot_of.has(wp[1]):
				_cast(wp[1], wp[2], wp[2].position.y + wp[2].size.y * foot_of[wp[1]])
		for sp in w.shadow_pics:  # houses, the castle, the well ... ([texture, rect, foot y])
			_cast(sp[0], sp[1], sp[2])
		_gather_lights()
	drawn_sun = Vector2(99, 99)  # the still shadows are drawn by update_light
	stat.queue_redraw()
	glow.queue_redraw()
	update_light()


func _cast(tex: Texture2D, r: Rect2, foot_y: float) -> void:
	var h := foot_y - r.position.y
	if h < MIN_HEIGHT or r.size.y <= 0.0:
		return
	var frac := clampf(h / r.size.y, 0.0, 1.0)
	casters.append([tex, Rect2(r.position, Vector2(r.size.x, r.size.y * frac)), frac, h])


func _draw_static() -> void:
	for c in casters:
		_shadow(stat, c[0], c[1], c[2], c[3])


## One picture's shadow: the picture from its top down to its foot line, laid on the ground: the top
## edge, `h` px above the foot, is brought down to the foot line and pushed along the sun's vector
## (and a little toward the viewer, DROP, so a high sun still leaves a pool under a tree).
func _shadow(ci: CanvasItem, tex: Texture2D, r: Rect2, v1: float, h: float) -> void:
	var off := Vector2(0, h) + h * sun + Vector2(0, h * DROP)
	ci.draw_primitive(
		PackedVector2Array([r.position + off, Vector2(r.end.x, r.position.y) + off, r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]),
		PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, v1), Vector2(0, v1)]), tex)


func _draw_people() -> void:
	if not outdoor:
		return
	var hp: Array = w.hero_picture()
	if not hp.is_empty():
		_person(hp[0], hp[1], hp[2])
	var pf: Vector2 = w.player_tile_f()
	for pair in w.npc_layers:
		var n: Dictionary = pair[1]
		var s: Dictionary = w.npcs.get(n.id, {})
		if s.is_empty() or n.has("beast"):
			continue
		var p: Vector2 = w._npc_tile_f(s)
		if absf(p.x - pf.x) + absf(p.y - pf.y) > 24.0:
			continue
		var pic: Array = w._npc_picture(n.id, s.facing, s)
		if not pic.is_empty():
			_person(pic[0], pic[1], w.iso(p.x, p.y).y)


func _person(tex: Texture2D, r: Rect2, foot_y: float) -> void:
	var h := foot_y - r.position.y
	if h <= 0.0 or r.size.y <= 0.0:
		return
	var frac := clampf(h / r.size.y, 0.0, 1.0)
	_shadow(dyn, tex, Rect2(r.position, Vector2(r.size.x, r.size.y * frac)), frac, h)


func _gather_lights() -> void:
	for p in Data.world.get("town_props", []):
		if not "LanternPost" in String(p.p):
			continue
		var name := "%s@%d" % [p.p, int(p.get("turn", 0))]
		if not Data.nature().has(name):
			continue
		var e: Dictionary = Data.nature()[name].iso
		var sc: float = float(e.scale) * float(p.get("k", 1.0))
		var foot: Vector2 = w.iso(float(p.x) + float(p.get("dx", 0.0)), float(p.y) + float(p.get("dy", 0.0)))
		var r := Rect2(foot - Vector2(e.ax, e.ay) * sc, Vector2(e.w, e.h) * sc)
		var head := Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.16)
		lights.append([head, 18.0, Pal.LAMPLIGHT, 5.0])  # the lantern
		lights.append([Vector2(head.x, foot.y), 62.0, Pal.LAMPLIGHT, 0.0])  # its pool of light below
	for h in Data.world.houses:
		var dt: Vector2i = w.door_tile(h)
		var base: Vector2 = w.iso(dt.x, dt.y + 0.5)
		var forge := String(h.get("icon", "")) == "hammer"
		lights.append([base + Vector2(0, -10), 34.0 if not forge else 58.0, Pal.FIRELIGHT if forge else Pal.LAMPLIGHT, 0.0])
	if Data.world.has("castle"):
		var cs: Dictionary = Data.world.castle
		var gx := float(cs.x) + float(cs.w - 1) / 2.0
		var gy := float(cs.y) + float(cs.d) - 0.4
		lights.append([w.iso(gx, gy) + Vector2(0, -16), 56.0, Pal.LAMPLIGHT, 0.0])
	for cf in w.campfires:
		lights.append([cf[1], 70.0, Pal.FIRELIGHT, 0.0])
	if Data.world.has("meteor") and w.star_down():
		add_meteor_light()


## The fallen star glows at night (from the moment it lands, world.gd _update_star).
func add_meteor_light() -> void:
	var mt: Dictionary = Data.world.meteor
	lights.append([w.iso(float(mt.x), float(mt.y)) + Vector2(0, -6), 50.0, Pal.FIRELIGHT, 0.0])
	if glow:
		glow.queue_redraw()


func _draw_lights() -> void:
	for l in lights:
		var p: Vector2 = l[0]
		var r: float = l[1]
		var c: Color = l[2]
		glow.draw_texture_rect(glow_tex, Rect2(p - Vector2(r, r * 0.55), Vector2(r * 2.0, r * 1.1)), false, Color(c, 0.55))
		if l[3] > 0.0:
			var k: float = l[3]
			glow.draw_texture_rect(glow_tex, Rect2(p - Vector2(k, k) * 2.0, Vector2(k, k) * 4.0), false, Color(c.lightened(0.4), 0.9))


func _draw_hero_light() -> void:
	if not outdoor or not Game.state.has("hero"):
		return
	var p: Vector2 = w.player_screen_pos() + Vector2(0, -12)
	hero_glow.draw_texture_rect(glow_tex, Rect2(p - Vector2(70, 46), Vector2(140, 92)), false, Color(Pal.LAMPLIGHT, 0.22))


func _process(delta: float) -> void:
	if not w or not Game.state.has("hero"):
		return
	if w.visible:  # the clock stops in battles
		var hr := hour()
		var rate := DAY_RATE if hr >= 6.0 and hr < 20.0 else NIGHT_RATE
		Game.state.time = fposmod(float(Game.state.get("time", Game.MORNING)) + delta * rate, 1440.0)
	over.visible = w.visible
	update_light()
	if outdoor and w.visible:
		dyn.queue_redraw()
		hero_glow.queue_redraw()


static func hour() -> float:
	return float(Game.state.get("time", Game.MORNING)) / 60.0


## The time as "14:05".
static func clock_text() -> String:
	var m := int(Game.state.get("time", Game.MORNING))
	return "%02d:%02d" % [m / 60, m % 60]


## Jumps the clock (Settings).
static func set_hour(h: float) -> void:
	Game.state.time = fposmod(h * 60.0, 1440.0)


static func _curve(keys: Array, hr: float) -> Variant:
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if hr >= a[0] and hr <= b[0]:
			var f := smoothstep(0.0, 1.0, (hr - a[0]) / maxf(b[0] - a[0], 0.001))
			if a[1] is Color:
				return (a[1] as Color).lerp(b[1], f)
			return lerpf(a[1], b[1], f)
	return keys[0][1]


## The tint, the lamps and the shadows for the time of day.
func update_light() -> void:
	var hr := hour()
	if not outdoor:
		cm.color = Color.WHITE
		glow.visible = false
		hero_glow.visible = false
		return
	cm.color = _curve(TINTS, hr)
	var lamps: float = _curve(LAMPS_ON, hr)
	glow.visible = lamps > 0.01
	hero_glow.visible = glow.visible
	glow.modulate.a = lamps
	hero_glow.modulate.a = lamps
	# the sun crosses the sky from one side to the other; its shadows point away from it,
	# toward the viewer (the sun stands behind the map), long when it is low
	sun = Vector2.ZERO
	var strength := 0.0
	if hr > SUNRISE and hr < SUNSET:
		var f := (hr - SUNRISE) / (SUNSET - SUNRISE)
		var elev := sin(PI * f)
		sun = _shadow_dir(lerpf(deg_to_rad(12.0), deg_to_rad(168.0), f), elev * deg_to_rad(SUN_HIGH))
		strength = SUN_STRENGTH * smoothstep(0.0, 0.3, elev)
	else:
		var mh := hr if hr >= MOONRISE else hr + 24.0
		var f := (mh - MOONRISE) / (MOONSET + 24.0 - MOONRISE)
		if f >= 0.0 and f <= 1.0:
			var elev := sin(PI * f)
			sun = _shadow_dir(lerpf(deg_to_rad(30.0), deg_to_rad(150.0), f), elev * deg_to_rad(MOON_HIGH))
			strength = MOON_STRENGTH * smoothstep(0.0, 0.3, elev)
	group.visible = strength > 0.005
	if group.visible and sun.distance_to(drawn_sun) > REDRAW:
		drawn_sun = sun
		stat.queue_redraw()
	mat.set_shader_parameter("tint", Color(Pal.SHADOW, strength))  # (a modulate's alpha did not reach the shader's output)


## The ground offset per pixel of height for a light at `azimuth` (0: shadows to the right of the
## screen, PI / 2 straight down) and `elevation` above the horizon.
static func _shadow_dir(azimuth: float, elevation: float) -> Vector2:
	var length := minf(1.0 / tan(maxf(elevation, 0.05)), MAX_LEN)
	return Vector2(cos(azimuth), 0.5 * sin(azimuth)) * length
