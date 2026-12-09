extends Node2D
## Root scene: title screen and new-game picks, the overworld with its HUD and menus,
## and switching to battles and back.
const Pal := preload("res://scripts/palette.gd")  # the game's colours

const World := preload("res://scripts/world.gd")
const Battle := preload("res://scripts/battle.gd")
const Portrait := preload("res://scripts/portrait.gd")
const Beast3D := preload("res://scripts/beast3d.gd")
const Rules := preload("res://scripts/rules.gd")
const DPad := preload("res://scripts/dpad.gd")
const TouchButton := preload("res://scripts/touch_button.gd")
## How far the touch controls sit above the bottom edge (owner: raised to where the thumbs rest,
## about a sixth of a phone screen up), leaving the bottom free for the message and dialogue boxes.
const TOUCH_LIFT := 220.0
const MAP_ZOOM_TOUCH := 1.5  # the map camera's zoom on phones (owner: "can we make more zoom?"); 1 on a computer
var _warmed := false  # the starters 3D views were drawn once (_warm_models)
const TAP_GUARD := 0.3  # seconds a new card ignores taps after it shows (_guard_taps)

var world
var camera: Camera2D
var ui: CanvasLayer
var hud: Control
var hud_top: Label
var hud_counts: Label
var hud_msg: Label
var action_btn: Button  # the on-screen action button (Talk / Open / Pick up / Pray / Next)
var dpad: DPad  # the on-screen cross pad, bottom right (phones and touchscreens only)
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
	world = World.new()
	add_child(world)
	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	add_child(camera)
	camera.make_current()
	ui = CanvasLayer.new()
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
	camera.position = world.player_screen_pos()
	camera.reset_smoothing()
	show_title()


func _process(delta: float) -> void:
	camera.position = world.player_screen_pos()
	# The action button shows only when something usable is right in front of the hero.
	var label: String = "Next" if dialogue_open() else (world.action_label() if world.active and not is_instance_valid(overlay) else "")
	world.talking = dialogue_open()
	if dpad:
		# Touch controls: the cross pad and B while walking; A also in a conversation (Next).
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
	scroll.custom_minimum_size = Vector2(0, minf(560, get_viewport_rect().size.y - 60))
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
	_guard_taps(overlay)
	return vb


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
	# builds the shaders for it (about 1.5 s on the beast page). Draw the starters once now,
	# off screen, so that happens on the title (New game says Loading... meanwhile).
	if _warmed:
		return
	await get_tree().process_frame  # let the title show first
	var views: Array = []
	for sp in Data.game.starters:
		var path := str(Data.game.species[sp].get("model", ""))
		if path == "" or not ResourceLoader.exists(path):
			continue
		var v = Beast3D.new()
		add_child(v)
		v.setup(sp, path, false, true, {})
		v.set_meta("key", sp)
		views.append(v)
	for i in 3:
		await get_tree().process_frame
	# keep them for the beast page (portrait.gd takes them), not drawing meanwhile
	for v in views:
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		Beast3D.spare[v.sp] = v
	_warmed = true


func close_overlay() -> void:
	if is_instance_valid(overlay):
		overlay.queue_free()
	overlay = null
	if world and Game.state.has("hero") and not is_instance_valid(battle):
		world.active = true


# ---------- title and new game ----------

func show_title() -> void:
	world.active = false
	hud.visible = false
	var vb := _open_card("Dragonbound", false)
	world.active = false
	vb.add_child(_label("An isometric beast-taming adventure. Bind wild beasts, fight beside them, and explore the isle.", 15, Pal.TEXT_SOFT))
	var buttons: Array[Button] = []
	if Game.load_game():
		var lead: Dictionary = Game.lead()
		buttons.append(_btn("Continue  (%s, %s Lv %d)" % [Game.hero().name, Rules.dname(lead), int(lead.lv)], _continue))
	buttons.append(_btn("New game", _pick_starter))
	var texts: Array[String] = []
	for b in buttons:
		vb.add_child(b)
		texts.append(b.text)
		b.disabled = true
		b.text = "Loading…"
	await _warm_models()
	for i in buttons.size():
		if is_instance_valid(buttons[i]):
			buttons[i].disabled = false
			buttons[i].text = texts[i]


func _continue() -> void:
	close_overlay()
	_start_play()


func _pick_starter() -> void:
	var vb := _open_card("Choose your first beast", false)
	world.active = false
	for sp in Data.game.starters:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var pic := Portrait.new()
		pic.sp = sp
		pic.draw_scale = 0.55
		pic.custom_minimum_size = Vector2(120, 86)
		row.add_child(pic)
		var info: Dictionary = Data.game.species[sp]
		var b := _btn("%s\n%s nature · %s" % [info.n, info.el, info.get("type", "Dragon")], _pick_class.bind(sp), Data.nature_color(info.el).darkened(0.62), 72)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_child(b)
		vb.add_child(row)


func _pick_class(starter: String) -> void:
	var vb := _open_card("Who are you?", false)
	world.active = false
	vb.add_child(_label("You fight beside your beasts. Choose your name and class:", 15, Pal.TEXT_SOFT))
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "Your name"
	name_edit.max_length = 12
	name_edit.custom_minimum_size = Vector2(0, 40)
	vb.add_child(name_edit)
	for cls in Data.game.classes:
		var c: Dictionary = Data.game.classes[cls]
		var row := HBoxContainer.new()
		var pic := Portrait.new()
		pic.pal = Data.game.hero_palettes[cls]
		pic.cls = cls  # a class with a 3D model (the Mage) shows the model
		pic.draw_scale = 1.6
		pic.custom_minimum_size = Vector2(70, 84)
		row.add_child(pic)
		var b := _btn("%s\n%s" % [c.n, c.d], func(): _new_game(starter, cls, name_edit.text), Pal.WOOD_LIGHT, 72)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(b)
		vb.add_child(row)


func _new_game(starter: String, cls: String, hero_name: String) -> void:
	Game.new_game(starter, cls, hero_name)
	close_overlay()
	_start_play()
	show_message("Welcome, %s! Walk with the cross pad or the arrow keys / WASD. Face a villager, chest, shrine or pickup and press A (or Space / E). Emberhold and its castle are down-right of here." % Game.hero().name)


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
	# Touch controls (a phone, or a touch device in the browser): the classic cross pad on the
	# right, A (the action) and B (hold to run) on the left, A up and to the right of B.
	var touch := DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	if touch:
		camera.zoom = Vector2.ONE * MAP_ZOOM_TOUCH
		dpad = DPad.new()
		world.tap_walk = false  # the owner moves with the pad only, not by tapping tiles
		dpad.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		dpad.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		dpad.grow_vertical = Control.GROW_DIRECTION_BEGIN
		dpad.offset_right = -16
		dpad.offset_left = -16 - DPad.SIZE
		dpad.offset_bottom = -16 - TOUCH_LIFT
		dpad.offset_top = -16 - TOUCH_LIFT - DPad.SIZE
		dpad.visible = false
		hud.add_child(dpad)
		btn_b = TouchButton.new()
		btn_b.setup("B", Pal.BUTTON, 36.0)
		_place_bottom_left(btn_b, 16.0, 16.0 + TOUCH_LIFT)
		hud.add_child(btn_b)
		btn_a = TouchButton.new()
		btn_a.setup("A", Pal.EMBER, 44.0)
		_place_bottom_left(btn_a, 16.0 + 76.0, 16.0 + 62.0 + TOUCH_LIFT)
		btn_a.down.connect(_on_action)
		hud.add_child(btn_a)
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
func _place_bottom_left(c: Control, left: float, bottom: float) -> void:
	c.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN
	c.offset_left = left
	c.offset_right = left + c.size.x
	c.offset_bottom = -bottom
	c.offset_top = -bottom - c.size.y
	c.visible = false


func show_message(text: String) -> void:
	hud_msg.text = text
	hud_msg.get_parent().visible = true
	msg_timer = 4.0


func refresh_hud() -> void:
	if not Game.state.has("hero"):
		return
	var s: Dictionary = Game.state
	var lead: Dictionary = Game.lead()
	hud_top.text = "%s  Lv %d   HP %d/%d" % [Rules.dname(lead), int(lead.lv), int(lead.hp), Rules.stat(lead, 0)]
	hud_counts.text = "Stones %d   Potions %d   Keys %d" % [int(s.stones), int(s.potions), int(s.keys)]


# ---------- menus ----------

func open_party() -> void:
	if is_instance_valid(battle):
		return
	var vb := _open_card("Your beasts")
	world.active = false
	var p := Game.party()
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
	var d: Dictionary = Data.game.get("dialogue", {}).get(n.id, {})
	var flags: Dictionary = Game.state.flags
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
func _travel(area: String, spawn: Vector2i, face: Vector2i) -> void:
	if not is_instance_valid(fade_rect):
		fade_rect = ColorRect.new()
		fade_rect.color = Pal.SHADE
		fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui.add_child(fade_rect)
	ui.move_child(fade_rect, -1)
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


# ---------- battles ----------

func _on_encounter() -> void:
	_open_battle()
	battle.setup_wild(world.px, world.py)


## A trainer spotted the hero and walked up: their challenge, then the duel, no way out.
func _on_ambush(n: Dictionary) -> void:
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
