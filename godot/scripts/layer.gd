extends Node2D
## One cached drawing on the map. Godot keeps what _draw() recorded until queue_redraw(),
## so a static layer costs nothing per frame. `paint` is called with this node.

var paint: Callable


func _draw() -> void:
	paint.call(self)
