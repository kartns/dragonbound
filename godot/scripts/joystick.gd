extends Control
## On-screen analogue stick for phones (bottom right of the HUD), in place of the old cross pad
## (2026-12-10, owner: "add analogue instead of arrows for movement"). Put a thumb on it and push the
## knob the way you want to go: it presses the same input actions as the arrow keys (move_up /
## move_down / move_left / move_right), one or two at a time, so the hero walks exactly as with the
## keyboard. The stick works in screen directions: it is cut into eight equal slices, and each slice
## walks the hero that way on screen. On the turned map straight right, down, left and up are the
## diagonals (two actions), and the slices between them are the tile directions (one action).
## Hold to keep walking, slide the thumb round to turn. Touches with any finger work, so the other thumb
## can press A or B at the same time.
## Use with: const Joystick := preload("res://scripts/joystick.gd")

const Pal := preload("res://scripts/palette.gd")
const SIZE := 180.0  # pixels across (the base)
const KNOB := 0.34  # the knob's radius, as a share of the base's radius
const DEAD := 0.22  # share of the radius in the middle that presses nothing

# The eight screen directions, clockwise from straight right (y down), and the actions each presses.
# Screen right is tile (+1, -1), down-right tile x + 1, down tile (+1, +1), down-left tile y + 1 ...
const SLICES := [
	["move_up", "move_right"],  # right
	["move_right"],  # down-right
	["move_down", "move_right"],  # down
	["move_down"],  # down-left
	["move_down", "move_left"],  # left
	["move_left"],  # up-left
	["move_up", "move_left"],  # up
	["move_up"],  # up-right
]

var held: Array = []  # the actions pressed now
var knob := Vector2.ZERO  # where the knob sits, from the middle, in pixels
var touch_id := -1  # the touch holding the stick, -1 for none
var mouse_down := false  # held with the mouse (or a mouse event made from a touch)


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP  # touches on the stick never reach the map
	focus_mode = Control.FOCUS_NONE


func _gui_input(event: InputEvent) -> void:
	# Touches (phones). Godot also makes a mouse event from the first finger; while a real touch
	# holds the stick those are skipped below, and if touches never arrive the mouse ones still work.
	if event is InputEventScreenTouch:
		if event.pressed and touch_id == -1:
			touch_id = event.index
			_point(event.position)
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
				_point(event.position)
			elif mouse_down:
				release()
		accept_event()
	elif event is InputEventMouseMotion:
		if touch_id == -1 and mouse_down:
			_point(event.position)
		accept_event()


## Move the knob under the point (in the stick's own coordinates) and press that slice's actions.
func _point(p: Vector2) -> void:
	var r := SIZE * 0.5
	var v := p - size * 0.5
	knob = v.limit_length(r * (1.0 - KNOB))  # the knob stays on the base
	var want: Array = []
	if v.length() > DEAD * r:
		var slice := posmod(roundi(v.angle() / (PI / 4.0)), 8)
		want = SLICES[slice]
	if want != held:
		for a in held:
			if not a in want:
				Input.action_release(a)
		for a in want:
			if not a in held:
				Input.action_press(a)
		held = want
	queue_redraw()


## Let go of everything (thumb lifted, or the stick hidden while held): the knob springs back.
func release() -> void:
	for a in held:
		Input.action_release(a)
	held = []
	knob = Vector2.ZERO
	touch_id = -1
	mouse_down = false
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		release()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release()


func _draw() -> void:
	var c := size * 0.5
	var r := SIZE * 0.5
	var on := not held.is_empty()
	# the base: a soft shadow, a bronze ring and a dark well
	draw_circle(c + Vector2(0, 3), r, Color(Pal.SHADE, 0.3))
	draw_circle(c, r - 2.0, Color(Pal.EDGE, 0.9))
	draw_circle(c, r - 6.0, Color(Pal.PANEL, 0.82))
	draw_circle(c, r * 0.62, Color(Pal.BUTTON, 0.45))
	# eight small notches round the rim; the one being pushed toward lights up
	for i in 8:
		var d := Vector2.RIGHT.rotated(i * PI / 4.0)
		var lit: bool = on and SLICES[i] == held
		draw_circle(c + d * (r - 16.0), 4.5 if lit else 3.0, Pal.GOLD if lit else Color(Pal.TEXT_SOFT, 0.55))
	# the knob: a shadow, a rim and a domed top
	var k := c + knob
	var kr := r * KNOB
	draw_circle(k + Vector2(0, 4), kr, Color(Pal.SHADE, 0.4))
	draw_circle(k, kr, Pal.BUTTON_EDGE)
	draw_circle(k, kr - 3.0, Pal.EMBER if on else Pal.WOOD_LIGHT)
	draw_circle(k - Vector2(kr * 0.22, kr * 0.28), kr * 0.42, Color(1, 1, 1, 0.14))
