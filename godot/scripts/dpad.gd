extends Control
## On-screen direction pad for phones (bottom left of the HUD). It presses the same input
## actions as the arrow keys (move_up / move_down / move_left / move_right), so the hero walks
## exactly as with the keyboard: hold to keep walking, slide your thumb to change direction.
##
## The map is turned 45 degrees (tile x runs down-right on screen, tile y down-left), so the
## four arms point diagonally, each toward where the hero really goes on screen:
## up-right = move_up (y - 1), down-left = move_down (y + 1),
## up-left = move_left (x - 1), down-right = move_right (x + 1).
## Use with: const DPad := preload("res://scripts/dpad.gd")

const Pal := preload("res://scripts/palette.gd")
const SIZE := 168.0  # pixels across
const DEAD := 0.18  # share of the radius in the middle that presses nothing

# Screen direction of each arm (unit vectors, y down) and the action it presses.
const ARMS := [
	[Vector2(0.7071, -0.7071), "move_up"],
	[Vector2(-0.7071, 0.7071), "move_down"],
	[Vector2(-0.7071, -0.7071), "move_left"],
	[Vector2(0.7071, 0.7071), "move_right"],
]

var held := ""  # the action pressed now, "" for none
var touch_id := -1  # the touch holding the pad, -1 for none
var mouse_down := false  # held with the mouse (or a mouse event made from a touch)


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP  # taps on the pad never reach tap-to-walk
	focus_mode = Control.FOCUS_NONE


func _gui_input(event: InputEvent) -> void:
	# Touches (phones). Godot also makes a mouse event from the first finger; while a real touch
	# holds the pad those are skipped below, and if touches never arrive the mouse ones still work.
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


## Press the arm under the point (in the pad's own coordinates), or none in the middle.
func _point(p: Vector2) -> void:
	var v := (p - size * 0.5) / (SIZE * 0.5)
	var want := ""
	if v.length() > DEAD:
		var best := -2.0
		for arm in ARMS:
			var d: float = v.normalized().dot(arm[0])
			if d > best:
				best = d
				want = arm[1]
	if want == held:
		return
	if held != "":
		Input.action_release(held)
	held = want
	if held != "":
		Input.action_press(held)
	queue_redraw()


## Let go of everything (finger lifted, or the pad hidden while held).
func release() -> void:
	if held != "":
		Input.action_release(held)
	held = ""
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
	draw_circle(c, r, Color(Pal.PANEL, 0.62))
	draw_arc(c, r - 1.5, 0.0, TAU, 48, Color(Pal.EDGE, 0.9), 3.0, true)
	draw_circle(c, r * DEAD + 6.0, Color(Pal.BUTTON, 0.85))
	for arm in ARMS:
		var dir: Vector2 = arm[0]
		var on: bool = arm[1] == held
		var side := Vector2(-dir.y, dir.x)
		# a round button on the arm with an arrow pointing outward
		var mid := c + dir * r * 0.6
		draw_circle(mid, r * 0.3, Color(Pal.EMBER if on else Pal.BUTTON, 0.95 if on else 0.85))
		draw_arc(mid, r * 0.3, 0.0, TAU, 32, Pal.GOLD if on else Pal.BUTTON_EDGE, 2.0, true)
		var tip := mid + dir * r * 0.15
		var base := mid - dir * r * 0.07
		draw_colored_polygon(PackedVector2Array([tip, base + side * r * 0.14, base - side * r * 0.14]), Pal.TEXT if on else Pal.TEXT_SOFT)
