extends Control
## Turn-based battle: your dragon and your hero against one wild dragon (or a pack, one after another),
## or a trainer's dragon. Ported from the HTML version's battle code.
const Pal := preload("res://scripts/palette.gd")  # the game's colours

signal finished(result: String)  # "win", "run", "lose"

const Rules := preload("res://scripts/rules.gd")
const Art := preload("res://scripts/art.gd")
const D := preload("res://scripts/data.gd")
const Beast3D := preload("res://scripts/beast3d.gd")

## Pixels per metre for 3D beast models at scale 1 (sized to match the drawn beasts).
const MODEL_PX_PER_M := 80.0
const HERO_SCALE := 0.95  # the hero model next to the beasts (1 = same pixels per metre)
var models := {}  # "me" / "en" -> Beast3D view, for species that have a 3D model

var enemy: Dictionary
var queue: Array = []
var trainer := ""
var npc: Dictionary = {}
var idx := 0
var busy := true
var fxs: Array = []
var proj: Dictionary = {}
var cry := 0
var barrier := 0
var guard := 0
var captured := false
var pend := ""
var fade := 1.0
var t := 0.0
var shown := {}  # smoothed HP bars

var panel: PanelContainer
var log_label: Label
var menu: GridContainer
const HORIZON_TALL := 0.4  # where the sky meets the field, as a share of the arena height (tall screens)
const HORIZON_WIDE := 0.555
const TALL_ZOOM := 1.25  # beasts and hero drawn bigger on a tall screen, which has room for them
const BTN_H := 84.0  # the menu buttons' height (owner: "the battle view button bigger")
var rng := RandomNumberGenerator.new()


# ---------- setup ----------

func setup_wild(px: int, py: int, count := 0) -> void:
	rng.randomize()
	var n := count
	if n <= 0:
		n = 1 if rng.randf() < 0.72 else (2 if rng.randf() < 0.72 else 3)
	enemy = pick_wild(px, py)
	for i in n - 1:
		queue.append(pick_wild(px, py))
	_begin("A pack of %d wild beasts appears! %s leads the way!" % [n, Rules.dname(enemy)] if n > 1 else "A wild %s appears!" % Rules.dname(enemy))


func setup_trainer(npc_data: Dictionary, foe: Dictionary) -> void:
	rng.randomize()
	npc = npc_data
	trainer = npc_data.name
	enemy = foe
	_begin("%s challenges you to a duel!" % trainer)


func _begin(intro: String) -> void:
	idx = 0
	for i in Game.party().size():
		if int(Game.party()[i].hp) > 0:
			idx = i
			break
	_build_ui()
	log_msg(intro)
	set_menu("")
	await sleep(1.3)
	busy = false
	set_menu("main")
	log_msg("What will %s do?" % Rules.dname(cur()))


func pick_wild(px: int, py: int) -> Dictionary:
	var start: Dictionary = Data.world.start
	var zone := Vector2(px - int(start.x), py - int(start.y)).length()
	# The area decides which species live here and at what levels (world.json "wild");
	# levels are fixed and do not follow your lead beast.
	var wild: Dictionary = Data.world.get("wild", {})
	var lv_range: Array = wild.get("lv", [3, 5])
	var lv := rng.randi_range(int(lv_range[0]), int(lv_range[1]))
	var water := 0
	var trees := 0
	var rocks := 0
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var tl := Data.tile(px + dx, py + dy)
			if tl == D.T.WATER:
				water += 1
			elif tl == D.T.TREE:
				trees += 1
			elif tl == D.T.ROCK:
				rocks += 1
	var boost := {
		"Water": 3.0 if water >= 4 else 1.0, "Forest": 2.5 if trees >= 4 else 1.0, "Poison": 2.0 if trees >= 4 else 1.0,
		"Earth": 2.5 if rocks >= 1 else 1.0, "Dark": 3.0 if zone > 14 else 1.0, "Ghost": 3.0 if zone > 14 else 1.0,
		"Death": 3.0 if zone > 14 else 1.0, "Light": 2.5 if zone < 10 else 1.0, "Physical": 2.0 if zone < 10 else 1.0,
		"Wind": 2.5 if trees <= 1 and water <= 1 else 1.0,
	}
	var table: Dictionary = wild.get("species", {})
	var ids: Array = table.keys() if not table.is_empty() else Data.game.species.keys()
	var weights: Array = []
	var total := 0.0
	for id in ids:
		var base_w: float = float(table[id]) if not table.is_empty() else float(Data.game.species[id].w)
		var w := base_w * float(boost.get(Data.game.species[id].el, 1.0))
		weights.append(w)
		total += w
	var r := rng.randf() * total
	var chosen: String = ids[0]
	for i in ids.size():
		r -= weights[i]
		if r <= 0:
			chosen = ids[i]
			break
	var d := Rules.make_dragon(chosen, lv)
	var hr := rng.randf()
	if hr < 0.5:
		if hr < 0.11 + minf(0.08, zone / 250.0):
			d.held = {"t": "key"}
		elif hr < 0.22:
			d.held = {"t": "potion"}
		else:
			d.held = {"t": "mat", "el": Rules.nature_of(d)}
	return d


# ---------- helpers ----------

func cur() -> Dictionary:
	return Game.party()[idx]


func hero() -> Dictionary:
	return Game.hero()


func hname() -> String:
	return hero().get("name", "Hero")


func hs(i: int) -> int:
	return Rules.hero_stat(hero(), i, cur().sp)


func bm(d: Dictionary, i: int) -> float:
	return float(d.get("bm", {}).get(str(i), 1.0))


func sleep(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func log_msg(m: String) -> void:
	log_label.text = m


func fx(who: String, kind: String, dur: float) -> void:
	fxs.append({"who": who, "kind": kind, "t0": t, "dur": dur})
	if who == "hero" and models.get("hero") != null:  # the hero's 3D model acts it out (hero_rig.py clips)
		models["hero"].act({"lunge": "Attack", "hit": "Hit", "faint": "Death"}.get(kind, ""))


## The hero's 3D model plays a clip (hero_rig.py), or alt if it has no such clip.
func hero_anim(clip: String, alt := "") -> void:
	var v = models.get("hero")
	if v == null or v.anim == null or int(hero().hp) <= 0:
		return
	v.act(clip if v.anim.has_animation(clip) or alt == "" else alt)


func an(d: Dictionary, side: String) -> String:
	return ("Wild " if side == "en" and trainer == "" else "") + Rules.dname(d)


# ---------- UI ----------

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fit()
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Pal.PANEL, 0.97)
	sb.border_color = Pal.EDGE
	sb.border_width_top = 3
	sb.corner_radius_top_left = 18
	sb.corner_radius_top_right = 18
	sb.set_content_margin_all(14)
	sb.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	log_label = Label.new()
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_label.custom_minimum_size = Vector2(0, 52)
	log_label.add_theme_font_size_override("font_size", 20)
	log_label.add_theme_color_override("font_color", Pal.TEXT)
	vb.add_child(log_label)
	menu = GridContainer.new()
	menu.columns = 2
	menu.add_theme_constant_override("h_separation", 10)
	menu.add_theme_constant_override("v_separation", 10)
	vb.add_child(menu)


## A big two-line menu button (owner: the battle buttons were too small on a phone): the title
## large, the detail under it smaller and softer, a darker lip at the bottom that flattens when
## pressed.
func _button(title: String, sub: String, cb: Callable, disabled := false, tint := Pal.BUTTON) -> void:
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, BTN_H if sub != "" else BTN_H - 18)
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "disabled"]:
		var s := StyleBoxFlat.new()
		s.bg_color = tint.lightened(0.1) if st == "hover" else (tint.darkened(0.35) if st == "disabled" else tint)
		s.border_color = tint.darkened(0.45) if st != "disabled" else tint.darkened(0.55)
		s.set_border_width_all(0)
		s.border_width_bottom = 2 if st == "pressed" else 5
		s.set_corner_radius_all(14)
		s.set_content_margin_all(0)
		if st == "pressed":
			s.expand_margin_top = -3
		b.add_theme_stylebox_override(st, s)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 16
	box.offset_right = -10
	box.offset_bottom = -4
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.modulate.a = 0.45 if disabled else 1.0
	b.add_child(box)
	var tl := Label.new()
	tl.text = title
	tl.add_theme_font_size_override("font_size", 21)
	tl.add_theme_color_override("font_color", Pal.TEXT)
	tl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	tl.add_theme_constant_override("shadow_offset_y", 2)
	tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tl)
	if sub != "":
		var sl := Label.new()
		sl.text = sub
		sl.add_theme_font_size_override("font_size", 14)
		sl.add_theme_color_override("font_color", Pal.TEXT_SOFT)
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sl.max_lines_visible = 2
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(sl)
	b.pressed.connect(cb)
	menu.add_child(b)


func set_menu(kind: String) -> void:
	for c in menu.get_children():
		c.queue_free()
	menu.columns = 4 if size.x > 760 and size.x > size.y * 1.2 else 2  # one row on a wide screen
	if kind == "":
		return
	var h := hero()
	var me := cur()
	match kind:
		"main":
			_button("Fight", "Choose a move", set_menu.bind("fight"), false, Pal.EMBER.darkened(0.2))
			_button("Items", "Stones %d · Potions %d" % [Game.state.stones, Game.state.potions], set_menu.bind("items"))
			var alive := Game.party().filter(func(d): return int(d.hp) > 0).size()
			_button("Beasts", "Switch fighter", set_menu.bind("switch"), alive < 2)
			_button("Flee", "Not in a duel" if trainer != "" else "Try to escape", do_turn.bind({"t": "run"}), trainer != "")
		"items":
			var full := Game.party().size() >= 6
			var bind_sub := "Not in a duel" if trainer != "" else ("You have 6 beasts" if full else "%d stones left" % Game.state.stones)
			_button("Bind", bind_sub, do_turn.bind({"t": "bind"}), trainer != "" or int(Game.state.stones) <= 0 or full)
			_button("Potion on %s" % Rules.dname(me), "Heal 50%% · %d left" % Game.state.potions, do_turn.bind({"t": "potion", "w": "me"}), int(Game.state.potions) <= 0 or int(me.hp) >= Rules.stat(me, 0))
			_button("Potion on %s" % hname(), "Heal 50%% · %d left" % Game.state.potions, do_turn.bind({"t": "potion", "w": "hero"}), int(Game.state.potions) <= 0 or int(h.hp) <= 0 or int(h.hp) >= hs(0))
			_button("Back", "", set_menu.bind("main"))
		"fight":
			for k in me.moves:
				var m := Rules.move(k)
				var e := Data.eff(m.el, Rules.nature_of(enemy))
				var tag := ""
				if not (m.has("heal") or m.has("buff")):
					if e >= 2:
						tag = " · ×2 strong"
					elif e == 0:
						tag = " · ×0 no effect"
					elif e <= 0.25:
						tag = " · ×¼ barely"
					elif e < 1:
						tag = " · ×½ weak"
				_button(m.n, "%s · %s%s" % [m.el, Rules.move_text(m), tag], _pick_move.bind(k), false, Data.nature_color(m.el).darkened(0.65))
			_button("Back", "", set_menu.bind("main"))
		"hero":
			for k in Data.game.hero_skills:
				var x: Dictionary = Data.game.hero_skills[k]
				if x.c != h.cls or int(x.lv) > int(h.lv):
					continue
				var cost := "%d MP" % int(x.mp) if int(x.mp) > 0 else "Free"
				_button(x.n, "%s · %s" % [cost, x.d], do_turn.bind({"t": "move", "m": pend, "h": k}), int(h.mp) < int(x.mp), Pal.WOOD_LIGHT)
			_button("Rest", "+6 MP, heal 10% HP", do_turn.bind({"t": "move", "m": pend, "h": "rest"}))
			_button("Back", "", set_menu.bind("fight"))
		"switch", "forced":
			for i in Game.party().size():
				var d: Dictionary = Game.party()[i]
				if i == idx or int(d.hp) <= 0:
					continue
				_button("%s Lv %d" % [Rules.dname(d), int(d.lv)], "%s · HP %d/%d" % [Rules.nature_of(d), int(d.hp), Rules.stat(d, 0)], _choose_dragon.bind(i, kind == "forced"), false, Data.nature_color(Rules.nature_of(d)).darkened(0.65))
			if kind == "switch":
				_button("Back", "", set_menu.bind("main"))


signal forced_pick(i: int)


func _choose_dragon(i: int, forced: bool) -> void:
	if forced:
		forced_pick.emit(i)
	else:
		do_turn({"t": "switch", "i": i})


func _pick_move(k: String) -> void:
	if int(hero().hp) > 0:
		pend = k
		set_menu("hero")
		log_msg("What will %s do? (MP %d/%d)" % [hname(), int(hero().mp), Rules.mp_max(hero())])
	else:
		do_turn({"t": "move", "m": k})


# ---------- turn logic ----------

func ai(en: Dictionary, me: Dictionary) -> String:
	var best: String = en.moves[0]
	var bs := -1.0
	for k in en.moves:
		var m := Rules.move(k)
		var s := 0.0
		if m.has("heal"):
			s = 120.0 if float(en.hp) / Rules.stat(en, 0) < 0.4 else 0.0
		elif m.has("buff"):
			s = 20.0
		else:
			s = float(m.p) * Data.eff(m.el, Rules.nature_of(me)) * (1.25 if Rules.nature_of(en) == m.el else 1.0) * float(m.a) / 100.0
		s *= 0.7 + rng.randf() * 0.6
		if s > bs:
			bs = s
			best = k
	return best


func apply_fx(a: Dictionary, target: Dictionary, f: String, a_name: String) -> void:
	var i: int = {"atk": 1, "def": 2, "spd": 3}[f.substr(0, 3)]
	var up := f.ends_with("+")
	if not target.has("bm"):
		target.bm = {}
	var v := bm(target, i)
	var nv := clampf(v * 1.25 if up else v * 0.8, 0.5, 2.0)
	var who := a_name if target == a else ("Wild " if target == enemy and trainer == "" else "") + Rules.dname(target)
	var sn: String = ["", "Attack", "Defense", "Speed"][i]
	if is_equal_approx(nv, v):
		log_msg("%s's %s won't go any %s!" % [who, sn, "higher" if up else "lower"])
	else:
		target.bm[str(i)] = nv
		log_msg("%s's %s %s!" % [who, sn, "rose" if up else "fell"])
	await sleep(0.85)


func use_move(a: Dictionary, d: Dictionary, k: String, side: String) -> void:
	var m := Rules.move(k)
	var other := "en" if side == "me" else "me"
	var a_name := an(a, side)
	log_msg("%s used %s!" % [a_name, m.n])
	if m.has("buff"):
		fx(side, "glow", 0.7)
		await sleep(0.7)
		await apply_fx(a, a, m.buff, a_name)
		return
	if m.has("heal"):
		fx(side, "glow", 0.7)
		await sleep(0.7)
		var mx := Rules.stat(a, 0)
		a.hp = mini(mx, int(a.hp) + maxi(1, floori(mx * float(m.heal))))
		log_msg("%s recovered health." % a_name)
		await sleep(0.8)
		return
	fx(side, "lunge", 0.38)
	proj = {"from": side, "to": other, "col": Data.nature_color(m.el), "t0": t + 0.12, "dur": 0.32}
	await sleep(0.47)
	if rng.randf() * 100.0 > float(m.a):
		log_msg("%s's attack missed!" % a_name)
		await sleep(0.85)
		return
	var e := Data.eff(m.el, Rules.nature_of(d))
	if e == 0.0:
		await sleep(0.3)
		log_msg("It doesn't affect %s at all!" % Rules.dname(d))
		await sleep(0.9)
		return
	var stab := 1.25 if Rules.nature_of(a) == m.el else 1.0
	var crit := 1.5 if rng.randf() < 0.06 else 1.0
	var mult := e * stab * crit * (0.85 + rng.randf() * 0.15)
	if side == "me":
		mult *= Rules.set_dmg(a.get("gear", {}), m.el) * (1.3 if cry > 0 else 1.0)
	elif barrier > 0:
		mult *= 0.6
	var raw := (2.0 * int(a.lv) / 5.0 + 2.0) * float(m.p) * Rules.stat(a, 1) * bm(a, 1) / (Rules.stat(d, 2) * bm(d, 2)) / 50.0 + 2.0
	var dmg := maxi(1, floori(raw * mult))
	d.hp = maxi(0, int(d.hp) - dmg)
	fx(other, "hit", 0.42)
	await sleep(0.55)
	if crit > 1.0:
		log_msg("A critical hit!")
		await sleep(0.7)
	if e > 1.0:
		log_msg("It's super effective!")
		await sleep(0.8)
	elif e <= 0.25:
		log_msg("It barely has any effect...")
		await sleep(0.8)
	elif e < 1.0:
		log_msg("It's not very effective...")
		await sleep(0.8)
	if m.el == "Death" and int(a.hp) > 0:
		a.hp = mini(Rules.stat(a, 0), int(a.hp) + maxi(1, floori(dmg * 0.3)))
		fx(side, "glow", 0.5)
		log_msg("%s drained life!" % a_name)
		await sleep(0.8)
	var mfx = m.get("fx")
	if mfx != null and rng.randf() < float(m.get("ch", 0)):
		if mfx == "drain":
			if int(a.hp) > 0:
				a.hp = mini(Rules.stat(a, 0), int(a.hp) + maxi(1, floori(dmg * 0.25)))
				fx(side, "glow", 0.5)
				log_msg("%s absorbed some health!" % a_name)
				await sleep(0.8)
		elif String(mfx).ends_with("+"):
			if int(a.hp) > 0:
				await apply_fx(a, a, mfx, a_name)
		elif int(d.hp) > 0:
			await apply_fx(a, d, mfx, a_name)
	if m.el == "Poison" and int(d.hp) > 0 and not d.get("psn", false) and not (Rules.nature_of(d) in ["Poison", "Death"]) and rng.randf() < 0.35:
		d.psn = true
		log_msg("%s was poisoned!" % Rules.dname(d))
		await sleep(0.85)


func enemy_act(k: String) -> void:
	var h := hero()
	var m := Rules.move(k)
	if not (m.has("heal") or m.has("buff")) and int(h.hp) > 0 and (guard > 0 or rng.randf() < 0.3):
		log_msg("%s used %s on %s!" % [Rules.dname(enemy), m.n, hname()])
		fx("en", "lunge", 0.38)
		proj = {"from": "en", "to": "hero", "col": Data.nature_color(m.el), "t0": t + 0.12, "dur": 0.32}
		await sleep(0.47)
		if rng.randf() * 100.0 > float(m.a):
			hero_anim("Dodge")
			log_msg("It missed!")
			await sleep(0.8)
			return
		var raw := (2.0 * int(enemy.lv) / 5.0 + 2.0) * float(m.p) * Rules.stat(enemy, 1) * bm(enemy, 1) / hs(2) / 50.0 + 2.0
		var mult := (1.25 if Rules.nature_of(enemy) == m.el else 1.0) * (0.5 if guard > 0 else 1.0) * (0.6 if barrier > 0 else 1.0) * (0.85 + rng.randf() * 0.15)
		h.hp = maxi(0, int(h.hp) - maxi(1, floori(raw * mult)))
		fx("hero", "hit", 0.42)
		await sleep(0.55)
		if int(h.hp) <= 0:
			fx("hero", "faint", 0.9)
			log_msg("%s is knocked down!" % hname())
			await sleep(1.0)
		return
	await use_move(enemy, cur(), k, "en")


func hero_act(k: String) -> void:
	var h := hero()
	var c := cur()
	if k == "rest":
		h.mp = mini(Rules.mp_max(h), int(h.mp) + 6)
		h.hp = mini(hs(0), int(h.hp) + ceili(hs(0) * 0.1))
		log_msg("%s catches their breath." % hname())
		fx("hero", "glow", 0.6)
		await sleep(0.9)
		return
	var x: Dictionary = Data.game.hero_skills[k]
	h.mp = int(h.mp) - int(x.mp)
	log_msg("%s used %s!" % [hname(), x.n])
	if x.k == "atk":
		var el: String = Rules.nature_of(c) if x.el == "dragon" else x.el
		fx("hero", "lunge", 0.38)
		proj = {"from": "hero", "to": "en", "col": Data.nature_color(el), "t0": t + 0.12, "dur": 0.32}
		await sleep(0.47)
		if rng.randf() > 0.95:
			log_msg("It missed!")
			await sleep(0.8)
			return
		var e := Data.eff(el, Rules.nature_of(enemy))
		if e == 0.0:
			log_msg("It doesn't affect %s at all!" % Rules.dname(enemy))
			await sleep(0.9)
			return
		var raw := (2.0 * int(h.lv) / 5.0 + 2.0) * float(x.p) * hs(1) / (Rules.stat(enemy, 2) * bm(enemy, 2)) / 50.0 + 2.0
		var dmg := maxi(1, floori(raw * e * Rules.set_dmg(h.get("gear", {}), el) * (0.85 + rng.randf() * 0.15)))
		enemy.hp = maxi(0, int(enemy.hp) - dmg)
		fx("en", "hit", 0.42)
		await sleep(0.55)
		if e > 1.0:
			log_msg("It's super effective!")
			await sleep(0.75)
		elif e <= 0.25:
			log_msg("It barely has any effect...")
			await sleep(0.75)
		elif e < 1.0:
			log_msg("It's not very effective...")
			await sleep(0.75)
		return
	fx("hero", "glow", 0.6)
	hero_anim("Cheer" if x.k == "cry" else "Skill", "Skill")
	match x.k:
		"guard":
			guard = 1
			log_msg("%s stands guard!" % hname())
		"cry":
			cry = 3
			log_msg("%s is fired up!" % Rules.dname(c))
		"barrier":
			barrier = 3
			log_msg("A shimmering barrier surrounds the party!")
		"mend":
			c.hp = mini(Rules.stat(c, 0), int(c.hp) + ceili(Rules.stat(c, 0) * 0.35))
			h.hp = mini(hs(0), int(h.hp) + ceili(hs(0) * 0.2))
			fx("me", "glow", 0.6)
			log_msg("Warm light restores health.")
		"cleanse":
			c.erase("psn")
			c.hp = mini(Rules.stat(c, 0), int(c.hp) + ceili(Rules.stat(c, 0) * 0.15))
			fx("me", "glow", 0.6)
			log_msg("%s is cleansed." % Rules.dname(c))
		"prayer":
			for d in Game.party():
				if int(d.hp) > 0:
					d.hp = mini(Rules.stat(d, 0), int(d.hp) + ceili(Rules.stat(d, 0) * 0.25))
			h.hp = mini(hs(0), int(h.hp) + ceili(hs(0) * 0.25))
			fx("me", "glow", 0.6)
			log_msg("Radiant light heals everyone!")
	await sleep(0.9)


func do_turn(act: Dictionary) -> void:
	if busy:
		return
	busy = true
	set_menu("")
	var em := ai(enemy, cur())
	match act.t:
		"move":
			var h := hero()
			var hk: String = act.get("h", "")
			if hk != "" and hk != "rest" and Data.game.hero_skills[hk].k in ["guard", "barrier"]:
				await hero_act(hk)
				hk = ""
			var order := [{"w": "me", "s": Rules.stat(cur(), 3) * bm(cur(), 3) + rng.randf()}, {"w": "en", "s": Rules.stat(enemy, 3) * bm(enemy, 3) + rng.randf()}]
			if hk != "":
				order.append({"w": "hero", "s": hs(3) + rng.randf()})
			order.sort_custom(func(a, b): return a.s > b.s)
			for o in order:
				if int(enemy.hp) <= 0:
					break
				if o.w == "me":
					if int(cur().hp) > 0:
						await use_move(cur(), enemy, act.m, "me")
				elif o.w == "hero":
					if int(h.hp) > 0:
						await hero_act(hk)
				elif int(cur().hp) > 0:
					await enemy_act(em)
		"bind":
			if await bind():
				return
			await enemy_act(em)
		"potion":
			Game.state.potions = int(Game.state.potions) - 1
			if act.w == "hero":
				var h := hero()
				h.hp = mini(hs(0), int(h.hp) + ceili(hs(0) * 0.5))
				fx("hero", "glow", 0.6)
				hero_anim("UseItem")
				log_msg("%s drinks a potion." % hname())
			else:
				var d := cur()
				d.hp = mini(Rules.stat(d, 0), int(d.hp) + ceili(Rules.stat(d, 0) * 0.5))
				fx("me", "glow", 0.6)
				log_msg("%s drinks a potion." % Rules.dname(d))
			await sleep(1.0)
			await enemy_act(em)
		"switch":
			cur().erase("psn")
			cur().erase("bm")
			idx = int(act.i)
			log_msg("Go, %s!" % Rules.dname(cur()))
			fx("me", "glow", 0.6)
			await sleep(0.9)
			await enemy_act(em)
		"run":
			if rng.randf() < 0.65 + (Rules.stat(cur(), 3) - Rules.stat(enemy, 3)) * 0.02:
				log_msg("You got away safely.")
				await sleep(0.8)
				_end("run")
				return
			log_msg("Couldn't get away!")
			await sleep(0.8)
			await enemy_act(em)
	for d in [cur(), enemy]:
		if d.get("psn", false) and int(d.hp) > 0:
			d.hp = maxi(0, int(d.hp) - maxi(1, floori(Rules.stat(d, 0) / 10.0)))
			fx("en" if d == enemy else "me", "hit", 0.35)
			log_msg("%s is hurt by poison!" % Rules.dname(d))
			await sleep(0.9)
	if int(enemy.hp) <= 0:
		fx("en", "faint", 0.9)
		log_msg("%s is down!" % Rules.dname(enemy) if trainer != "" else "The wild %s fell!" % Rules.dname(enemy))
		await sleep(1.1)
		var xa := floori(9 * int(enemy.lv) * (1.6 if trainer != "" else 1.0))
		await gain_xp(cur(), xa)
		await gain_hero_xp(xa)
		if trainer != "":
			# beaten once and for all: the trainer never duels again (main.gd _on_npc, world.gd ambushes)
			Game.state.flags["won_" + String(npc.id)] = 1
			if npc.has("prize"):
				var prize: Dictionary = npc.prize.duplicate()
				prize.t = int(prize.t)
				Game.state.items.append(prize)
				log_msg("You beat %s! You won %s %s!" % [trainer, Rules.item_name(prize), Rules.stars(prize)])
			else:
				log_msg("You beat %s!" % trainer)
			await sleep(1.8)
		else:
			await take_held(enemy)
		if await next_foe():
			return
		_end("win")
		return
	if int(cur().hp) <= 0:
		fx("me", "faint", 0.9)
		log_msg("%s is exhausted!" % Rules.dname(cur()))
		await sleep(1.1)
		var any_alive := false
		for d in Game.party():
			if int(d.hp) > 0:
				any_alive = true
		if any_alive:
			log_msg("Choose your next beast.")
			set_menu("forced")
			idx = await forced_pick
			set_menu("")
			log_msg("Go, %s!" % Rules.dname(cur()))
			fx("me", "glow", 0.6)
			await sleep(0.9)
		else:
			log_msg("All your beasts are exhausted...")
			await sleep(1.2)
			log_msg("You hurry back to the last shrine you visited.")
			await sleep(1.2)
			_end("lose")
			return
	cry = maxi(0, cry - 1)
	barrier = maxi(0, barrier - 1)
	guard = 0
	if int(hero().hp) > 0:
		hero().mp = mini(Rules.mp_max(hero()), int(hero().mp) + 2)
	busy = false
	set_menu("main")
	log_msg("What will %s do?" % Rules.dname(cur()))


func next_foe() -> bool:
	if queue.is_empty():
		return false
	enemy = queue.pop_front()
	shown.erase("en")
	proj = {}
	captured = false
	fx("en", "glow", 0.6)
	log_msg("Another wild %s steps forward!" % Rules.dname(enemy))
	await sleep(1.3)
	cry = maxi(0, cry - 1)
	barrier = maxi(0, barrier - 1)
	guard = 0
	busy = false
	set_menu("main")
	log_msg("What will %s do?" % Rules.dname(cur()))
	return true


func take_held(en: Dictionary) -> void:
	if not en.has("held"):
		return
	var h: Dictionary = en.held
	en.erase("held")
	match h.t:
		"key":
			Game.state.keys = int(Game.state.keys) + 1
			log_msg("It was carrying a key! You take it.")
		"potion":
			Game.state.potions = int(Game.state.potions) + 1
			log_msg("It was carrying a potion!")
		_:
			Game.state.mats[h.el] = int(Game.state.mats.get(h.el, 0)) + 1
			log_msg("It was carrying a %s!" % Data.game.mat_names[h.el])
	await sleep(1.3)


func gain_xp(d: Dictionary, amt: int) -> void:
	d.xp = int(d.xp) + amt
	log_msg("%s gained %d XP!" % [Rules.dname(d), amt])
	await sleep(0.9)
	while int(d.xp) >= Rules.need(int(d.lv)):
		d.xp = int(d.xp) - Rules.need(int(d.lv))
		var old := Rules.stat(d, 0)
		d.lv = int(d.lv) + 1
		d.hp = int(d.hp) + Rules.stat(d, 0) - old
		log_msg("%s grew to level %d!" % [Rules.dname(d), d.lv])
		await sleep(1.0)
		for l in Rules.learnset(d.sp):
			if int(l[0]) == int(d.lv) and not (l[1] in d.moves):
				d.moves.append(l[1])
				if d.moves.size() > 4:
					var f: String = d.moves.pop_front()
					log_msg("%s forgot %s and learned %s!" % [Rules.dname(d), Rules.move(f).n, Rules.move(l[1]).n])
				else:
					log_msg("%s learned %s!" % [Rules.dname(d), Rules.move(l[1]).n])
				await sleep(1.1)


func gain_hero_xp(amt: int) -> void:
	var h := hero()
	h.xp = int(h.xp) + amt
	while int(h.xp) >= Rules.need(int(h.lv)):
		h.xp = int(h.xp) - Rules.need(int(h.lv))
		var old := hs(0)
		h.lv = int(h.lv) + 1
		h.hp = int(h.hp) + hs(0) - old
		h.mp = mini(Rules.mp_max(h), int(h.mp) + 2)
		log_msg("%s grew to level %d!" % [hname(), h.lv])
		await sleep(1.0)
		for k in Data.game.hero_skills:
			var x: Dictionary = Data.game.hero_skills[k]
			if x.c == h.cls and int(x.lv) == int(h.lv):
				log_msg("%s learned %s!" % [hname(), x.n])
				await sleep(1.1)


func bind() -> bool:
	Game.state.stones = int(Game.state.stones) - 1
	log_msg("You hurl a binding stone...")
	hero_anim("Throw")
	proj = {"from": "me", "to": "en", "col": Pal.GOLD, "t0": t, "dur": 0.45}
	await sleep(0.5)
	captured = true
	var chance := minf(0.95, (1.0 - 0.75 * float(enemy.hp) / Rules.stat(enemy, 0)) * float(Rules.species(enemy.sp).catch) + 0.05)
	for i in 3:
		log_msg(".".repeat((i + 1) * 3))
		await sleep(0.6)
		if rng.randf() > pow(chance, 1.0 / 3.0):
			captured = false
			fx("en", "glow", 0.5)
			log_msg("%s broke free!" % Rules.dname(enemy))
			await sleep(0.9)
			return false
	log_msg("Bound! %s joins your beasts!" % Rules.dname(enemy))
	await take_held(enemy)
	enemy.erase("bm")
	enemy.erase("psn")
	Game.party().append(enemy)
	await sleep(1.3)
	if await next_foe():
		return true
	_end("win")
	return true


func _end(result: String) -> void:
	for d in Game.party():
		d.erase("psn")
		d.erase("bm")
	var h := hero()
	var mh := Rules.hero_stat(h, 0, Game.bond_sp())
	if int(h.hp) <= 0:
		h.hp = ceili(mh * 0.25)
	h.mp = mini(Rules.mp_max(h), int(h.mp) + ceili(Rules.mp_max(h) * 0.25))
	if h.cls == "healer" and result != "lose":
		for d in Game.party():
			if int(d.hp) > 0:
				d.hp = mini(Rules.stat(d, 0), int(d.hp) + ceili(Rules.stat(d, 0) * 0.1))
	finished.emit(result)


# ---------- drawing ----------

## Fill the whole window (the battle sits on its own CanvasLayer, outside any container).
func _fit() -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs


func _process(delta: float) -> void:
	_fit()
	t += delta
	fade = maxf(0.0, fade - delta * 2.4)
	queue_redraw()


var _boxes := {}  # cached StyleBoxFlats, so drawing does not create new ones every frame


func _rrect(r: Rect2, c: Color, radius := 10, border := Color(0, 0, 0, 0)) -> void:
	var key := [c, radius, border]
	var sb: StyleBoxFlat = _boxes.get(key)
	if sb == null:
		sb = StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(radius)
		if border.a > 0:
			sb.border_color = border
			sb.set_border_width_all(1)
		_boxes[key] = sb
	draw_style_box(sb, r)


func _text(p: Vector2, s: String, size: int, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(ThemeDB.fallback_font, p, s, align, width, size, c)


func _pill(x: float, y: float, s: String, bg: Color, fg := Color(0.07, 0.07, 0.07)) -> float:
	var w := ThemeDB.fallback_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 14
	_rrect(Rect2(x, y, w, 18), bg, 9)
	_text(Vector2(x + 7, y + 13), s, 11, fg)
	return w


func _bar(r: Rect2, ratio: float, c: Color) -> void:
	_rrect(r, Pal.BAR_BACK, int(r.size.y / 2))
	if ratio > 0:
		_rrect(Rect2(r.position, Vector2(r.size.x * clampf(ratio, 0, 1), r.size.y)), c, int(r.size.y / 2))


## An info box drawn `u` times its normal size (`w` is the width on screen).
func _scaled_box(d: Dictionary, key: String, pos: Vector2, w: float, u: float, wild: bool, with_hero: bool) -> float:
	draw_set_transform(pos * (1.0 - u), 0.0, Vector2(u, u))
	var h := _info_box(d, key, pos, w / u, wild, with_hero)
	draw_set_transform(Vector2.ZERO)
	return h * u


func _info_box(d: Dictionary, key: String, pos: Vector2, w: float, wild: bool, with_hero: bool) -> float:
	var mx := Rules.stat(d, 0)
	shown[key] = lerpf(float(shown.get(key, d.hp)), float(d.hp), 0.15)
	var ratio := float(shown[key]) / mx
	var dy := 9.0 if with_hero else 0.0  # your own beast's box has an XP bar under the HP bar
	if wild:
		dy = -14.0  # no HP numbers on a wild beast: the "Weak to" row moves up
	var h_box := 157.0 if with_hero else 98.0 + dy
	_rrect(Rect2(pos, Vector2(w, h_box)), Color(Pal.PANEL, 0.92), 12, Pal.EDGE)
	_text(pos + Vector2(12, 22), ("Wild " if wild else "") + Rules.dname(d), 15, Pal.TEXT)
	_text(pos + Vector2(12, 22), "Lv %d" % int(d.lv), 15, Pal.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 24)
	var el := Rules.nature_of(d)
	var pw := _pill(pos.x + 12, pos.y + 30, el, Data.nature_color(el))
	_pill(pos.x + 18 + pw, pos.y + 30, Rules.type_of(d), Pal.BUTTON, Pal.TEXT)
	var hp_col := Pal.GOOD if ratio > 0.5 else (Pal.GOLD if ratio > 0.2 else Pal.BAD)
	_bar(Rect2(pos.x + 12, pos.y + 54, w - 24, 8), ratio, hp_col)
	if with_hero:
		_bar(Rect2(pos.x + 12, pos.y + 66, w - 24, 5), _xp_shown("xp_" + key, int(d.xp), Rules.need(int(d.lv))), Pal.MANA)
	if not wild:
		_text(pos + Vector2(12, 76 + dy), "%d/%d" % [int(d.hp), mx], 11, Pal.TEXT_SOFT)
		_text(pos + Vector2(12, 76 + dy), "XP %d/%d" % [int(d.xp), Rules.need(int(d.lv))], 11, Pal.MANA_SOFT, HORIZONTAL_ALIGNMENT_RIGHT, w - 24)
	var px := pos.x + 12
	_text(Vector2(px, pos.y + 92 + dy), "Weak to", 10, Pal.TEXT_DIM)
	px += 46
	for a in Data.game.natures:
		if Data.eff(a, el) > 1.0:
			var tw := ThemeDB.fallback_font.get_string_size(a, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 10
			if px + tw > pos.x + w - 6:
				break
			_rrect(Rect2(px, pos.y + 80 + dy, tw, 16), Data.nature_color(a), 8)
			_text(Vector2(px + 5, pos.y + 92 + dy), a, 10, Color(0.07, 0.07, 0.07))
			px += tw + 4
	if with_hero:
		var h := hero()
		var yy := pos.y + 102 + dy
		draw_line(Vector2(pos.x + 10, yy), Vector2(pos.x + w - 10, yy), Pal.EDGE)
		_text(Vector2(pos.x + 12, yy + 16), "%s · %s Lv %d" % [hname(), Data.game.classes[h.cls].n, int(h.lv)], 11, Pal.GOLD)
		_text(Vector2(pos.x + 12, yy + 16), "MP %d/%d" % [int(h.mp), Rules.mp_max(h)], 10, Pal.MANA_SOFT, HORIZONTAL_ALIGNMENT_RIGHT, w - 24)
		_bar(Rect2(pos.x + 12, yy + 22, w - 24, 6), float(h.hp) / hs(0), Pal.GOOD)
		_bar(Rect2(pos.x + 12, yy + 31, w - 24, 3), _xp_shown("xp_hero", int(h.xp), Rules.need(int(h.lv))), Pal.XP)  # hero XP
		_bar(Rect2(pos.x + 12, yy + 37, w - 24, 5), float(h.mp) / Rules.mp_max(h), Pal.MANA)
	return h_box


## XP bar fill (0..1), eased toward the real value. On a level-up the XP drops, so the bar
## empties and fills again instead of sliding backwards.
func _xp_shown(key: String, xp: int, need: int) -> float:
	var target := clampf(float(xp) / maxf(1.0, float(need)), 0.0, 1.0)
	var cur: float = shown.get(key, target)
	if target < cur - 0.001:
		cur = 0.0
	cur = lerpf(cur, target, 0.12)
	shown[key] = cur
	return cur


func _fx_offsets(who: String, flip: bool) -> Dictionary:
	var o := {"ox": 0.0, "oy": 0.0, "flash": 0.0, "alpha": 1.0, "fainting": false}
	for f in fxs:
		if f.who != who:
			continue
		var p: float = (t - f.t0) / f.dur
		if p < 0 or p > 1:
			continue
		match f.kind:
			"lunge":
				o.ox += sin(p * PI) * 24 * (-1 if flip else 1)
			"hit":
				o.ox += sin(p * 40) * 6
				o.flash = 0.75 if int(p * 8) % 2 == 0 else 0.0
			"glow":
				o.flash = 0.75 if int(p * 6) % 2 == 0 else 0.0
			"faint":
				o.alpha = 1.0 - p
				o.oy = p * 30
				o.fainting = true
	return o


## Draws a beast's 3D model (species "model" in game_data.json) with its feet at `at`.
## Returns false when the species has no model, so the caller draws it in code instead.
func _draw_model(who: String, d: Dictionary, at: Vector2, sz: float, flip: bool, phase: float, flash: float, alpha: float) -> bool:
	var path: String = Rules.species(d.sp).get("model", "")
	if path == "" or not ResourceLoader.exists(path):
		return false
	var v = models.get(who)
	if v == null or v.sp != d.sp:
		if v != null:
			v.queue_free()
		v = Beast3D.new()
		add_child(v)
		v.setup(d.sp, path, flip)
		models[who] = v
	v.animate(t, phase, flash)
	var k: float = MODEL_PX_PER_M * sz / v.px_per_m()
	var r := Rect2(at - v.feet_px() * k, Vector2(v.size) * k)
	draw_texture_rect(v.get_texture(), r, false, Color(1, 1, 1, alpha))
	return true


## Draws the hero's 3D model (class "model" in game_data.json, e.g. the Mage) with its feet at `at`,
## turned toward the foe; false when the class has no model, so the caller draws the hero in code.
func _draw_hero_model(h: Dictionary, at: Vector2, sc: float, flash: float, alpha: float) -> bool:
	var cls: Dictionary = Data.game.classes.get(h.cls, {})
	var path: String = cls.get("model", "")
	if path == "" or not ResourceLoader.exists(path):
		return false
	var v = models.get("hero")
	if v == null or v.sp != "hero_" + String(h.cls):
		if v != null:
			v.queue_free()
		v = Beast3D.new()
		add_child(v)
		v.setup("", path, false, false, cls)
		v.sp = "hero_" + String(h.cls)
		models["hero"] = v
		v.set_down(int(h.hp) <= 0)  # a battle that starts with the hero knocked out
	v.animate(t, 1.0, flash)
	var k: float = MODEL_PX_PER_M * HERO_SCALE * sc / v.px_per_m()
	draw_texture_rect(v.get_texture(), Rect2(at - v.feet_px() * k, Vector2(v.size) * k), false, Color(1, 1, 1, alpha))
	return true


## A row of trees on the horizon (the baked tree pictures, side views, Data.nature()), laid out
## once per battle at random, in fractions of the screen so it follows the window size; no trunk
## right behind the foe.
var scenery: Array = []  # [name, x (share of width), foot y (share of the arena height), height (share), tint]


func _plan_scenery(foe_x: float) -> void:
	var names: Array = []
	for n in Data.nature():
		if Data.nature()[n].kind == "tree" and Data.nature()[n].has("side"):
			names.append(n)
	if names.is_empty():
		return
	var r := RandomNumberGenerator.new()
	r.randomize()
	var count := 8
	for i in count:
		var x := -0.06 + 1.12 * float(i) / float(count - 1) + r.randf_range(-0.04, 0.04)
		if absf(x - foe_x) < 0.14:  # keep the foe's platform clear
			x = foe_x + signf(x - foe_x + 0.001) * 0.14
		var far := r.randf()  # further trees are a little smaller, higher up and hazier
		scenery.append([names[r.randi() % names.size()], x, 0.555 + (1.0 - far) * 0.025, lerpf(0.3, 0.42, 1.0 - far), Color(1, 1, 1).lerp(Color(0.82, 0.9, 0.95), far * 0.6)])
	scenery.sort_custom(func(a, b): return a[2] < b[2])  # far first


func _draw_scenery(vw: float, avail: float, hz: float, foe: Vector2) -> void:
	if scenery.is_empty():
		_plan_scenery(foe.x / maxf(vw, 1.0))
	var lib := Data.nature()
	for it in scenery:
		var e: Dictionary = lib[it[0]].side
		var k: float = float(it[3]) * minf(avail, vw * 0.9) / 300.0  # a 300 px picture (a full-size tree) gets the planned height; smaller trees stay smaller
		var foot := Vector2(float(it[1]) * vw, hz + (float(it[2]) - HORIZON_WIDE) * minf(avail, vw))
		draw_texture_rect(e.tex, Rect2(foot - Vector2(e.ax, e.ay) * k, Vector2(e.w, e.h) * k), false, it[4])


func _draw() -> void:
	if not is_instance_valid(panel):
		return
	var vw := size.x
	var avail := size.y - panel.size.y
	var en_el := Rules.nature_of(enemy)
	var day := not Data.nature().is_empty()  # a daytime sky to go with the trees
	var sky_top := Pal.SKY_TOP if day else Color("#232c5e")
	var sky_bot := Pal.SKY_HAZE if day else Color("#4a5a8c")
	# A tall screen (a phone held upright) puts the horizon higher, so the foe stands on the grass
	# in front of the trees instead of floating on the horizon line.
	var tall := avail > vw * 1.15
	var hz := avail * (HORIZON_TALL if tall else HORIZON_WIDE)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(vw, 0), Vector2(vw, hz), Vector2(0, hz)]), PackedColorArray([sky_top, sky_top, sky_bot, sky_bot]))
	draw_rect(Rect2(0, 0, vw, hz), Color(Data.nature_color(en_el), 0.18))
	draw_polygon(PackedVector2Array([Vector2(0, hz), Vector2(vw, hz), Vector2(vw, size.y), Vector2(0, size.y)]), PackedColorArray([Pal.FIELD, Pal.FIELD, Pal.FIELD_NEAR, Pal.FIELD_NEAR]))
	var sc := clampf(minf(vw, avail) / 360.0, 0.55, 1.9) * (TALL_ZOOM if tall else 1.0)
	var E := Vector2(vw * 0.7, hz + minf(vw, avail) * 0.09)
	var M := Vector2(vw * 0.24, avail * (0.89 if tall else 0.9))
	var H := Vector2(vw * 0.47, avail * 0.93)
	_draw_scenery(vw, avail, hz, E)
	var art := Art.new(self)
	art.ell(E.x, E.y, 90 * sc, 22 * sc, Color(0.12, 0.27, 0.14, 0.8))
	art.ell(M.x, M.y, 100 * sc, 24 * sc, Color(0.12, 0.27, 0.14, 0.8))
	art.ell(E.x, E.y - 3, 80 * sc, 16 * sc, Color(1, 1, 1, 0.08))
	art.ell(M.x, M.y - 3, 90 * sc, 18 * sc, Color(1, 1, 1, 0.08))
	for pair in [["en", enemy, E, true, 0.85], ["me", cur(), M, false, 1.05]]:
		var who: String = pair[0]
		var d: Dictionary = pair[1]
		var o := _fx_offsets(who, pair[3])
		if int(d.hp) <= 0 and not o.fainting:
			continue
		var a: float = o.alpha
		if who == "en" and captured:
			a = 0.25
		var phase := 2.0 if who == "en" else 0.0
		var at := Vector2(pair[2].x + o.ox, pair[2].y + o.oy)
		if not _draw_model(who, d, at, pair[4] * sc, pair[3], phase, o.flash, a):
			art.creature(d.sp, at.x, at.y, pair[4] * sc, pair[3], t, {"flash": o.flash, "alpha": a, "phase": phase})
	var h := hero()
	if not h.is_empty():
		var ho := _fx_offsets("hero", false)
		var ha := 1.0 if int(h.hp) > 0 else 0.3
		if not _draw_hero_model(h, Vector2(H.x + ho.ox, H.y), sc, ho.flash, ha):
			art.flash = ho.flash
			art.person(H.x + ho.ox, H.y, t, Rules.hero_palette(h), false, false, 0.0, 1.5 * sc, ha)
			art.flash = 0.0
	fxs = fxs.filter(func(f): return t - f.t0 < f.dur + 0.05)
	if not proj.is_empty():
		var p: float = (t - proj.t0) / proj.dur
		if p > 1:
			proj = {}
		elif p > 0:
			var pos := {"me": M, "en": E, "hero": H}
			var a: Vector2 = pos[proj.from]
			var b: Vector2 = pos[proj.to]
			var x := a.x + (b.x - a.x) * p
			var y := a.y - 60 * sc + (b.y - a.y) * p - sin(p * PI) * 60 * sc
			var c: Color = proj.col
			for i in 4:
				draw_circle(Vector2(x, y), (18 - i * 4) * sc, Color(c.lerp(Color.WHITE, i * 0.25), 0.35 + i * 0.15))
	# The info boxes grow with the screen (a phone's logical width is 640 or more).
	var u := clampf(minf(vw, avail * 1.2) / 520.0, 1.0, 1.3)
	var bw := minf(250.0 * u, vw * 0.5 - 16)
	var ey := maxf(14.0, avail * 0.04 if tall else avail * 0.06)
	var ly := ey + _scaled_box(enemy, "en", Vector2(12, ey), bw, u, trainer == "", false) + 8
	var notes: Array = []
	if enemy.has("held"):
		var held: Dictionary = enemy.held
		notes.append(["Carrying a key" if held.t == "key" else ("Carrying a potion" if held.t == "potion" else "Carrying %s" % Data.game.mat_names[held.el]), Pal.TEXT_WARM])
	if not queue.is_empty():
		notes.append(["+%d more wild beast%s waiting" % [queue.size(), "s" if queue.size() > 1 else ""], Pal.GOLD])
	for n in notes:  # on a dark pill, so they read over the sky and the trees
		var fs := int(13 * u)
		var tw := ThemeDB.fallback_font.get_string_size(n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_rrect(Rect2(12, ly, tw + 20, fs + 12), Color(Pal.PANEL, 0.88), int((fs + 12) / 2), Pal.EDGE)
		_text(Vector2(22, ly + fs + 3), n[0], fs, n[1])
		ly += fs + 18
	if tall:  # under the foe's platform, on the right
		_scaled_box(cur(), "me", Vector2(vw - bw - 12, clampf(E.y + 28 * sc, ly, avail - 157.0 * u - 10)), bw, u, false, true)
	else:  # a wide screen has no room below the foe: top right, across from the foe's box
		_scaled_box(cur(), "me", Vector2(vw - bw - 12, ey), bw, u, false, true)
	if fade > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, fade))
