extends Node2D
## Root scene: title screen and new-game picks, the overworld with its HUD and menus,
## and switching to battles and back.
const Pal := preload("res://scripts/palette.gd")  # the game's colours

const World := preload("res://scripts/world.gd")
const Battle := preload("res://scripts/battle.gd")
const Portrait := preload("res://scripts/portrait.gd")
const Beast3D := preload("res://scripts/beast3d.gd")
const Rules := preload("res://scripts/rules.gd")
const Joystick := preload("res://scripts/joystick.gd")
const TouchButton := preload("res://scripts/touch_button.gd")
## How far the touch controls sit above the bottom edge (owner: raised to where the thumbs rest,
## about a sixth of a phone screen up), leaving the bottom free for the message and dialogue boxes.
const TOUCH_LIFT := 220.0
const STICK_ZONE := 300.0  # the stick's touch zone (a square at the bottom right; the base rests in its corner)
const DayNight := preload("res://scripts/daynight.gd")
const MAP_ZOOM_TOUCH := 1.5  # the map camera's zoom on phones (owner: "can we make more zoom?"); 1 on a computer
var _warmed := false  # the starters 3D views were drawn once (_warm_models)
const SETTINGS_PATH := "user://settings.cfg"  # the player's settings (not part of the save game)
var stick_left := false  # Settings: the stick on the left and A / B on the right
const TAP_GUARD := 0.3  # seconds a new card ignores taps after it shows (_guard_taps)

var world
var camera: Camera2D
var ui: CanvasLayer
var hud: Control
var hud_top: Label
var hud_counts: Label
var hud_msg: Label
var action_btn: Button  # the on-screen action button (Talk / Open / Pick up / Pray / Next)
var dpad: Joystick  # the on-screen analogue stick, bottom right (phones and touchscreens only)
var btn_a: TouchButton  # touch A button, bottom left: the action (Talk / Open / Next ...)
var btn_b: TouchButton  # touch B button, bottom left: hold to run
var dlg_panel: PanelContainer  # the dialogue box
var dlg_name: Label
var dlg_text: Label
var dlg_hint: Label
var dlg_npc: Dictionary = {}
var dlg_lines: Array = []
var dlg_i := 0
var last_chat := {}  # npc id -> index of the chat shown last time
var dlg_after := Callable()  # runs when the current conversation ends (e.g. an ambush duel)
var msg_timer := 0.0
var overlay: Control  # title, pickers and menus live here
var battle_layer: CanvasLayer
var battle: Control


func _ready() -> void:
	_ensure_input_actions()
	_load_settings()
	world = World.new()
	add_child(world)
	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	add_child(camera)
	camera.make_current()
	ui = CanvasLayer.new()
	ui.layer = 2  # over the lamps and speech bubbles (daynight.gd `over`, layer 1)
	add_child(ui)
	battle_layer = CanvasLayer.new()
	battle_layer.layer = 5
	add_child(battle_layer)
	_build_hud()
	_build_dialogue()
	world.message.connect(show_message)
	world.moved.connect(refresh_hud)
	world.encounter.connect(_on_encounter)
	world.npc_talk.connect(_on_npc)
	world.say.connect(func(who: String, lines: Array): open_dialogue({"name": who, "id": ""}, lines))
	world.travel.connect(_travel)
	world.ambushed.connect(_on_ambush)
	world.gate_stop.connect(_on_gate_stop)
	world.meteor_touch.connect(_on_meteor)
	camera.position = world.player_screen_pos()
	camera.reset_smoothing()
	show_title()


func _process(delta: float) -> void:
	# during a scene (the falling star) the camera can look somewhere else, and the ground can shake
	camera.position = world.cam_focus if world.cam_focus_on else world.player_screen_pos()
	camera.position_smoothing_speed = world.cam_speed
	camera.offset = world.shake_vec
	# The action button shows only when something usable is right in front of the hero.
	var label: String = "Next" if dialogue_open() else (world.action_label() if world.active and not is_instance_valid(overlay) else "")
	world.talking = dialogue_open()
	if dpad:
		# Touch controls: the stick and B while walking; A also in a conversation (Next).
		var walking: bool = world.active and not is_instance_valid(overlay) and not dialogue_open()
		dpad.visible = walking
		btn_b.visible = walking
		btn_a.visible = walking or dialogue_open()
		btn_a.set_caption(label, label == "")
		action_btn.visible = false
		world.running = walking and btn_b.held
	else:
		action_btn.visible = label != ""
	if label != "" and action_btn.text != label:
		action_btn.text = label
	if msg_timer > 0.0:
		msg_timer -= delta
		if msg_timer <= 0.0:
			hud_msg.get_parent().visible = false


## The action button's keys (Space, E, Enter) are added here in code rather than only in
## project.godot: the Godot editor rewrites project.godot from its own copy when it saves,
## which can silently drop an action added to the file from outside.
func _ensure_input_actions() -> void:
	if not InputMap.has_action("interact"):
		InputMap.add_action("interact")
	for k in [KEY_SPACE, KEY_E, KEY_ENTER, KEY_KP_ENTER]:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		if not InputMap.action_has_event("interact", ev):
			InputMap.action_add_event("interact", ev)


# ---------- shared UI helpers ----------

func _style(bg: Color, border := Pal.EDGE, radius := 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(12)
	return sb


func _btn(text: String, cb: Callable, tint := Pal.BUTTON, min_h := 44) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", 15)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var s := _style(tint.lightened(0.12) if st == "hover" else (tint.darkened(0.3) if st == "disabled" else tint), Pal.GOLD if st == "focus" else Pal.BUTTON_EDGE, 10)
		s.set_border_width_all(1)
		s.set_content_margin_all(8)
		if st == "focus":
			s.draw_center = false
			s.set_border_width_all(2)
		b.add_theme_stylebox_override(st, s)
	b.pressed.connect(cb)
	return b


func _label(text: String, size := 15, color := Pal.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## A centered card on a dimmed background. Returns the VBox to fill.
func _open_card(title: String, closable := true) -> VBoxContainer:
	close_overlay()
	overlay = ColorRect.new()
	overlay.color = Color(Pal.SHADE, 0.72)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _style(Color(Pal.PANEL, 0.98)))
	card.custom_minimum_size = Vector2(minf(560, get_viewport_rect().size.x - 24), 0)
	center.add_child(card)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	scroll.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var tl := _label(title, 22, Pal.GOLD)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	if closable:
		head.add_child(_btn("Close", close_overlay))
	_fit_card.call_deferred(scroll, vb)
	_guard_taps(overlay)
	return vb


## A card is as tall as what is in it, and scrolls only when that does not fit the screen
## (it used to be 560 px tall whatever it held, mostly empty on a phone).
func _fit_card(scroll: ScrollContainer, vb: VBoxContainer) -> void:
	await get_tree().process_frame  # wrapping labels report their real height once they have a width
	if is_instance_valid(scroll):
		scroll.custom_minimum_size.y = minf(vb.get_combined_minimum_size().y, get_viewport_rect().size.y - 60)


## A new card ignores taps for a moment after it first shows. Opening a card can freeze the
## phone while 3D portraits load; a tap made during the freeze would otherwise land on the new
## card (the owner tapped New game twice and the second tap picked a beast).
func _guard_taps(on: Control) -> void:
	var guard := Control.new()
	guard.set_anchors_preset(Control.PRESET_FULL_RECT)
	guard.mouse_filter = Control.MOUSE_FILTER_STOP
	on.add_child(guard)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(TAP_GUARD).timeout
	if is_instance_valid(guard):
		guard.queue_free()


## Start loading the starters' and classes' 3D models in the background while the title shows,
## so the next pages open without a freeze.
func _warm_models() -> void:
	var paths: Array[String] = []
	for sp in Data.game.starters:
		paths.append(str(Data.game.species[sp].get("model", "")))
	for cls in Data.game.classes:
		paths.append(str(Data.game.classes[cls].get("model", "")))
	for p in paths:
		if p != "" and ResourceLoader.exists(p) and not ResourceLoader.has_cached(p):
			ResourceLoader.load_threaded_request(p)
	# Loading the files is not the slow part: the first time a 3D beast is drawn, the phone
	# builds the shaders for it (about 1.5 s on the beast page). The title shows the three
	# starters, so that happens there (New game says Loading... meanwhile), and close_overlay
	# keeps their views for the beast page.
	if _warmed:
		return
	for i in 4:
		await get_tree().process_frame
	_warmed = true


func close_overlay(keep_views := true) -> void:
	if is_instance_valid(overlay):
		if keep_views:  # the next page may show the same beasts (title -> beast page)
			for pic in overlay.find_children("*", "Control", true, false):
				if pic.get_script() == Portrait:
					pic.release(self)
		overlay.queue_free()
	overlay = null
	if world and Game.state.has("hero") and not is_instance_valid(battle):
		world.active = true


# ---------- title and new game ----------

func show_title() -> void:
	world.active = false
	hud.visible = false
	var page := _open_page()
	var vb: VBoxContainer = page.box
	vb.add_child(_spacer(0.6))
	var vw := get_viewport_rect().size.x
	var logo := _label("DRAGONBOUND", int(clampf(vw / 9.5, 40, 76)), Pal.GOLD)
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.autowrap_mode = TextServer.AUTOWRAP_OFF
	logo.add_theme_color_override("font_outline_color", Color("#3a2414"))
	logo.add_theme_constant_override("outline_size", 14)
	logo.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	logo.add_theme_constant_override("shadow_offset_y", 6)
	logo.add_theme_constant_override("shadow_offset_x", 0)
	vb.add_child(logo)
	var tag := _label("A beast-taming adventure", 19, Pal.TEXT_WARM)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_color_override("font_outline_color", Color(Pal.SHADE, 0.8))
	tag.add_theme_constant_override("outline_size", 6)
	vb.add_child(tag)
	# the three starters on a glowing stage (drawing them here also builds their 3D shaders, so
	# the beast page opens without a freeze; their views are kept for it, see close_overlay)
	var stage := HBoxContainer.new()
	stage.alignment = BoxContainer.ALIGNMENT_CENTER
	stage.add_theme_constant_override("separation", 0)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 1.6
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pw := minf(170.0, (minf(vw, 600.0) - 40.0) / 3.0)
	for sp in Data.game.starters:
		var pic := Portrait.new()
		pic.sp = sp
		pic.glow = Data.nature_color(Data.game.species[sp].el)
		pic.custom_minimum_size = Vector2(pw, pw * 1.05)
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(pic)
	vb.add_child(stage)
	var col := _column(420)
	vb.add_child(col.center)
	var buttons: Array[Button] = []
	var texts: Array[String] = []
	if Game.load_game():
		var lead: Dictionary = Game.lead()
		var sub := "%s · %s Lv %d" % [Game.hero().name, Rules.dname(lead), int(lead.lv)] if not lead.is_empty() \
			else "%s · %s" % [Game.hero().name, Data.game.classes[Game.hero().cls].n]
		var cont := _cta("Continue", _continue, sub)
		col.box.add_child(cont)
		buttons.append(cont)
		var ng := _cta("New game", _pick_name, "", false)
		col.box.add_child(ng)
		buttons.append(ng)
	else:
		var ng := _cta("New game", _pick_name)
		col.box.add_child(ng)
		buttons.append(ng)
	# the old new game (a starter and a class at once), kept for testing (owner)
	var quick := _btn("Quick start (debug)", _pick_starter, Pal.BUTTON, 40)
	quick.focus_mode = Control.FOCUS_NONE
	quick.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.box.add_child(quick)
	quick.disabled = true
	for btn in buttons:
		texts.append(btn.get_meta("title").text)
		btn.disabled = true
		btn.get_meta("title").text = "Loading…"
	var foot := _label("Bind wild beasts · fight beside them · explore the isle", 14, Pal.TEXT_DIM)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(foot)
	vb.add_child(_spacer(0.25))
	await _warm_models()
	if is_instance_valid(quick):
		quick.disabled = false
	for i in buttons.size():
		if is_instance_valid(buttons[i]):
			buttons[i].disabled = false
			buttons[i].get_meta("title").text = texts[i]


func _continue() -> void:
	close_overlay(false)
	_start_play()


## The new-game pages: a full-screen page with a header (back arrow, title, subtitle), a
## scrolling list of big cards (tap one to choose it) and a button at the bottom to go on.
## Choosing first and then confirming also keeps a stray tap from starting a game by accident.
func _pick_starter() -> void:
	var page := _open_page("Choose your first beast", "Your partner for the whole journey", show_title)
	var group := ButtonGroup.new()
	var go := _cta("Choose a beast", func(): pass)
	go.disabled = true
	var chosen := [""]
	go.pressed.connect(func():
		if chosen[0] != "":
			_pick_class(chosen[0]))
	for sp in Data.game.starters:
		var info: Dictionary = Data.game.species[sp]
		var col := Data.nature_color(info.el)
		var pic := Portrait.new()
		pic.sp = sp
		pic.glow = col
		var card := _choice_card(pic, info.n, [[info.el, col, true], [info.get("type", ""), Pal.BUTTON, false]], str(info.get("blurb", "")), info.b, col, group)
		card.get_meta("btn").pressed.connect(func():
			chosen[0] = sp
			go.disabled = false
			go.get_meta("title").text = "Choose %s" % info.n)
		page.list.add_child(card)
	page.foot.add_child(go)


## The story's new game: only a name, then the hero wakes up in his house (see _prologue_tick).
func _pick_name() -> void:
	var page := _open_page("Who are you?", "A new day in Emberhold", show_title)
	var name_edit := _name_edit()
	page.list.add_child(name_edit)
	var intro := _label("You wake in a small room you do not remember, in a town that seems to remember you.", 16, Pal.TEXT_SOFT)
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.list.add_child(intro)
	page.foot.add_child(_cta("Begin", func(): _new_story(name_edit.text)))


func _new_story(hero_name: String) -> void:
	Game.new_story(hero_name)
	close_overlay(false)
	_start_play()


func _name_edit() -> LineEdit:
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "Your name"
	name_edit.max_length = 12
	name_edit.custom_minimum_size = Vector2(0, 58)
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.add_theme_font_size_override("font_size", 22)
	name_edit.add_theme_color_override("font_color", Pal.TEXT)
	name_edit.add_theme_color_override("font_placeholder_color", Pal.TEXT_DIM)
	for st in ["normal", "focus"]:
		var sb := _style(Color(Pal.SHADE, 0.85), Pal.GOLD if st == "focus" else Pal.EDGE, 16)
		sb.set_border_width_all(2)
		name_edit.add_theme_stylebox_override(st, sb)
	return name_edit


func _pick_class(starter: String) -> void:
	var page := _open_page("Who are you?", "You fight beside your beasts", _pick_starter)
	var name_edit := _name_edit()
	page.list.add_child(name_edit)
	var group := ButtonGroup.new()
	var go := _cta("Choose a class", func(): pass)
	go.disabled = true
	var chosen := [""]
	go.pressed.connect(func():
		if chosen[0] != "":
			_new_game(starter, chosen[0], name_edit.text))
	for cls in Data.game.classes:
		var c: Dictionary = Data.game.classes[cls]
		if c.get("hidden", false):  # the villager (no class yet) is not a choice
			continue
		var pic := Portrait.new()
		pic.pal = Data.game.hero_palettes[cls]
		pic.cls = cls
		pic.glow = Pal.GOLD
		var card := _choice_card(pic, c.n, [], str(c.d), c.b, Pal.GOLD, group)
		card.get_meta("btn").pressed.connect(func():
			chosen[0] = cls
			go.disabled = false
			go.get_meta("title").text = "Start as %s" % c.n)
		page.list.add_child(card)
	page.foot.add_child(go)


## A full-screen page over the dimmed map. With a title it has a header and returns
## {box, list, foot}: `list` scrolls, `foot` stays at the bottom. Without one, `box` is the
## whole page (the title screen).
func _open_page(title := "", subtitle := "", back := Callable()) -> Dictionary:
	close_overlay()
	var vs := get_viewport_rect().size
	overlay = TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(Pal.SHADE, 0.82))
	g.set_color(1, Color(Pal.SHADE, 0.94))
	g.add_point(0.45, Color(Pal.SHADE, 0.5 if title == "" else 0.78))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 128
	overlay.texture = gt
	overlay.stretch_mode = TextureRect.STRETCH_SCALE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(overlay)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	var side := maxf(18.0, (vs.x - 600.0) / 2.0)
	margin.add_theme_constant_override("margin_left", int(side))
	margin.add_theme_constant_override("margin_right", int(side))
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	overlay.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	margin.add_child(vb)
	var page := {"box": vb}
	if title != "":
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 12)
		vb.add_child(head)
		if back.is_valid():
			var bb := _btn("‹", back, Pal.BUTTON, 52)
			bb.custom_minimum_size = Vector2(52, 52)
			bb.add_theme_font_size_override("font_size", 30)
			for st in ["normal", "hover", "pressed"]:
				var sb: StyleBoxFlat = bb.get_theme_stylebox(st).duplicate()
				sb.set_corner_radius_all(26)
				sb.set_content_margin_all(0)
				sb.content_margin_bottom = 4
				bb.add_theme_stylebox_override(st, sb)
			bb.focus_mode = Control.FOCUS_NONE
			bb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			head.add_child(bb)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(tv)
		var tl := _label(title, 30, Pal.GOLD)
		tl.add_theme_color_override("font_outline_color", Color("#3a2414"))
		tl.add_theme_constant_override("outline_size", 8)
		tv.add_child(tl)
		if subtitle != "":
			tv.add_child(_label(subtitle, 16, Pal.TEXT_SOFT))
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(scroll)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 14)
		scroll.add_child(list)
		var foot := VBoxContainer.new()
		vb.add_child(foot)
		page.list = list
		page.foot = foot
	_guard_taps(overlay)
	return page


func _spacer(ratio := 1.0) -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.size_flags_stretch_ratio = ratio
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## A centred column at most `w` wide: {center, box}.
func _column(w: float) -> Dictionary:
	var center := CenterContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size = Vector2(minf(w, get_viewport_rect().size.x - 36), 0)
	center.add_child(box)
	return {"center": center, "box": box}


## A big pill-shaped button (the main action on a page): ember with a gold rim, or a quieter
## walnut one when `primary` is false. Its title label is in the meta "title".
func _cta(title: String, cb: Callable, sub := "", primary := true) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 78 if sub != "" else 66)
	b.focus_mode = Control.FOCUS_NONE
	var base := Pal.EMBER if primary else Pal.WOOD_LIGHT
	for st in ["normal", "hover", "pressed", "disabled"]:
		var s := StyleBoxFlat.new()
		s.bg_color = base.lightened(0.1) if st == "hover" else (base.darkened(0.45).lerp(Pal.BUTTON, 0.5) if st == "disabled" else base)
		s.border_color = Pal.GOLD if primary and st != "disabled" else Pal.BUTTON_EDGE
		s.set_border_width_all(2)
		s.border_width_bottom = 3 if st == "pressed" else 6
		s.set_corner_radius_all(40)
		s.shadow_color = Color(0, 0, 0, 0.35)
		s.shadow_size = 8
		s.shadow_offset = Vector2(0, 4)
		if st == "pressed":
			s.expand_margin_top = -3
		b.add_theme_stylebox_override(st, s)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_bottom = -4
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(box)
	var tl := _label(title, 26 if primary else 22, Pal.TEXT)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.autowrap_mode = TextServer.AUTOWRAP_OFF
	tl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
	tl.add_theme_constant_override("shadow_offset_y", 2)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tl)
	if sub != "":
		var sl := _label(sub, 15, Pal.TEXT_WARM)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(sl)
	b.set_meta("title", tl)
	b.pressed.connect(cb)
	return b


## A tappable card for the new-game pages: a picture on a soft glow at the left; name, chips
## ([text, colour, dark text]), a line of text and stat bars (HP, ATK, DEF, SPD) at the right.
## It stays lit (gold rim) while chosen.
func _choice_card(pic: Control, title: String, chips: Array, blurb: String, stats: Array, accent: Color, group: ButtonGroup) -> PanelContainer:
	var card := PanelContainer.new()
	var looks := {}
	for on in [false, true]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(Pal.PANEL, 0.96).lerp(accent, 0.22 if on else 0.08)
		s.border_color = Pal.GOLD if on else Color(accent, 0.55)
		s.set_border_width_all(3 if on else 2)
		s.set_corner_radius_all(20)
		s.content_margin_left = 8
		s.content_margin_right = 16
		s.content_margin_top = 8
		s.content_margin_bottom = 10
		if on:
			s.shadow_color = Color(Pal.GOLD, 0.35)
			s.shadow_size = 10
		looks[on] = s
	card.add_theme_stylebox_override("panel", looks[false])
	# the card sizes to its content; a see-through toggle button over it takes the taps
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.toggled.connect(func(on: bool): card.add_theme_stylebox_override("panel", looks[on]))
	card.set_meta("btn", b)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	# bigger pictures on a tall screen (a phone held upright), which has the room for them
	var ph := clampf((get_viewport_rect().size.y - 360.0) / 3.0 - 40.0, 132.0, 230.0)
	pic.custom_minimum_size = Vector2(ph * 0.98, ph)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pic)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 5)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(head)
	var nl := _label(title, 25 if ph < 180 else 30, Pal.TEXT)
	nl.autowrap_mode = TextServer.AUTOWRAP_OFF
	nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(nl)
	for c in chips:
		if str(c[0]) == "":
			continue
		var chip := PanelContainer.new()
		var cs := StyleBoxFlat.new()
		cs.bg_color = c[1]
		cs.set_corner_radius_all(11)
		cs.content_margin_left = 9
		cs.content_margin_right = 9
		cs.content_margin_top = 1
		cs.content_margin_bottom = 2
		chip.add_theme_stylebox_override("panel", cs)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cl := _label(c[0], 13, Color(0.07, 0.07, 0.07) if c[2] else Pal.TEXT)
		cl.autowrap_mode = TextServer.AUTOWRAP_OFF
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(cl)
		head.add_child(chip)
	if blurb != "":
		var bl := _label(blurb, 14 if ph < 180 else 16, Pal.TEXT_SOFT)
		bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(bl)
	var bars := StatBars.new()
	bars.stats = stats
	bars.accent = accent
	bars.custom_minimum_size = Vector2(0, 46)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(bars)
	card.add_child(b)
	return card


## Four small stat bars in two columns (HP, ATK / DEF, SPD) for the new-game cards.
class StatBars extends Control:
	const NAMES := ["HP", "ATK", "DEF", "SPD"]
	const FULL := 80.0  # a base stat that fills the bar
	var stats: Array = []
	var accent := Color.WHITE

	func _draw() -> void:
		var f := ThemeDB.fallback_font
		var cw := (size.x - 14.0) / 2.0
		for i in mini(4, stats.size()):
			var x := (i % 2) * (cw + 14.0)
			var y := (i / 2) * 23.0
			draw_string(f, Vector2(x, y + 15), NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Pal.TEXT_DIM)
			draw_string(f, Vector2(x + 34, y + 15), str(int(stats[i])), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Pal.TEXT)
			var bx := x + 58.0
			var bwid := maxf(10.0, cw - 58.0)
			draw_rect(Rect2(bx, y + 7, bwid, 7), Pal.BAR_BACK)
			draw_rect(Rect2(bx, y + 7, bwid * clampf(float(stats[i]) / FULL, 0, 1), 7), accent.lightened(0.15))


func _new_game(starter: String, cls: String, hero_name: String) -> void:
	Game.new_game(starter, cls, hero_name)
	close_overlay(false)
	_start_play()
	show_message("Welcome, %s! Walk with the stick or the arrow keys / WASD. Face a villager, chest, shrine or pickup and press A (or Space / E). Emberhold and its castle are down-right of here." % Game.hero().name)


func _start_play() -> void:
	for k in Beast3D.spare:  # views made ahead that no menu took (Continue)
		if is_instance_valid(Beast3D.spare[k]):
			Beast3D.spare[k].queue_free()
	Beast3D.spare.clear()
	world.sync_from_state()
	camera.position = world.player_screen_pos()
	camera.reset_smoothing()
	hud.visible = true
	world.active = true
	refresh_hud()
	_prologue_tick()


# ---------- the story's opening (the prologue) ----------
# New game: the hero wakes in his own house remembering nothing (flag "woke"); stepping outside,
# Pip runs up and tells him it is his Blessing day (flag "told"); Elder Maren waits by the town
# shrine and gives him his blessing, a class (Game.bless ends the flag "prologue"). Until he has a
# beast he keeps out of the tall grass and nobody duels him. Lines: game_data.json "prologue", and
# each villager's "prologue" / "prologue_barks" in "dialogue".

func _prologue_tick() -> void:
	var f: Dictionary = Game.state.get("flags", {})
	if not f.has("prologue"):
		# a game saved between the scenes after the blessing picks them up again
		if Data.area == Data.OUTDOOR and f.has("blessed") and not f.has("meteor_landed") and world.fall < 0.0:
			_star_falls(world.npcs.get("elder", {}).get("npc", {"id": "", "name": "Elder Maren"}))
		elif Data.area == Data.OUTDOOR and f.has("hatched") and not f.has("eggs_fled") and world.hero_beast().is_empty():
			if Vector2(world.meteor_tile()).distance_to(world.player_tile_f()) < 6.0:
				world.show_hero_beast(String(f.hatched))
				_crowd_reaction(String(f.hatched))
			else:
				f["eggs_fled"] = true
		return
	if not f.has("woke") and Data.area == Game.HOME:
		f["woke"] = true
		_wake_up()
	elif Data.area == Data.OUTDOOR and not f.has("told"):
		world.summon("pip")  # Pip runs up; main.gd _on_ambush gives his news


func _prologue(key: String) -> Array:
	return _named(Data.game.get("prologue", {}).get(key, []))


## The lines with {name} turned into the hero's name.
func _named(lines: Array) -> Array:
	var out: Array = []
	for l in lines:
		out.append(String(l).replace("{name}", String(Game.hero().get("name", ""))))
	return out


## The story's first scene: the screen fades in from black on the hero asleep in his bed (Zzz rising),
## he lies still a moment, then gets out of bed (the villager model's WakeUp clip, slowed) and says his
## first lines. Without the clip he just stands by the bed.
## The clip is a get-up from the floor: lying on his back along the way he faces (head behind his
## origin), he sits up (to WAKE_SIT of the clip), draws his feet in under him into a crouch, the hips a
## hand's width over the feet (to WAKE_EDGE), then stands. On the bed that crouch is him sitting on the
## bed's edge with his feet on the floor: while his feet come in, he turns toward the free side of the
## bed round his hips, which stay on the mattress, and sinks from the bed's height to the floor's as his
## hips rise in the clip, so his seat stays on the bed. He stands up from the edge, then steps away.
const BED_LIFT := 7.0  # px: the top of the KayKit bed's mattress over the floor (measured on its picture)
const BED_HEAD := 0.06  # tiles from the bed's middle toward its foot: his head lies on the pillow
const BED_EDGE := 0.24  # tiles from the bed's middle to its long edge, where he sits to get up
const BED_END := 0.4  # tiles from the bed's middle to its foot (if only the foot end is free)
const HIP_BACK := 0.08  # tiles his hips lie behind his origin in the clip (pelvis z -0.09 to -0.07 m)
const WAKE_SIT := 0.3  # share of the clip: sat up, the legs still out along the bed
const WAKE_EDGE := 0.5  # share of the clip: in the crouch, the feet under him: sitting on the bed's edge
const WAKE_SPEED := 0.7  # the WakeUp clip, slowed: a sleepy, heavy get-up
const SLEEP_FADE := 2.6  # s: the fade in from black while he sleeps
const SLEEP_HOLD := 1.6  # s: asleep once the screen is clear, before he stirs


func _wake_up() -> void:
	world.active = false
	var fr := _fade()
	fr.modulate.a = 1.0
	fr.visible = true
	await get_tree().process_frame  # the hero's 3D view is made on the map's first frame
	await get_tree().process_frame
	var bed := _find_bed()
	var h3 = world.hero3d
	var lying: bool = bed.x >= 0 and h3 != null and h3.anim != null and h3.anim.has_animation("WakeUp")
	var foot := Vector2(1, 0)
	var stand := Vector2.ZERO
	var mattress := Vector2.ZERO  # the middle of the bed's mattress (tiles)
	if lying:
		foot = world.bed_foot(bed.x, bed.y)
		mattress = Vector2(bed) + world.bed_mid(bed.x, bed.y)
		# the clip lies him on his back along the way he faces, his head behind him: facing the bed's
		# foot lays his head on the pillow and his body along the mattress
		world.place_hero(mattress + foot * BED_HEAD)
		world.hero_lift = BED_LIFT
		world.hero_depth_k = 0.6
		world.look = foot
		h3.face(foot, true)
		h3.hold_pose("WakeUp")
		world.asleep = 1.0
		stand = _bedside(bed, foot)
	var tw := create_tween()
	tw.tween_interval(0.6)
	tw.tween_property(fr, "modulate:a", 0.0, SLEEP_FADE)
	await tw.finished
	fr.visible = false
	if lying:
		await get_tree().create_timer(SLEEP_HOLD).timeout
		create_tween().tween_property(world, "asleep", 0.0, 0.5)
		h3.gesture("WakeUp", WAKE_SPEED)
		# the way out of bed: toward the free floor tile beside it (its long side, if one is free)
		var out := (stand - Vector2(bed)).normalized()
		var hips_lie: Vector2 = mattress + foot * (BED_HEAD - HIP_BACK)
		var reach := BED_EDGE if absf(out.dot(foot)) < 0.5 else BED_END
		var hips_edge: Vector2 = Vector2(bed) + foot * (BED_HEAD - HIP_BACK) + out * reach
		var turn_to := foot.angle_to(out)
		# follow the clip as it plays: each frame, where it is decides where his hips and feet are
		while h3.anim.current_animation == "WakeUp":
			var f: float = h3.anim.current_animation_position / h3.anim.current_animation_length
			var k := smoothstep(WAKE_SIT, WAKE_EDGE, f)  # 0 sitting up on the bed .. 1 on its edge
			var dir := foot.rotated(turn_to * k)
			world.look = dir
			h3.face(dir, true)
			# turning round his hips, which slide to the edge; his origin (his feet) is in front of them
			world.place_hero(hips_lie.lerp(hips_edge, k) + dir * HIP_BACK)
			world.hero_lift = BED_LIFT * (1.0 - k)  # his feet come down to the floor
			world.hero_depth_k = 0.6 * (1.0 - k)
			await get_tree().process_frame
		# standing at the bed's edge: one step away from it, onto the floor tile beside it
		world.hero_lift = 0.0
		world.hero_depth_k = 0.0
		world.look = out
		world._try_step(Vector2i(stand))
		while world.prog < 1.0:
			await get_tree().process_frame
		if world.hero_f != stand:  # the step was refused: stand beside the bed anyway
			world.place_hero(stand)
		Game.state.px = int(stand.x)
		Game.state.py = int(stand.y)
		await get_tree().create_timer(0.4).timeout
	dlg_after = func():
		show_message("The doorway out is at the front of the room. Face it and press A.")
		if not is_instance_valid(overlay):
			world.active = true
	open_dialogue({"id": "", "name": Game.hero().name}, _prologue("wake"))


## The bed in this room, (-1, -1) if there is none.
func _find_bed() -> Vector2i:
	for y in Data.map_h:
		for x in Data.map_w:
			if Data.tile(x, y) == Data.T.BED:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## The floor tile beside the bed where the hero gets out: free, and closest to the room's spawn.
func _bedside(bed: Vector2i, foot: Vector2) -> Vector2:
	var side := Vector2i(roundi(-foot.y), roundi(foot.x))
	var best := Vector2(Game.state.px, Game.state.py)
	var best_d := INF
	var spawn := Vector2(Game.state.px, Game.state.py)
	for d in [side, -side, Vector2i(roundi(foot.x), roundi(foot.y))]:
		var c: Vector2i = bed + d
		if world.walkable(c.x, c.y) and Vector2(c).distance_to(spawn) < best_d:
			best_d = Vector2(c).distance_to(spawn)
			best = Vector2(c)
	return best


## Pip came up to the hero outside: his news, then he stays about there.
func _messenger(n: Dictionary) -> void:
	Game.state.flags["told"] = true
	Game.save_soon()
	dlg_after = func():
		world.settle(n.id)
		if not is_instance_valid(overlay) and not is_instance_valid(battle):
			world.active = true
	open_dialogue(n, _prologue("messenger"))


## Elder Maren by the shrine: the ceremony, then the choice of blessing.
func _ceremony(n: Dictionary) -> void:
	dlg_after = func(): _blessing_page(n)
	open_dialogue(n, _prologue("ceremony"))


func _blessing_page(elder: Dictionary) -> void:
	var page := _open_page("Choose your blessing", "The gift you will carry for life", func(): close_overlay())
	var group := ButtonGroup.new()
	var go := _cta("Choose a blessing", func(): pass)
	go.disabled = true
	var chosen := [""]
	go.pressed.connect(func():
		if chosen[0] != "":
			_bless(chosen[0], elder))
	for cls in Data.game.classes:
		var c: Dictionary = Data.game.classes[cls]
		if c.get("hidden", false):
			continue
		var pic := Portrait.new()
		pic.pal = Data.game.hero_palettes[cls]
		pic.cls = cls
		pic.glow = Pal.GOLD
		var card := _choice_card(pic, c.n, [], str(c.d), c.b, Pal.GOLD, group)
		card.get_meta("btn").pressed.connect(func():
			chosen[0] = cls
			go.disabled = false
			go.get_meta("title").text = "Be blessed as %s" % c.n)
		page.list.add_child(card)
	page.foot.add_child(go)


## The blessing (owner: "animation when you take the blessing and the hero wears his uniform"): he
## kneels, a column of golden light comes down on him with sparks spiralling up (world.gd
## _paint_blessing), the screen flashes white and under the flash he is blessed: the class changes,
## and with it the 3D model, so he rises in his new gear and raises his weapon as the light lifts.
const BLESS_SPARK := {"warrior": Pal.EMBER, "mage": Pal.MANA_SOFT, "healer": Pal.GOOD}


func _bless(cls: String, elder: Dictionary) -> void:
	close_overlay(false)
	world.active = false
	world.bless_col = BLESS_SPARK.get(cls, Pal.GOLD)
	if world.hero3d:
		world.hero3d.gesture("Pray", 0.8)
	world.bless_t = 0.0
	var tw := create_tween()
	tw.tween_property(world, "bless_t", world.BLESS_FLASH, world.BLESS_FLASH)
	await tw.finished
	var fr := _fade()
	fr.color = Color(1.0, 0.97, 0.86)
	fr.modulate.a = 0.0
	fr.visible = true
	var fl := create_tween()
	fl.tween_property(fr, "modulate:a", 0.92, 0.12)
	await fl.finished
	_blessed(cls, elder)
	await get_tree().process_frame  # the new model is made and drawn under the flash
	await get_tree().process_frame
	await get_tree().process_frame
	if world.hero3d:
		var h3 = world.hero3d
		h3.gesture("Cheer" if h3.anim and h3.anim.has_animation("Cheer") else "Skill")
	var out := create_tween().set_parallel()
	out.tween_property(fr, "modulate:a", 0.0, 0.7)
	out.tween_property(world, "bless_t", world.BLESS_END, world.BLESS_END - world.BLESS_FLASH)
	await out.finished
	fr.visible = false
	fr.color = Pal.SHADE
	world.bless_t = -1.0
	await get_tree().create_timer(0.3).timeout
	var lines: Array = _named(Data.game.prologue.blessed.get(cls, []))
	lines.append_array(_prologue("rise"))
	dlg_after = func():
		show_message("You received the %s's blessing! Binding stones: %d." % [Data.game.classes[cls].n, int(Game.state.stones)])
		_star_falls(elder)
	open_dialogue(elder, lines)


func _blessed(cls: String, elder: Dictionary) -> void:
	Game.bless(cls)
	# everyone in town knows him: nobody greets him as a stranger afterwards
	for id in Data.game.get("dialogue", {}):
		if Data.game.dialogue[id].has("prologue"):
			Game.state.flags["met_" + String(id)] = true
	Game.state.flags["met_" + String(elder.id)] = true
	Game.save_game()
	refresh_hud()


## Before his blessing the hero tries to leave town (world.gd gate_barred): the nearest castle guard
## calls out, runs up to him, sends him back to the Elder, and walks back to his post.
const GATE_GUARDS := ["guard1", "guard2"]


func _on_gate_stop(gate: Vector2i) -> void:
	if is_instance_valid(overlay) or is_instance_valid(battle) or dialogue_open():
		return
	world.active = false
	var hero := Vector2(world.px, world.py)
	var id := ""
	for g in GATE_GUARDS:
		if world.npcs.has(g) and (id == "" or Vector2(world.npcs[g].pos).distance_to(hero) < Vector2(world.npcs[id].pos).distance_to(hero)):
			id = g
	var lines := _prologue("gate_stop")
	if id == "" or not world.fetch(id):
		dlg_after = func(): world.active = true
		open_dialogue({"id": "", "name": "A voice behind you"}, lines)
		return
	var halt: String = _named([Data.game.prologue.get("gate_halt", "Halt!")])[0]
	world.bark(id, halt, 2.0)
	show_message("\"%s\" A castle guard comes running." % halt)
	# he turns round toward the voice
	var d: Vector2 = Vector2(world.npcs[id].pos) - hero
	world.look = d.normalized()
	var waited := 0.0
	while not world.arrived(id) and waited < 8.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	world.fetch_snap(id)
	d = Vector2(world.npcs[id].pos) - hero
	world.look = d.normalized()
	world.facing = world._card(d)
	dlg_after = func():
		world.send_home(id)
		if not is_instance_valid(overlay) and not is_instance_valid(battle):
			world.active = true
	open_dialogue(world.npcs[id].npc, lines)


## Right after the blessing (owner): the ground shakes, a star falls beyond the west gate, and the
## whole town hurries out to see it (world.gd star_fall, gather_start).
func _star_falls(elder: Dictionary) -> void:
	world.active = false
	world.star_fall()
	var quake: Dictionary = Data.game.prologue.get("quake_barks", {})
	for id in quake:
		world.bark(id, String(quake[id]), 3.0)
	await get_tree().create_timer(world.QUAKE_T + world.FALL_T + 0.25).timeout
	var cries: Array = Data.game.prologue.get("impact_barks", [])
	for c in world.crowd():  # everyone in sight cries out
		if not cries.is_empty() and randf() < 0.5:
			world.bark(String(c[0]), String(cries[randi() % cries.size()]), 2.4)
	await world.star_landed
	world.cam_focus_on = false  # back to the hero
	await get_tree().create_timer(1.3).timeout
	world.cam_speed = 8.0
	dlg_after = func():
		world.scene_barks = false
		world.gather_start()
		var go: Array = Data.game.prologue.get("gather_barks", [])
		var n := 0
		for c in world.crowd():
			if n < 3 and not go.is_empty() and world.npcs.has(c[0]) and Vector2(world.npcs[c[0]].pos).distance_to(world.player_tile_f()) < 9.0:
				world.bark(String(c[0]), String(go[randi() % go.size()]), 2.8)
				n += 1
		show_message("The whole town is heading out of the west gate. Go and see what fell!")
		if not is_instance_valid(overlay) and not is_instance_valid(battle):
			world.active = true
	if elder.is_empty():
		elder = {"id": "", "name": ""}
	open_dialogue(elder, _prologue("after"))


# ---------- the fallen star (after the blessing) ----------
# Elder Maren sends the hero beyond the west gate, where Selene found a star that fell in the
# night (world.json "meteor", drawn by world.gd _paint_meteor). Talking to her, or touching the
# stone, cracks it open (world.crack_meteor; flag "meteor_open"), three eggs lie inside, one per
# starter, and the one he picks hatches into his first beast (Game.hatch; flag "hatched").

func _meteor_who() -> String:
	return String(Data.outdoor.get("meteor", {}).get("who", ""))


func _on_meteor() -> void:
	var f: Dictionary = Game.state.flags
	if not Game.party().is_empty():
		open_dialogue({"id": "", "name": ""}, _prologue("meteor_after"))
	elif not f.has("blessed"):
		open_dialogue({"id": "", "name": ""}, _prologue("meteor_look"))
	elif world.npcs.has(_meteor_who()):
		_egg_scene(world.npcs[_meteor_who()].npc)


func _egg_scene(n: Dictionary) -> void:
	world.active = false
	if Game.state.flags.has("meteor_open"):  # it is already open: straight to the eggs
		dlg_after = func(): _egg_page(n)
		open_dialogue(n, _prologue("meteor_open"))
		return
	dlg_after = func():
		world.crack_meteor()
		await world.meteor_cracked
		dlg_after = func(): _egg_page(n)
		open_dialogue(n, _prologue("meteor_open"))
	open_dialogue(n, _prologue("meteor_found"))


func _egg_page(n: Dictionary) -> void:
	var page := _open_page("Choose your egg", "One of them is calling to you", func(): close_overlay())
	var group := ButtonGroup.new()
	var go := _cta("Choose an egg", func(): pass)
	go.disabled = true
	var chosen := [""]
	go.pressed.connect(func():
		if chosen[0] != "":
			_hatch(chosen[0], n))
	var eggs: Dictionary = Data.game.prologue.get("eggs", {})
	for sp in Data.game.starters:
		var info: Dictionary = Data.game.species[sp]
		var col := Data.nature_color(info.el)
		var pic := Portrait.new()
		pic.sp = sp
		pic.glow = col
		var card := _choice_card(pic, info.n, [[info.el, col, true], [info.get("type", ""), Pal.BUTTON, false]], str(eggs.get(sp, info.get("blurb", ""))), info.b, col, group)
		card.get_meta("btn").pressed.connect(func():
			chosen[0] = sp
			go.disabled = false
			go.get_meta("title").text = "Hatch %s" % info.n)
		page.list.add_child(card)
	page.foot.add_child(go)


func _hatch(sp: String, n: Dictionary) -> void:
	Game.hatch(sp)
	close_overlay(false)
	refresh_hud()
	world.active = false
	world.hatch_out(sp)  # it bursts out of its egg and hops down in front of the stone
	await world.beast_out
	await get_tree().create_timer(0.4).timeout
	dlg_after = func(): _crowd_reaction(sp)
	open_dialogue(n, _beast_lines(_prologue("hatched"), sp))


func _beast_lines(lines: Array, sp: String) -> Array:
	var out: Array = []
	for l in lines:
		out.append(String(l).replace("{beast}", String(Data.game.species[sp].n)))
	return out


## Everyone comes to see the new beast: nobody has ever seen one like it (owner). Then the other two
## eggs hatch, and those beasts run away out of the village.
func _crowd_reaction(sp: String) -> void:
	world.active = false
	var wait := 0.0
	while not world.crowd_arrived() and wait < 10.0:  # let the stragglers walk up
		await get_tree().process_frame
		wait += get_process_delta_time()
	world.crowd_snap()
	var b: Dictionary = world.hero_beast()
	if not b.is_empty():
		world.crowd_face(b.p)
	_say_chain(Data.game.prologue.get("crowd", []), sp, func():
		world.flee_eggs()
		await world.eggs_gone
		await get_tree().create_timer(0.5).timeout
		_say_chain(Data.game.prologue.get("fled", []), sp, func():
			world.stow_beast()
			await get_tree().create_timer(1.0).timeout
			dlg_after = func():
				world.gather_home()
				show_message("%s joined you! Wild beasts in the tall grass can fight you now." % Data.game.species[sp].n)
				if not is_instance_valid(overlay) and not is_instance_valid(battle):
					world.active = true
			open_dialogue({"id": "", "name": ""}, _beast_lines(_prologue("stowed"), sp))))


## Conversations one after another, each [villager id ("" for none), [lines]], then `done`.
func _say_chain(chain: Array, sp: String, done: Callable, i := 0) -> void:
	if i >= chain.size():
		done.call()
		return
	var id := String(chain[i][0])
	var who: Dictionary = world.npcs[id].npc if world.npcs.has(id) else {"id": "", "name": ""}
	if id != "" and not world.npcs.has(id):  # not on the map: skip them
		_say_chain(chain, sp, done, i + 1)
		return
	dlg_after = func(): _say_chain(chain, sp, done, i + 1)
	open_dialogue(who, _named(_beast_lines(chain[i][1], sp)))


# ---------- HUD ----------

func _build_hud() -> void:
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)
	var top := PanelContainer.new()
	top.position = Vector2(10, 10)
	top.add_theme_stylebox_override("panel", _style(Color(Pal.PANEL, 0.9), Pal.EDGE, 12))
	hud.add_child(top)
	var tv := VBoxContainer.new()
	top.add_child(tv)
	hud_top = _label("", 15)
	hud_top.autowrap_mode = TextServer.AUTOWRAP_OFF
	tv.add_child(hud_top)
	hud_counts = _label("", 13, Pal.TEXT_SOFT)
	hud_counts.autowrap_mode = TextServer.AUTOWRAP_OFF
	tv.add_child(hud_counts)
	var btns := HBoxContainer.new()
	btns.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btns.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	btns.offset_left = -10
	btns.offset_right = -10
	btns.offset_top = 10
	btns.add_theme_constant_override("separation", 6)
	hud.add_child(btns)
	btns.add_child(_btn("Beasts", open_party))
	btns.add_child(_btn("Bag", open_bag))
	btns.add_child(_btn("Hero", open_hero))
	btns.add_child(_btn("Save", func(): Game.save_game(); show_message("Saved ✓")))
	btns.add_child(_btn("Settings", open_settings))
	for b in btns.get_children():
		b.focus_mode = Control.FOCUS_NONE  # so Space / Enter never press them by accident
	# Big round action button, bottom right (the keyboard uses Space / E / Enter).
	action_btn = _btn("Talk", _on_action, Pal.EMBER, 76)
	action_btn.focus_mode = Control.FOCUS_NONE
	action_btn.custom_minimum_size = Vector2(104, 76)
	action_btn.add_theme_font_size_override("font_size", 19)
	for st in ["normal", "hover", "pressed"]:
		var sb: StyleBoxFlat = action_btn.get_theme_stylebox(st).duplicate()
		sb.set_corner_radius_all(38)
		sb.border_color = Pal.GOLD
		sb.set_border_width_all(3)
		action_btn.add_theme_stylebox_override(st, sb)
	action_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	action_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	action_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	action_btn.offset_right = -16
	action_btn.offset_bottom = -16
	action_btn.visible = false
	hud.add_child(action_btn)
	# Touch controls (a phone, or a touch device in the browser): an analogue stick on the
	# right, A (the action) and B (hold to run) on the left, A up and to the right of B.
	var touch := DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	if touch:
		camera.zoom = Vector2.ONE * MAP_ZOOM_TOUCH
		dpad = Joystick.new()
		world.tap_walk = false  # the owner moves with the stick only, not by tapping tiles
		world.stick = dpad  # the stick walks the hero freely (world.gd _free_move)
		dpad.visible = false
		hud.add_child(dpad)
		btn_b = TouchButton.new()
		btn_b.setup("B", Pal.BUTTON, 36.0)
		btn_b.visible = false
		hud.add_child(btn_b)
		btn_a = TouchButton.new()
		btn_a.setup("A", Pal.EMBER, 44.0)
		btn_a.visible = false
		btn_a.down.connect(_on_action)
		hud.add_child(btn_a)
		_layout_touch()
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# Leave room for the round action button; on touchscreens the controls sit higher up,
	# so the message box takes the whole width under them.
	panel.offset_left = 12
	panel.offset_right = -12 if dpad else -136
	panel.offset_bottom = -12
	panel.add_theme_stylebox_override("panel", _style(Color(Pal.PANEL, 0.92)))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	hud_msg = _label("", 15)
	panel.add_child(hud_msg)
	panel.visible = false


## Put a fixed-size control at the bottom left, `left` px from the left edge and `bottom` px up.
## Place the stick and the A and B buttons for the side chosen in Settings: by default the stick
## at the bottom right and the buttons at the bottom left (B in the corner, A up and in from it);
## with `stick_left` the other way round. The stick floats a little: its zone is a square round its
## resting spot in the corner.
func _layout_touch() -> void:
	if not dpad:
		return
	dpad.release()
	dpad.left = stick_left
	_place_bottom(dpad, Vector2(STICK_ZONE, STICK_ZONE), 16.0, 16.0 + TOUCH_LIFT, not stick_left)
	_place_bottom(btn_b, btn_b.size, 16.0, 16.0 + TOUCH_LIFT, stick_left)
	_place_bottom(btn_a, btn_a.size, 16.0 + 76.0, 16.0 + 62.0 + TOUCH_LIFT, stick_left)


## Anchor `c` (of size `sz`) at the bottom left, `side` px from the left edge, or at the bottom
## right, `side` px from the right edge; `bottom` px above the bottom edge.
func _place_bottom(c: Control, sz: Vector2, side: float, bottom: float, right: bool) -> void:
	c.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if right else Control.PRESET_BOTTOM_LEFT)
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_END
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if right:
		c.offset_right = -side
		c.offset_left = -side - sz.x
	else:
		c.offset_left = side
		c.offset_right = side + sz.x
	c.offset_bottom = -bottom
	c.offset_top = -bottom - sz.y


# ---------- Settings ----------

func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		stick_left = bool(cf.get_value("controls", "stick_left", false))


func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("controls", "stick_left", stick_left)
	cf.save(SETTINGS_PATH)


## The Settings card (HUD button): which side the stick and the A / B buttons go on
## (owner: "settings that can change the sides of joystick and buttons").
func open_settings() -> void:
	if is_instance_valid(battle):
		return
	var vb := _open_card("Settings")
	world.active = false
	vb.add_child(_label("Touch controls", 16, Pal.GOLD))
	vb.add_child(_label("Which side the stick goes on; the A and B buttons go on the other side.", 13, Pal.TEXT_SOFT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	for left in [false, true]:
		var on: bool = left == stick_left
		var b := _btn(("Stick left · A B right" if left else "Stick right · A B left") + ("  ✓" if on else ""),
			func():
				stick_left = left
				_save_settings()
				_layout_touch()
				open_settings(),
			Pal.EMBER if on else Pal.BUTTON, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	if not dpad:
		vb.add_child(_label("The stick and buttons show on phones and tablets.", 13, Pal.TEXT_DIM))
	# Day and night (daynight.gd): the clock runs on its own; these jump to a time of day.
	vb.add_child(_label("Time of day", 16, Pal.GOLD))
	vb.add_child(_label("It is %s. A whole day takes about 16 minutes; jump to:" % DayNight.clock_text(), 13, Pal.TEXT_SOFT))
	var times := HBoxContainer.new()
	times.add_theme_constant_override("separation", 8)
	vb.add_child(times)
	for pick in [["Morning", 8.0], ["Noon", 12.5], ["Evening", 18.6], ["Night", 22.5]]:
		var tb := _btn(pick[0], func():
			DayNight.set_hour(pick[1])
			Game.save_soon()
			open_settings(), Pal.BUTTON, 48)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		times.add_child(tb)


func show_message(text: String) -> void:
	hud_msg.text = text
	hud_msg.get_parent().visible = true
	msg_timer = 4.0


func refresh_hud() -> void:
	if not Game.state.has("hero"):
		return
	var s: Dictionary = Game.state
	var lead: Dictionary = Game.lead()
	if lead.is_empty():  # no beast yet: the hero himself
		var h := Game.hero()
		hud_top.text = "%s  ·  %s   HP %d/%d" % [h.name, Data.game.classes[h.cls].n, int(h.hp), Rules.hero_stat(h, 0, "")]
	else:
		hud_top.text = "%s  Lv %d   HP %d/%d" % [Rules.dname(lead), int(lead.lv), int(lead.hp), Rules.stat(lead, 0)]
	hud_counts.text = "Stones %d   Potions %d   Keys %d" % [int(s.stones), int(s.potions), int(s.keys)]


# ---------- menus ----------

func open_party() -> void:
	if is_instance_valid(battle):
		return
	var vb := _open_card("Your beasts")
	world.active = false
	var p := Game.party()
	if p.is_empty():
		vb.add_child(_label("No beasts yet. Elder Maren says one will find you when the time is right.", 15, Pal.TEXT_SOFT))
	for i in p.size():
		var d: Dictionary = p[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var pic := Portrait.new()
		pic.sp = d.sp
		pic.draw_scale = 0.45
		pic.custom_minimum_size = Vector2(100, 70)
		row.add_child(pic)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(_label("%s  Lv %d  ·  %s %s%s" % [Rules.dname(d), int(d.lv), Rules.nature_of(d), Rules.type_of(d), "  ·  lead" if i == 0 else ""], 16))
		info.add_child(_label("HP %d/%d   XP %d/%d   ATK %d  DEF %d  SPD %d" % [int(d.hp), Rules.stat(d, 0), int(d.xp), Rules.need(int(d.lv)), Rules.stat(d, 1), Rules.stat(d, 2), Rules.stat(d, 3)], 13, Pal.TEXT_SOFT))
		var mv: Array = []
		for k in d.moves:
			mv.append(Rules.move(k).n)
		info.add_child(_label("Moves: " + ", ".join(mv), 13, Pal.MANA_SOFT))
		if i > 0:
			info.add_child(_btn("Make lead", _make_lead.bind(i)))
		row.add_child(info)
		vb.add_child(row)


func _make_lead(i: int) -> void:
	var p := Game.party()
	var d = p[i]
	p.remove_at(i)
	p.insert(0, d)
	Game.save_game()
	refresh_hud()
	open_party()


func open_hero() -> void:
	if is_instance_valid(battle):
		return
	var h := Game.hero()
	var bond := Game.bond_sp()
	var vb := _open_card("Hero")
	world.active = false
	var row := HBoxContainer.new()
	var pic := Portrait.new()
	pic.pal = Rules.hero_palette(h)
	pic.cls = String(h.cls)
	pic.draw_scale = 2.0
	pic.custom_minimum_size = Vector2(80, 128)  # room for the mage's tall hat
	row.add_child(pic)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL  # without this the wrapping labels get no width
	info.add_child(_label("%s  ·  %s  Lv %d" % [h.name, Data.game.classes[h.cls].n, int(h.lv)], 18))
	info.add_child(_label("HP %d/%d   MP %d/%d   XP %d/%d" % [int(h.hp), Rules.hero_stat(h, 0, bond), int(h.mp), Rules.mp_max(h), int(h.xp), Rules.need(int(h.lv))], 13, Pal.TEXT_SOFT))
	info.add_child(_label("ATK %d   DEF %d   SPD %d" % [Rules.hero_stat(h, 1, bond), Rules.hero_stat(h, 2, bond), Rules.hero_stat(h, 3, bond)], 13, Pal.TEXT_SOFT))
	row.add_child(info)
	vb.add_child(row)
	vb.add_child(_label("Skills", 16, Pal.GOLD))
	if not Data.game.hero_skills.values().any(func(x): return x.c == h.cls):
		vb.add_child(_label("None yet: you have not been blessed.", 13, Pal.TEXT_DIM))
	for k in Data.game.hero_skills:
		var x: Dictionary = Data.game.hero_skills[k]
		if x.c != h.cls:
			continue
		var locked := int(x.lv) > int(h.lv)
		var cost := "%d MP" % int(x.mp) if int(x.mp) > 0 else "free"
		vb.add_child(_label("%s  (%s)  -  %s" % [x.n, "unlocks at Lv %d" % int(x.lv) if locked else cost, x.d], 13, Pal.TEXT_DIM if locked else Pal.TEXT))
	vb.add_child(_label("Gear worn", 16, Pal.GOLD))
	var worn: Array = []
	for sl in Data.game.hero_slots:
		var it: Dictionary = h.get("gear", {}).get(sl, {})
		if not it.is_empty():
			worn.append("%s: %s %s" % [Data.game.slot_names[sl], Rules.item_name(it), Rules.stars(it)])
	vb.add_child(_label("
".join(worn) if not worn.is_empty() else "Nothing yet.", 13, Pal.TEXT_SOFT))
	vb.add_child(_btn("Change gear in the Bag", open_bag))


# ---------- the Bag ----------

const SLOT_W := 150


func open_bag() -> void:
	if is_instance_valid(battle):
		return
	var vb := _open_card("Bag")
	world.active = false
	var st: Dictionary = Game.state
	vb.add_child(_label("Binding stones %d     Potions %d     Keys %d" % [int(st.stones), int(st.potions), int(st.keys)], 15))

	# potions
	vb.add_child(_section("Potions"))
	var hurt: Array = []
	for i in Game.party().size():
		var d: Dictionary = Game.party()[i]
		if int(d.hp) < Rules.stat(d, 0):
			hurt.append([Rules.dname(d), d, false])
	var h := Game.hero()
	if int(h.hp) < Rules.hero_stat(h, 0, Game.bond_sp()):
		hurt.append([h.name, h, true])
	if int(st.potions) <= 0:
		vb.add_child(_label("No potions. Wild beasts sometimes carry them, and Nyra hands some out.", 13, Pal.TEXT_DIM))
	elif hurt.is_empty():
		vb.add_child(_label("Everyone is at full health.", 13, Pal.TEXT_DIM))
	else:
		for x in hurt:
			var who: Dictionary = x[1]
			var mx: int = Rules.hero_stat(who, 0, Game.bond_sp()) if x[2] else Rules.stat(who, 0)
			vb.add_child(_btn("Use a potion on %s   (HP %d/%d, heals 50%%)" % [x[0], int(who.hp), mx], _use_potion.bind(who, x[2])))

	# materials
	vb.add_child(_section("Materials"))
	var mats: Array = []
	for el in st.mats:
		if int(st.mats[el]) > 0:
			mats.append("%s x%d" % [Data.game.mat_names[el], int(st.mats[el])])
	vb.add_child(_label(", ".join(mats) if not mats.is_empty() else "Nothing yet. Explore, or beat wild beasts that carry something.", 13, Pal.TEXT_SOFT if not mats.is_empty() else Pal.TEXT_DIM))

	# the hero's gear
	vb.add_child(_section("Your gear"))
	var bond := Game.bond_sp()
	vb.add_child(_label("%s  ·  %s Lv %d   HP %d  ATK %d  DEF %d  SPD %d" % [h.name, Data.game.classes[h.cls].n, int(h.lv), Rules.hero_stat(h, 0, bond), Rules.hero_stat(h, 1, bond), Rules.hero_stat(h, 2, bond), Rules.hero_stat(h, 3, bond)], 13, Pal.TEXT_SOFT))
	if bond != "":
		vb.add_child(_label("Gear matching the nature of the beast at your side (%s) counts x1.5." % Data.game.species[bond].el, 12, Pal.TEXT_DIM))
	for line in Rules.set_text(h.get("gear", {})):
		vb.add_child(_label(line, 12, Pal.GOOD))
	vb.add_child(_slot_grid(h, Data.game.hero_slots, true))

	# each beast's gear
	vb.add_child(_section("Beast gear"))
	for d in Game.party():
		vb.add_child(_label("%s  Lv %d  ·  %s %s   HP %d  ATK %d  DEF %d  SPD %d" % [Rules.dname(d), int(d.lv), Rules.nature_of(d), Rules.type_of(d), Rules.stat(d, 0), Rules.stat(d, 1), Rules.stat(d, 2), Rules.stat(d, 3)], 13, Pal.TEXT_SOFT))
		for line in Rules.set_text(d.get("gear", {})):
			vb.add_child(_label(line, 12, Pal.GOOD))
		vb.add_child(_slot_grid(d, Data.game.slots, false))

	# loose gear
	vb.add_child(_section("Gear in the bag"))
	if st.items.is_empty():
		vb.add_child(_label("Empty. Open chests and win duels to find gear.", 13, Pal.TEXT_DIM))
	for it in st.items:
		vb.add_child(_label("%s %s  (%s)\n%s" % [Rules.item_name(it), Rules.stars(it), Data.game.slot_names[it.k], Rules.item_desc(it)], 13, Data.nature_color(it.el).lightened(0.3)))


func _section(title: String) -> Label:
	var l := _label(title, 16, Pal.GOLD)
	return l


## A row of slot buttons for a beast or the hero; each shows what is worn and opens the picker.
func _slot_grid(who: Dictionary, slots: Array, is_hero: bool) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for sl in slots:
		var it: Dictionary = who.get("gear", {}).get(sl, {})
		var text := "%s\n%s" % [Data.game.slot_names[sl], "%s %s" % [Rules.item_name(it), Rules.stars(it)] if not it.is_empty() else "empty"]
		var tint := Data.nature_color(it.el).darkened(0.6) if not it.is_empty() else Pal.BUTTON
		var b := _btn(text, _pick_gear.bind(who, sl, is_hero), tint, 52)
		b.custom_minimum_size.x = SLOT_W
		b.add_theme_font_size_override("font_size", 13)
		b.clip_text = true
		grid.add_child(b)
	return grid


## Choose what goes in one slot: take off what is worn, or pick a fitting item from the bag.
func _pick_gear(who: Dictionary, sl: String, is_hero: bool) -> void:
	var name: String = who.name if is_hero else Rules.dname(who)
	var sp: String = Game.bond_sp() if is_hero else String(who.sp)
	var vb := _open_card("%s for %s" % [Data.game.slot_names[sl], name])
	world.active = false
	if is_hero and sp != "":
		vb.add_child(_label("Gear matching the nature of the beast at your side (%s) counts x1.5." % Data.game.species[sp].el, 12, Pal.TEXT_DIM))
	var cur: Dictionary = who.get("gear", {}).get(sl, {})
	if not cur.is_empty():
		vb.add_child(_btn("Take off %s %s\n%s" % [Rules.item_name(cur), Rules.stars(cur), Rules.item_desc(cur, sp)], func():
			Game.equip(who, sl, {}, is_hero)
			show_message("Took off %s." % Rules.item_name(cur))
			open_bag(), Pal.BAD.darkened(0.6), 56))
	var found := false
	for it in Game.state.items:
		if it.k != sl:
			continue
		found = true
		var matches: bool = sp != "" and it.el == Data.game.species[sp].el
		var tint := Data.nature_color(it.el).darkened(0.45 if matches else 0.65)
		var b := _btn("%s %s%s\n%s" % [Rules.item_name(it), Rules.stars(it), "   nature match!" if matches else "", Rules.item_desc(it, sp)], func():
			Game.equip(who, sl, it, is_hero)
			show_message("%s now wears %s." % [name, Rules.item_name(it)])
			open_bag(), tint, 56)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		vb.add_child(b)
	if not found and cur.is_empty():
		vb.add_child(_label("No %s in your bag yet." % String(Data.game.slot_names[sl]).to_lower(), 13, Pal.TEXT_DIM))
	vb.add_child(_btn("Back", open_bag))


func _use_potion(who: Dictionary, is_hero: bool) -> void:
	if int(Game.state.potions) <= 0:
		return
	var mx: int = Rules.hero_stat(who, 0, Game.bond_sp()) if is_hero else Rules.stat(who, 0)
	who.hp = mini(mx, int(who.hp) + ceili(mx * 0.5))
	Game.state.potions = int(Game.state.potions) - 1
	Game.save_game()
	refresh_hud()
	show_message("Healed %s." % (who.name if is_hero else Rules.dname(who)))
	open_bag()


# ---------- NPCs ----------

func _on_npc(n: Dictionary) -> void:
	if Game.state.flags.has("prologue") and n.get("prologue_at") != null:
		_ceremony(n)  # Elder Maren by the shrine
		return
	if n.id == _meteor_who() and Game.state.flags.has("blessed") and Game.party().is_empty() and world.star_down():
		_egg_scene(n)  # Selene by the fallen star: the eggs
		return
	if world.crowd_gathered() and world.in_crowd(n.id):  # everyone has come to see the fallen star
		var talk: Array = Data.game.prologue.get("crowd_talk", [])
		if not talk.is_empty():
			open_dialogue(n, _named(talk[randi() % talk.size()]))
			return
	if n.has("trainer") and n.trainer is Dictionary and Game.party().is_empty():
		var d: Dictionary = Data.game.get("dialogue", {}).get(n.id, {})
		open_dialogue(n, _named(d.prologue[randi() % d.prologue.size()]) if d.has("prologue") else _prologue("no_beast_duel"))
		return
	# A trainer you have beaten does not fight again (owner): they just talk, like any villager.
	if n.has("trainer") and n.trainer is Dictionary and not Game.state.flags.has("won_" + String(n.id)):
		var lead := Game.lead()
		# Trainers have a fixed level (world.json); "dl" (lead level + dl) is the old scaling rule.
		var lv: int = int(n.trainer.lv) if n.trainer.has("lv") else clampi(int(lead.lv) + int(n.trainer.get("dl", 0)), 4, 30)
		var vb := _open_card(n.name)
		world.active = false
		var lines: Array = Data.game.duel_intro[n.id]
		for l in lines:
			vb.add_child(_label(l, 15))
		vb.add_child(_label("Their beast: %s Lv %d (%s %s)" % [Data.game.species[n.trainer.sp].n, lv, Data.game.species[n.trainer.sp].el, Data.game.species[n.trainer.sp].get("type", "Dragon")], 14, Pal.GOLD))
		if n.has("prize"):
			var prize: Dictionary = n.prize
			vb.add_child(_label("Prize: %s %s" % [Rules.item_name(prize), Rules.stars(prize)], 14, Pal.GOOD))
		vb.add_child(_btn("Duel!", func(): _start_battle_trainer(n, Rules.make_dragon(n.trainer.sp, lv))))
		vb.add_child(_btn("Not now", close_overlay))
		return
	open_dialogue(n, _lines_for(n))


## What a villager says this time: their first-meeting lines once, then one of their chats
## (never the same one twice in a row). Lines live in game_data.json "dialogue".
func _lines_for(n: Dictionary) -> Array:
	return _named(_lines_pick(n))


func _lines_pick(n: Dictionary) -> Array:
	var d: Dictionary = Data.game.get("dialogue", {}).get(n.id, {})
	var flags: Dictionary = Game.state.flags
	if flags.has("prologue") and d.has("prologue"):  # before the blessing everyone knows him
		return d.prologue[randi() % d.prologue.size()]
	if d.has("first") and not flags.has("met_" + String(n.id)):
		flags["met_" + String(n.id)] = true
		Game.save_soon()
		return d.first
	var pool: Array = d.get("chat", []).duplicate()
	if d.get("tips", false) or pool.is_empty():
		for tip in Data.game.tips:
			pool.append([tip])
	var last: int = last_chat.get(n.id, -1)
	var i := randi() % pool.size()
	if pool.size() > 1 and i == last:
		i = (i + 1) % pool.size()
	last_chat[n.id] = i
	return pool[i]


# ---------- dialogue box ----------

func _build_dialogue() -> void:
	dlg_panel = PanelContainer.new()
	dlg_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dlg_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# Room for the round action button on the right; on touchscreens the controls sit higher up,
	# so the dialogue box takes the whole width under them.
	dlg_panel.offset_left = 12
	dlg_panel.offset_right = -12 if dpad else -136
	dlg_panel.offset_bottom = -12
	dlg_panel.custom_minimum_size = Vector2(0, 112)
	dlg_panel.add_theme_stylebox_override("panel", _style(Color(Pal.PANEL, 0.96), Pal.GOLD, 14))
	dlg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(dlg_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	dlg_panel.add_child(vb)
	dlg_name = _label("", 16, Pal.GOLD)
	vb.add_child(dlg_name)
	dlg_text = _label("", 17)
	dlg_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(dlg_text)
	dlg_hint = _label("", 12, Pal.TEXT_DIM)
	dlg_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vb.add_child(dlg_hint)
	dlg_panel.visible = false


func dialogue_open() -> bool:
	return dlg_panel.visible


func open_dialogue(n: Dictionary, lines: Array) -> void:
	dlg_npc = n
	dlg_lines = lines
	dlg_i = 0
	world.active = false
	world.begin_talk(n.id)
	hud_msg.get_parent().visible = false
	dlg_panel.visible = true
	_show_dialogue_line()


func _show_dialogue_line() -> void:
	dlg_name.text = dlg_npc.name
	dlg_name.visible = dlg_npc.name != ""
	dlg_text.text = dlg_lines[dlg_i]
	dlg_hint.text = "▸ next" if dlg_i < dlg_lines.size() - 1 else "▸ done"


func _dialogue_next() -> void:
	dlg_i += 1
	if dlg_i < dlg_lines.size():
		_show_dialogue_line()
		return
	dlg_panel.visible = false
	world.end_talk()
	if dlg_after.is_valid():
		var after := dlg_after
		dlg_after = Callable()
		after.call()
		return
	if not is_instance_valid(overlay) and not is_instance_valid(battle):
		world.active = true
	if dlg_npc.get("id", "") == "healer":
		Game.heal_all()
		if int(Game.state.potions) < 2:
			Game.state.potions = 2
		Game.save_game()
		refresh_hud()
		show_message("%s: There. Rested and ready! (potions topped up to 2)" % dlg_npc.name)


## The on-screen action button: next line in a conversation, otherwise use what is in front.
func _on_action() -> void:
	if dialogue_open():
		_dialogue_next()
	else:
		world.interact()


func _unhandled_input(event: InputEvent) -> void:
	if not dialogue_open():
		return
	var tap: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if event.is_action_pressed("interact") or tap:
		_dialogue_next()
		get_viewport().set_input_as_handled()


# ---------- going through doors ----------

var fade_rect: ColorRect


## Fade to black, switch area, fade back in.
func _fade() -> ColorRect:
	if not is_instance_valid(fade_rect):
		fade_rect = ColorRect.new()
		fade_rect.color = Pal.SHADE
		fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui.add_child(fade_rect)
	ui.move_child(fade_rect, -1)
	return fade_rect


func _travel(area: String, spawn: Vector2i, face: Vector2i) -> void:
	_fade()
	world.active = false
	fade_rect.modulate.a = 0.0
	fade_rect.visible = true
	var tw := create_tween()
	tw.tween_property(fade_rect, "modulate:a", 1.0, 0.22)
	await tw.finished
	world.enter_area(area, spawn, face)
	camera.position = world.player_screen_pos()
	camera.reset_smoothing()
	refresh_hud()
	var tw2 := create_tween()
	tw2.tween_property(fade_rect, "modulate:a", 0.0, 0.22)
	await tw2.finished
	fade_rect.visible = false
	if not is_instance_valid(overlay) and not dialogue_open() and not is_instance_valid(battle):
		world.active = true
	_prologue_tick()


# ---------- battles ----------

func _on_encounter() -> void:
	_open_battle()
	battle.setup_wild(world.px, world.py)


## A trainer spotted the hero and walked up: their challenge, then the duel, no way out.
func _on_ambush(n: Dictionary) -> void:
	if not (n.has("trainer") and n.trainer is Dictionary):
		_messenger(n)
		return
	var lv: int = int(n.trainer.lv) if n.trainer.has("lv") else clampi(int(Game.lead().lv) + int(n.trainer.get("dl", 0)), 4, 30)
	var lines: Array = Data.game.get("duel_ambush", {}).get(n.id, Data.game.duel_intro[n.id]).duplicate()
	lines.append("(%s sends out %s, Lv %d!)" % [n.name, Data.game.species[n.trainer.sp].n, lv])
	dlg_after = func(): _start_battle_trainer(n, Rules.make_dragon(n.trainer.sp, lv))
	open_dialogue(n, lines)


func _start_battle_trainer(n: Dictionary, foe: Dictionary) -> void:
	if Game.state.flags.has("won_" + String(n.id)):  # never the same trainer twice
		close_overlay()
		world.active = true
		return
	_open_battle()
	battle.setup_trainer(n, foe)


func _open_battle() -> void:
	battle = Battle.new()
	close_overlay()
	world.active = false
	world.visible = false  # the battle covers the screen; do not draw the island behind it
	hud.visible = false
	battle_layer.add_child(battle)
	battle.finished.connect(_on_battle_end)


func _on_battle_end(result: String) -> void:
	if result == "lose":
		Game.heal_all()
		Game.state.area = Data.OUTDOOR  # shrines are outdoors
		var sh: Dictionary = Data.shrine(int(Game.state.last_shrine))
		world.teleport(int(sh.rx), int(sh.ry))
		camera.position = world.player_screen_pos()
		camera.reset_smoothing()
	if battle.trainer != "" and battle.npc.has("id"):
		world.npc_go_home(battle.npc.id)
	battle.queue_free()
	battle = null
	world.cooldown = 3
	Game.save_game()
	world.visible = true
	hud.visible = true
	world.active = true
	refresh_hud()
	show_message("You wake up at the shrine, rested." if result == "lose" else "Saved ✓")
