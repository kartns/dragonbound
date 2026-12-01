extends Node
## Player progress. Saved to user://save.json (browser storage on the web build).

const SAVE_PATH := "user://save.json"

var state: Dictionary = {}


func _ready() -> void:
	if not load_game():
		new_game()


func new_game() -> void:
	var start: Dictionary = Data.world.start
	state = {
		"px": int(start.x), "py": int(start.y),
		"stones": 8, "potions": 3, "keys": 0,
		"party": [{"sp": "cindrake", "lv": 5}],
	}


func save_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(state))


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("px"):
		return false
	state = parsed
	state.px = int(state.px)
	state.py = int(state.py)
	return true
