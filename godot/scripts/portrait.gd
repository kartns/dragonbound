extends Control
## Small animated picture of a beast species or a person, for menus.

const Art := preload("res://scripts/art.gd")

var sp := ""
var pal: Dictionary = {}
var draw_scale := 0.6
var t := 0.6


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	var art := Art.new(self)
	if sp != "":
		art.creature(sp, size.x * 0.45, size.y * 0.92, draw_scale, false, t)
	elif not pal.is_empty():
		art.person(size.x * 0.5, size.y * 0.92, t, pal, true, false, 0.0, draw_scale)
