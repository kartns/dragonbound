extends Control
## A round on-screen button for phones (the A and B buttons, bottom left of the HUD), with a big
## letter and an optional small caption above it (A shows what it will do: Talk, Open, Next...).
## It reads touches from any finger, so it works while the other thumb holds the direction pad,
## and falls back to mouse events (a desktop mouse, or the ones Godot makes from the first touch).
## Drawn as "liquid glass" (glass.gd, behind the letter), lightly tinted with its colour.
## Signals `down` when pressed and `up` when let go (also when hidden while held).
## Use with: const TouchButton := preload("res://scripts/touch_button.gd")

signal down
signal up

const Pal := preload("res://scripts/palette.gd")
const Glass := preload("res://scripts/glass.gd")

var letter := "A"
var caption := ""  # small word above the button; "" for none
var tint := Pal.EMBER
var radius := 44.0
var dim := false  # drawn faded (nothing to do right now), still pressable
var held := false
var touch_id := -1
var mouse_down := false
var glass: Glass


func setup(p_letter: String, p_tint: Color, p_radius: float) -> void:
	letter = p_letter
	tint = p_tint
	radius = p_radius
	var s := Vector2(radius * 2.0 + 8.0, radius * 2.0 + 30.0)  # room for the caption on top
	custom_minimum_size = s
	size = s
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	glass = Glass.new()
	glass.setup(radius, tint, 0.28)
	glass.show_behind_parent = true
	add_child(glass)


func set_caption(text: String, faded: bool) -> void:
	if text == caption and faded == dim:
		return
	caption = text
	dim = faded
	queue_redraw()


func _center() -> Vector2:
	return Vector2(size.x * 0.5, size.y - radius - 4.0)


func _inside(p: Vector2) -> bool:
	return p.distance_to(_center()) <= radius + 10.0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and touch_id == -1 and _inside(event.position):
			touch_id = event.index
			_press()
		elif not event.pressed and event.index == touch_id:
			release()
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if touch_id == -1:
			if event.pressed and _inside(event.position):
				mouse_down = true
				_press()
			elif not event.pressed and mouse_down:
				release()
		accept_event()


func _press() -> void:
	if held:
		return
	held = true
	queue_redraw()
	down.emit()


func release() -> void:
	touch_id = -1
	mouse_down = false
	if not held:
		return
	held = false
	queue_redraw()
	up.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		release()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release()


func _draw() -> void:
	var c := _center()
	var a := 0.55 if dim and not held else 1.0
	glass.modulate.a = a
	glass.place(c)
	glass.set_press(1.0 if held else 0.0)
	var font := get_theme_default_font()
	var fs := int(radius * 0.9)
	var ls := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var at := c + Vector2(-ls.x * 0.5, fs * 0.36)
	draw_string(font, at + Vector2(0, 2), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Pal.SHADE, 0.45 * a))
	draw_string(font, at, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Pal.TEXT, a))
	if caption != "":
		var cs := 15
		var cw := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x
		var box := Rect2(c.x - cw * 0.5 - 10.0, 0.0, cw + 20.0, 22.0)
		draw_style_box(_pill(a), box)
		draw_string(font, Vector2(box.position.x + 10.0, 16.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, cs, Color(Pal.TEXT_WARM, a))


func _pill(a: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Pal.PANEL, 0.75 * a)
	sb.set_corner_radius_all(11)
	return sb
