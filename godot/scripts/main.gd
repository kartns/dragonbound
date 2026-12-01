extends Node2D
## Root scene: builds the world, the camera and the HUD.

const World := preload("res://scripts/world.gd")

var world
var camera: Camera2D
var hud_top: Label
var hud_msg: Label
var msg_timer := 0.0


func _ready() -> void:
	world = World.new()
	add_child(world)
	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	add_child(camera)
	camera.make_current()
	_build_hud()
	world.message.connect(show_message)
	world.moved.connect(_on_moved)
	camera.position = world.player_screen_pos()
	camera.reset_smoothing()
	_on_moved()
	show_message("Welcome to Dragonbound! Tap a tile or use the arrow keys / WASD.")


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud_top = Label.new()
	hud_top.position = Vector2(12, 10)
	hud_top.add_theme_font_size_override("font_size", 16)
	hud_top.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hud_top.add_theme_constant_override("outline_size", 5)
	layer.add_child(hud_top)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 12
	panel.offset_right = -12
	panel.offset_top = -78
	panel.offset_bottom = -12
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.1, 0.2, 0.92)
	sb.border_color = Color(0.21, 0.25, 0.48)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)
	hud_msg = Label.new()
	hud_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud_msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hud_msg.add_theme_font_size_override("font_size", 15)
	panel.add_child(hud_msg)
	hud_msg.get_parent().visible = false


func show_message(text: String) -> void:
	hud_msg.text = text
	hud_msg.get_parent().visible = true
	msg_timer = 4.0


func _on_moved() -> void:
	var s: Dictionary = Game.state
	var lead: Dictionary = s.party[0]
	hud_top.text = "%s  Lv %d    Stones %d   Potions %d   Keys %d" % [Data.species(lead.sp).get("n", "?"), int(lead.lv), int(s.stones), int(s.potions), int(s.keys)]


func _process(delta: float) -> void:
	camera.position = world.player_screen_pos()
	if msg_timer > 0.0:
		msg_timer -= delta
		if msg_timer <= 0.0:
			hud_msg.get_parent().visible = false
