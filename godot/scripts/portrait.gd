extends Control
## Small animated picture of a beast species or a person, for menus. A species with a 3D model
## ("model" in game_data.json) is shown as that model (beast3d.gd in portrait mode); the others,
## and people, are drawn in code.

const Art := preload("res://scripts/art.gd")
const Beast3D := preload("res://scripts/beast3d.gd")
const Rules := preload("res://scripts/rules.gd")
const MODEL_FILL := 0.82  # pixels per metre of the model, as a share of the picture's height

var sp := ""
var pal: Dictionary = {}
var draw_scale := 0.6
var t := 0.6
var model3d = null


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	if sp != "" and _draw_model():
		return
	var art := Art.new(self)
	if sp != "":
		art.creature(sp, size.x * 0.45, size.y * 0.92, draw_scale, false, t)
	elif not pal.is_empty():
		art.person(size.x * 0.5, size.y * 0.92, t, pal, true, false, 0.0, draw_scale)


func _draw_model() -> bool:
	var path: String = Rules.species(sp).get("model", "")
	if path == "" or not ResourceLoader.exists(path):
		return false
	if model3d == null or model3d.sp != sp:
		if model3d != null:
			model3d.queue_free()
		model3d = Beast3D.new()
		add_child(model3d)
		model3d.setup(sp, path, false, true)
	model3d.animate(t, 0.0, 0.0)
	var k: float = size.y * MODEL_FILL / model3d.px_per_m()
	var feet := Vector2(size.x * 0.5, size.y * 0.97)
	draw_texture_rect(model3d.get_texture(), Rect2(feet - model3d.feet_px() * k, Vector2(model3d.size) * k), false)
	return true
