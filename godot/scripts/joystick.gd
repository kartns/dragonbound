extends Control
## On-screen analogue stick for phones (bottom right of the HUD), in place of the old cross pad
## (2026-12-10, owner: "add analogue instead of arrows for movement", then "is not really analog ...
## the directions are certain and the movement doesn't feel smooth"). Put a thumb on it and push the
## knob the way you want to go: `vec` is that screen direction (y down) and how far it is pushed, 0 in
## the dead zone up to 1 at the rim, and world.gd (`stick`, `_free_move`) walks the hero freely that
## way on screen, at any angle, slower for a light push. Hold to keep walking, slide the thumb round to
## turn. Touches with any finger work, so the other thumb can press A or B at the same time.
## It floats a little: the control covers a zone around its resting spot, and the base moves to
## where the thumb lands, but at most `FLOAT_R` from that spot (owner: the fully floating stick, which
## appeared anywhere in the lower right and followed the thumb, "moves too much"), and then stays put
## while the thumb is down. Let go and it goes back to its resting spot. The push goes through a curve (`CURVE`),
## so a light push is fine and slow and the rim is full speed.
## Use with: const Joystick := preload("res://scripts/joystick.gd")

const Pal := preload("res://scripts/palette.gd")
const SIZE := 180.0  # pixels across (the base)
const KNOB := 0.34  # the knob's radius, as a share of the base's radius
const DEAD := 0.18  # share of the reach in the middle that does nothing
const REST_ALPHA := 0.6  # resting, the stick is a little faded: a hint of where to put the thumb
const FLOAT_R := 50.0  # the base moves at most this many pixels from its resting spot to meet the thumb
const CURVE := 1.6  # the push past the dead zone is raised to this power: finer control on a light push

var vec := Vector2.ZERO  # the push: a screen direction with a length 0..1 (0 in the dead zone)
var knob := Vector2.ZERO  # where the knob sits, from the base's middle, in pixels
var center := Vector2.ZERO  # where the base sits in the zone (its resting spot until a thumb lands)
var touch_id := -1  # the touch holding the stick, -1 for none
var mouse_down := false  # held with the mouse (or a mouse event made from a touch)


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	modulate.a = REST_ALPHA
	mouse_filter = Control.MOUSE_FILTER_STOP  # touches on the stick never reach the map
	focus_mode = Control.FOCUS_NONE


func _gui_input(event: InputEvent) -> void:
	# Touches (phones). Godot also makes a mouse event from the first finger; while a real touch
	# holds the stick those are skipped below, and if touches never arrive the mouse ones still work.
	if event is InputEventScreenTouch:
		if event.pressed and touch_id == -1:
			touch_id = event.index
			_land(event.position)
		elif not event.pressed and event.index == touch_id:
			release()
		accept_event()
	elif event is InputEventScreenDrag:
		if event.index == touch_id:
			_point(event.position)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if touch_id == -1:
			if event.pressed:
				mouse_down = true
				_land(event.position)
			elif mouse_down:
				release()
		accept_event()
	elif event is InputEventMouseMotion:
		if touch_id == -1 and mouse_down:
			_point(event.position)
		accept_event()


## The base's resting spot: the zone's bottom-right corner.
func rest() -> Vector2:
	return size - Vector2(SIZE, SIZE) * 0.5


## A thumb lands: the base appears under it.
func _land(p: Vector2) -> void:
	var off := p - rest()
	center = rest() + off.limit_length(FLOAT_R)  # under the thumb, or as near as it may go
	modulate.a = 1.0
	_point(p)


## Move the knob under the point (in the zone's coordinates) and set the push; the base stays put.
func _point(p: Vector2) -> void:
	var reach := SIZE * 0.5 * (1.0 - KNOB)  # the knob stays on the base
	knob = (p - center).limit_length(reach)
	var k := knob.length() / reach
	vec = knob.normalized() * pow(clampf((k - DEAD) / (1.0 - DEAD), 0.0, 1.0), CURVE) if k > DEAD else Vector2.ZERO
	queue_redraw()


## Let go of everything (thumb lifted, or the stick hidden while held): the knob springs back.
func release() -> void:
	vec = Vector2.ZERO
	knob = Vector2.ZERO
	center = rest()
	modulate.a = REST_ALPHA
	touch_id = -1
	mouse_down = false
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and touch_id == -1 and not mouse_down:
		center = rest()
		queue_redraw()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		release()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release()


func _draw() -> void:
	var held := touch_id != -1 or mouse_down
	var c := center if held else rest()
	var r := SIZE * 0.5
	var on := vec != Vector2.ZERO

	# the base: a soft shadow, a bronze ring and a dark well
	draw_circle(c + Vector2(0, 3), r, Color(Pal.SHADE, 0.3))
	draw_circle(c, r - 2.0, Color(Pal.EDGE, 0.9))
	draw_circle(c, r - 6.0, Color(Pal.PANEL, 0.82))
	draw_circle(c, r * 0.62, Color(Pal.BUTTON, 0.45))
	# eight small notches round the rim; the ones nearest the push light up
	for i in 8:
		var d := Vector2.RIGHT.rotated(i * PI / 4.0)
		var lit := clampf(vec.dot(d) * 1.6 - 0.6, 0.0, 1.0) if on else 0.0
		draw_circle(c + d * (r - 16.0), 3.0 + 1.5 * lit, Color(Pal.TEXT_SOFT, 0.55).lerp(Pal.GOLD, lit))
	# a soft trail from the middle to the knob
	if on:
		draw_line(c, c + knob, Color(Pal.GOLD, 0.25), r * KNOB * 0.9)
	# the knob: a shadow, a rim and a domed top
	var k := c + knob
	var kr := r * KNOB
	draw_circle(k + Vector2(0, 4), kr, Color(Pal.SHADE, 0.4))
	draw_circle(k, kr, Pal.BUTTON_EDGE)
	draw_circle(k, kr - 3.0, Pal.EMBER if on else Pal.WOOD_LIGHT)
	draw_circle(k - Vector2(kr * 0.22, kr * 0.28), kr * 0.42, Color(1, 1, 1, 0.14))
