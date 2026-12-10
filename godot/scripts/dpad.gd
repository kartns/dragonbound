extends Control
## On-screen classic cross direction pad for phones (bottom right of the HUD). It presses the same
## input actions as the arrow keys (move_up / move_down / move_left / move_right), so the hero
## walks exactly as with the keyboard: hold to keep walking, slide your thumb to change direction.
## Like the arrow keys on the turned map, up walks up-right on screen (tile y - 1), right walks
## down-right (tile x + 1), down walks down-left (y + 1) and left walks up-left (x - 1).
## Between two arms (a corner of the cross) it presses both, so the hero walks diagonally: up + right
## walks straight right on screen, up + left straight up, down + left straight left, down + right straight down.
## Touches with any finger work, so the other thumb can press A or B at the same time.
## Use with: const DPad := preload("res://scripts/dpad.gd")

const Pal := preload("res://scripts/palette.gd")
const SIZE := 180.0  # pixels across
const ARM := 0.36  # an arm's width, as a share of SIZE
const DEAD := 0.16  # share of the radius in the middle that presses nothing

# Screen direction of each arm (y down) and the action it presses.
const ARMS := [
	[Vector2(0, -1), "move_up"],
	[Vector2(0, 1), "move_down"],
	[Vector2(-1, 0), "move_left"],
	[Vector2(1, 0), "move_right"],
]

const CORNER := 22.5  # degrees either side of a corner that press both arms

var held: Array[String] = []  # the actions pressed now (one arm, or two at a corner)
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
	var want: Array[String] = []
	if v.length() > DEAD:
		# every arm within 45 + CORNER degrees of the thumb: one arm, or the two beside a corner
		for arm in ARMS:
			if v.normalized().dot(arm[0]) > cos(deg_to_rad(45.0 + CORNER)):
				want.append(arm[1])
	if want == held:
		return
	for a in held:
		if not a in want:
			Input.action_release(a)
	for a in want:
		if not a in held:
			Input.action_press(a)
	held = want
	queue_redraw()


## Let go of everything (finger lifted, or the pad hidden while held).
func release() -> void:
	for a in held:
		Input.action_release(a)
	held.clear()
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
	var w := SIZE * ARM
	var r := SIZE * 0.5
	# soft round shadow behind the cross
	draw_circle(c, r, Color(Pal.SHADE, 0.28))
	# the cross: a border, then the body, then the pressed arm lit up
	var bars := [Rect2(c.x - w * 0.5, 4.0, w, SIZE - 8.0), Rect2(4.0, c.y - w * 0.5, SIZE - 8.0, w)]
	for rc in bars:
		draw_rect(rc.grow(3.0), Pal.EDGE)
	for rc in bars:
		draw_rect(rc, Color(Pal.BUTTON, 0.95))
	for arm in ARMS:
		var dir: Vector2 = arm[0]
		var on: bool = arm[1] in held
		var side := Vector2(-dir.y, dir.x)
		var mid := c + dir * (r - w * 0.5 - 6.0)
		if on:
			var a := c + dir * (w * 0.5) + side * (w * 0.5)
			var b := c + dir * (r - 4.0) - side * (w * 0.5)
			draw_rect(Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (a - b).abs()), Pal.EMBER)
		var tip := mid + dir * w * 0.26
		var base := mid - dir * w * 0.14
		draw_colored_polygon(PackedVector2Array([tip, base + side * w * 0.26, base - side * w * 0.26]), Pal.TEXT if on else Pal.TEXT_SOFT)
	draw_circle(c, w * 0.22, Color(Pal.SHADE, 0.35))
