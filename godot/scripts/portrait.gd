extends Control
## Small animated picture of a beast species or a person, for menus. A species with a 3D model
## ("model" in game_data.json) is shown as that model (beast3d.gd in portrait mode); the others,
## and people, are drawn in code.

const Art := preload("res://scripts/art.gd")
const Beast3D := preload("res://scripts/beast3d.gd")
const Rules := preload("res://scripts/rules.gd")
const MODEL_FILL := 0.82  # pixels per metre of the model, as a share of the picture's height

var sp := ""
var cls := ""  # a hero class; when it has a 3D model ("model" in the class), the model is shown
var pal: Dictionary = {}
var draw_scale := 0.6
var t := 0.6
var model3d = null
var glow := Color(0, 0, 0, 0)  # a soft round glow behind the picture (the new-game pages)


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	if glow.a > 0:
		var c := Vector2(size.x * 0.5, size.y * 0.55)
		for i in 6:  # a soft disc of light, brighter in the middle
			draw_circle(c, size.y * (0.5 - i * 0.07), Color(glow, 0.07 + i * 0.025))
		var art := Art.new(self)
		art.ell(size.x * 0.5, size.y * 0.95, size.x * 0.32, size.y * 0.06, Color(0, 0, 0, 0.3))
	if sp != "" and _draw_model(sp, Rules.species(sp).get("model", ""), {}):
		return
	if cls != "":
		var c: Dictionary = Data.game.classes.get(cls, {})
		if _draw_model("", c.get("model", ""), c):
			return
	var art := Art.new(self)
	if sp != "":
		art.creature(sp, size.x * 0.45, size.y * 0.92, draw_scale, false, t)
	elif not pal.is_empty():
		art.person(size.x * 0.5, size.y * 0.92, t, pal, true, false, 0.0, draw_scale)


func _draw_model(id: String, path: String, opts: Dictionary) -> bool:
	if path == "" or not ResourceLoader.exists(path):
		return false
	var key := id if id != "" else "hero_" + cls
	if model3d == null or model3d.get_meta("key", "") != key:
		if model3d != null:
			model3d.queue_free()
		if Beast3D.spare.has(key) and is_instance_valid(Beast3D.spare[key]):
			model3d = Beast3D.spare[key]  # made ahead on the title
			Beast3D.spare.erase(key)
			model3d.get_parent().remove_child(model3d)
			add_child(model3d)
			model3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		else:
			model3d = Beast3D.new()
			add_child(model3d)
			model3d.setup(id, path, false, true, opts)
		model3d.set_meta("key", key)
	model3d.animate(t, 0.0, 0.0)
	var k: float = size.y * MODEL_FILL * (Beast3D.VIEW_M / model3d.view_m) / model3d.px_per_m()  # taller models (a hero with a staff) fill less
	var feet := Vector2(size.x * 0.5, size.y * 0.97)
	draw_texture_rect(model3d.get_texture(), Rect2(feet - model3d.feet_px() * k, Vector2(model3d.size) * k), false)
	return true


## Hand the 3D view back to Beast3D.spare (kept, not drawing) before this picture goes away, so
## the next page showing the same beast takes it instead of building a new one (main.gd
## close_overlay; the title's starters go on to the beast page this way).
func release(keeper: Node) -> void:
	if model3d == null or not is_instance_valid(model3d):
		return
	var key: String = model3d.get_meta("key", "")
	if key == "" or Beast3D.spare.has(key):
		return
	remove_child(model3d)
	keeper.add_child(model3d)
	model3d.render_target_update_mode = SubViewport.UPDATE_DISABLED
	Beast3D.spare[key] = model3d
	model3d = null
