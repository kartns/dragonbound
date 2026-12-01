extends RefCounted
## Game rules shared by the world, battles and menus: stats, gear, levels, moves.
## Use with: const Rules := preload("res://scripts/rules.gd")


static func species(id: String) -> Dictionary:
	return Data.game.species.get(id, {})


static func nature_of(d: Dictionary) -> String:
	return species(d.sp).get("el", "Physical")


## The kind of creature: Dragon, Hound, Feline, Flying...
static func type_of(d: Dictionary) -> String:
	return species(d.sp).get("type", "Dragon")


static func dname(d: Dictionary) -> String:
	return species(d.sp).get("n", "?")


static func need(lv: int) -> int:
	return lv * lv + 15


# ---------- gear ----------

static func set_counts(g: Dictionary) -> Dictionary:
	var c := {}
	for sl in Data.game.all_slots:
		if g.has(sl) and g[sl] is Dictionary:
			var el: String = g[sl].el
			c[el] = c.get(el, 0) + 1
	return c


## Damage multiplier from wearing several pieces of the same nature.
static func set_dmg(g: Dictionary, el: String) -> float:
	var n: int = set_counts(g).get(el, 0)
	if n >= 4:
		return 1.25
	if n >= 3:
		return 1.2
	if n >= 2:
		return 1.1
	return 1.0


## Returns [flat bonus, percent bonus] for stat i (0 HP, 1 ATK, 2 DEF, 3 SPD),
## for gear `g` worn next to (or by) a dragon of species `sp_id`.
static func gear_mods(sp_id: String, g: Dictionary, i: int) -> Array:
	var el: String = species(sp_id).get("el", "")
	var flat := 0
	var pct := 0.0
	if i == 2:
		for n in set_counts(g).values():
			if n >= 3:
				pct += 0.1
				break
	for sl in Data.game.all_slots:
		if not (g.has(sl) and g[sl] is Dictionary):
			continue
		var it: Dictionary = g[sl]
		var tier := int(it.t)
		var match_nature: bool = it.el == el
		if sl == "trinket":
			if match_nature:
				pct += float(Data.game.trinket_pct[tier - 1])
		else:
			var row: Dictionary = Data.game.gear_stats.get(sl, {})
			if row.has(str(i)):
				flat += floori(float(row[str(i)][tier - 1]) * (1.5 if match_nature else 1.0))
	return [flat, pct]


static func item_name(it: Dictionary) -> String:
	return "%s %s" % [Data.game.item_adj[it.el], Data.game.item_base[it.k][int(it.t) - 1]]


static func stars(it: Dictionary) -> String:
	return "★".repeat(int(it.t))


# ---------- dragons ----------

static func stat(d: Dictionary, i: int) -> int:
	var b := float(species(d.sp).b[i])
	var lv := int(d.lv)
	var base: int = floori(b * 2.0 * lv / 100.0) + (lv + 10 if i == 0 else 5)
	var m := gear_mods(d.sp, d.get("gear", {}), i)
	return floori((base + m[0]) * (1.0 + m[1]))


static func learnset(sp_id: String) -> Array:
	var k: String = Data.game.move_keys[species(sp_id).el]
	return [[1, "tackle"], [1, k + "1"], [6, "claw"], [10, k + "2"], [14, "tailslam" if sp_id == "cragmaw" else "roost"], [20, k + "3"], [26, "focus"]]


static func make_dragon(sp_id: String, lv: int) -> Dictionary:
	var moves: Array = []
	for l in learnset(sp_id):
		if int(l[0]) <= lv:
			moves.append(l[1])
	while moves.size() > 4:
		moves.pop_front()
	var d := {"sp": sp_id, "lv": lv, "xp": 0, "moves": moves}
	d.hp = stat(d, 0)
	return d


static func move(k: String) -> Dictionary:
	return Data.game.moves.get(k, {})


static func move_text(m: Dictionary) -> String:
	var fxt := {"atk+": "raises own ATK", "def+": "raises own DEF", "spd+": "raises own SPD", "atk-": "lowers foe ATK", "def-": "lowers foe DEF", "spd-": "lowers foe SPD", "drain": "heals 25% of damage"}
	if m.has("heal"):
		return "Heals %d%%" % roundi(float(m.heal) * 100)
	if m.has("buff"):
		return String(fxt[m.buff]).replace("raises own", "Raises")
	var t := "Pow %d · Acc %d" % [int(m.p), int(m.a)]
	if m.get("fx") != null and m.has("fx"):
		t += " · %d%% %s" % [roundi(float(m.ch) * 100), fxt[m.fx]]
	if m.el == "Death":
		t += " · drains"
	if m.el == "Poison":
		t += " · may poison"
	return t


# ---------- hero ----------

static func hero_stat(h: Dictionary, i: int, bond_sp: String) -> int:
	var b := float(Data.game.classes[h.cls].b[i])
	var lv := int(h.lv)
	var base: int = floori(b * 2.0 * lv / 100.0) + (lv + 10 if i == 0 else 5)
	if bond_sp == "":
		return base
	var m := gear_mods(bond_sp, h.get("gear", {}), i)
	return floori((base + m[0]) * (1.0 + m[1]))


static func mp_max(h: Dictionary) -> int:
	return 15 + int(h.lv) * 2 + (10 if h.cls == "mage" else 0)


static func new_hero(cls: String, hero_name: String, lv: int, bond_sp: String) -> Dictionary:
	var clean := hero_name.strip_edges().substr(0, 12)
	if clean == "":
		clean = "Hero"
	var h := {"cls": cls, "name": clean, "lv": lv, "xp": 0, "gear": {}}
	h.hp = hero_stat(h, 0, bond_sp)
	h.mp = mp_max(h)
	return h


static func hero_palette(h: Dictionary) -> Dictionary:
	if h.is_empty():
		return Data.game.hero_default
	return Data.game.hero_palettes.get(h.cls, Data.game.hero_default)
