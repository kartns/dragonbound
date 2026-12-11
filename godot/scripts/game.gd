extends Node
## Player progress, mirroring the HTML version's save shape.
## Saved to user://save.json (browser storage on the web build).

const Rules := preload("res://scripts/rules.gd")
const SAVE_PATH := "user://save.json"
const SAVE_DELAY := 2.0

var state: Dictionary = {}
var _dirty := false
var _dirty_time := 0.0


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func new_game(starter: String, cls: String, hero_name: String) -> void:
	var start: Dictionary = Data.outdoor.start  # new games always begin outdoors
	var d := Rules.make_dragon(starter, 5)
	state = {
		"area": Data.OUTDOOR, "px": int(start.x), "py": int(start.y),
		"stones": 8, "potions": 3, "keys": 0,
		"party": [d],
		"hero": Rules.new_hero(cls, hero_name, 5, starter),
		"mats": {}, "items": [], "flags": {"meteor_landed": true, "meteor_open": true, "eggs_fled": true}, "quests": {},
		"found": [], "opened": [], "collected": [],
		"last_shrine": int(Data.outdoor.get("first_shrine", 0)),  # a shrine's "id" in world.json
		"time": MORNING,  # minutes since midnight (daynight.gd)
	}
	save_game()


## The story's new game (owner): no class and no beast yet. The hero wakes in his own new house in
## Emberhold remembering nothing, in plain villager clothes; Elder Maren gives him a blessing (a
## class) at the town shrine, and his first beast comes later. The flag "prologue" lasts until the
## blessing. `new_game` (a starter and a class at once) stays as the title's debug quick start.
func new_story(hero_name: String) -> void:
	var room: Dictionary = Data.interiors[HOME]
	state = {
		"area": HOME, "px": int(room.spawn[0]), "py": int(room.spawn[1]),
		"stones": 0, "potions": 1, "keys": 0,
		"party": [],
		"hero": Rules.new_hero("villager", hero_name, 5, ""),
		"mats": {}, "items": [], "flags": {"prologue": true}, "quests": {},
		"found": [], "opened": [], "collected": [],
		"last_shrine": int(Data.outdoor.get("first_shrine", 0)),
		"time": 7.0 * 60.0,  # he wakes early in the morning
	}
	save_game()


const MORNING := 8.0 * 60.0  # a new game's time of day, in minutes since midnight
const HOME := "hero_house"  # the hero's own house (interiors.json)


## The blessing: the hero takes a class (warrior, mage, healer), at full health.
func bless(cls: String) -> void:
	var h := hero()
	h.cls = cls
	h.hp = Rules.hero_stat(h, 0, bond_sp())
	h.mp = Rules.mp_max(h)
	state.flags.erase("prologue")
	state.flags["blessed"] = true
	state.stones = maxi(int(state.stones), 5)
	save_game()


## The meteor scene (owner): the hero picks one of the three eggs from the fallen star, and it
## hatches into his first beast at Lv 5. The flag "hatched" holds the species.
func hatch(sp: String) -> void:
	state.party = [Rules.make_dragon(sp, 5)]
	state.flags["hatched"] = sp
	var h := hero()
	h.hp = Rules.hero_stat(h, 0, sp)
	save_game()


func party() -> Array:
	return state.party


func hero() -> Dictionary:
	return state.get("hero", {})


## Species that the hero's gear bonuses follow: the dragon fighting beside them.
func bond_sp(active_idx := -1) -> String:
	var p := party()
	if active_idx >= 0 and active_idx < p.size():
		return p[active_idx].sp
	for d in p:
		if int(d.hp) > 0:
			return d.sp
	return p[0].sp if not p.is_empty() else ""


func lead() -> Dictionary:
	for d in party():
		if int(d.hp) > 0:
			return d
	return party()[0] if not party().is_empty() else {}


## Put `it` (an item from the bag, or {} to take off) in slot `sl` of `who` (a beast, or the
## hero when `is_hero`). Whatever was there goes back into the bag. HP keeps its gap to the maximum.
func equip(who: Dictionary, sl: String, it: Dictionary, is_hero: bool) -> void:
	var old := Rules.hero_stat(who, 0, bond_sp()) if is_hero else Rules.stat(who, 0)
	if not who.get("gear") is Dictionary:
		who.gear = {}
	if who.gear.has(sl):
		state.items.append(who.gear[sl])
		who.gear.erase(sl)
	if not it.is_empty():
		state.items.erase(it)
		who.gear[sl] = it
	var now := Rules.hero_stat(who, 0, bond_sp()) if is_hero else Rules.stat(who, 0)
	if int(who.hp) > 0 or is_hero:
		who.hp = clampi(int(who.hp) + now - old, 1, now)
	save_game()


func heal_all() -> void:
	for d in party():
		d.hp = Rules.stat(d, 0)
	var h := hero()
	if not h.is_empty():
		h.hp = Rules.hero_stat(h, 0, bond_sp())
		h.mp = Rules.mp_max(h)


## Save within a couple of seconds. Used for plain steps, so walking does not
## write the save file on every tile (that caused a hitch per step).
func save_soon() -> void:
	_dirty = true


func _process(delta: float) -> void:
	if _dirty:
		_dirty_time += delta
		if _dirty_time >= SAVE_DELAY:
			save_game()


func _notification(what: int) -> void:
	# Do not lose the last steps when the window closes or the phone app goes to the background.
	if _dirty and what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		save_game()


func save_game() -> void:
	_dirty = false
	_dirty_time = 0.0
	if state.is_empty():
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(state))


func load_game() -> bool:
	if not has_save():
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("party") or not parsed.has("hero"):
		return false
	state = parsed
	_normalize()
	return true


## Natures of species removed from the game (the 16 original dragons, removed 2026-12-01).
const REMOVED_NATURES := {
	"cindrake": "Fire", "pyrewing": "Fire", "mistscale": "Water", "abyssal": "Water",
	"mossback": "Forest", "thornwyrm": "Forest", "voltwing": "Thunder", "cragmaw": "Earth",
	"mindscale": "Psychic", "duskfang": "Dark", "gravewyrm": "Death", "wisprake": "Ghost",
	"lumidrake": "Light", "venomaw": "Poison", "brawlhorn": "Physical", "galewing": "Wind",
}


## An old save can hold a beast whose species no longer exists. Swap it for a species of the
## same nature (or the first starter) at the same level, keeping its XP and gear.
func _replace_removed(d: Dictionary) -> Dictionary:
	var nature: String = REMOVED_NATURES.get(d.sp, "")
	var new_sp: String = Data.game.starters[0]
	for id in Data.game.species:
		if Data.game.species[id].el == nature:
			new_sp = id
			break
	var n := Rules.make_dragon(new_sp, maxi(1, int(d.lv)))
	n.xp = int(d.get("xp", 0))
	if d.has("gear"):
		n.gear = d.gear
	n.hp = mini(int(d.hp), Rules.stat(n, 0)) if int(d.hp) > 0 else 0
	return n


## JSON turns every number into a float; turn counters back into ints.
func _normalize() -> void:
	for k in ["px", "py", "stones", "potions", "keys", "last_shrine"]:
		state[k] = int(state.get(k, 0))
	if not (state.get("area") is String) or (state.area != Data.OUTDOOR and not Data.interiors.has(state.area)):
		state.area = Data.OUTDOOR
	for k in ["mats", "flags", "quests"]:
		if not state.get(k) is Dictionary:
			state[k] = {}
	for k in ["items", "found", "opened", "collected"]:
		if not state.get(k) is Array:
			state[k] = []
	for k in state.mats.keys():
		state.mats[k] = int(state.mats[k])
	for i in state.party.size():
		var d: Dictionary = state.party[i]
		for k in ["lv", "xp", "hp"]:
			d[k] = int(d.get(k, 0))
		if not Data.game.species.has(d.sp):
			state.party[i] = _replace_removed(d)
	# Saves from before the star's fall was a scene (and the quick start): it lies open and empty.
	if not state.party.is_empty() and not state.flags.has("meteor_landed"):
		for f in ["meteor_landed", "meteor_open", "eggs_fled"]:
			state.flags[f] = true
	var h: Dictionary = state.hero
	for k in ["lv", "xp", "hp", "mp"]:
		h[k] = int(h.get(k, 0))
	if not h.get("gear") is Dictionary:
		h.gear = {}
	for it in state.items:
		it.t = int(it.t)
	for coll in [state.found, state.opened, state.collected]:
		for i in coll.size():
			coll[i] = int(coll[i])
