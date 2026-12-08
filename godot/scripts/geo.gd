extends RefCounted
## Collects coloured triangles so a whole layer of the map reaches the GPU in one draw call
## (drawing thousands of small polygons one by one was the main cause of lag).
## Each vertex's UV carries an animation for shaders/world_anim.gdshader:
## UV.x = animation id (0 = still), UV.y = its phase.

const STILL := Vector2.ZERO

var points := PackedVector2Array()
var colors := PackedColorArray()
var uvs := PackedVector2Array()
var offset := Vector2.ZERO  # subtracted from every point, so callers can use map coordinates


func _init(origin := Vector2.ZERO) -> void:
	offset = origin


func tri(a: Vector2, b: Vector2, c: Vector2, col: Color, ua := STILL, ub := STILL, uc := STILL) -> void:
	points.append(a - offset)
	points.append(b - offset)
	points.append(c - offset)
	colors.append(col)
	colors.append(col)
	colors.append(col)
	uvs.append(ua)
	uvs.append(ub)
	uvs.append(uc)


## A four-cornered polygon with its own colour at each corner (blended across it).
func quad_cols(pts: Array, cols: Array, anim := STILL) -> void:
	for t in [[0, 1, 2], [0, 2, 3]]:
		for i in t:
			points.append(pts[i] - offset)
			colors.append(cols[i])
			uvs.append(anim)


## A convex polygon (fan triangulated).
func poly(pts: Array, col: Color, anim := STILL) -> void:
	for i in range(1, pts.size() - 1):
		tri(pts[0], pts[i], pts[i + 1], col, anim, anim, anim)


func ell(c: Vector2, rx: float, ry: float, col: Color, anim := STILL, n := 18) -> void:
	var prev := c + Vector2(rx, 0)
	for i in range(1, n + 1):
		var a := TAU * i / n
		var p := c + Vector2(cos(a) * rx, sin(a) * ry)
		tri(c, prev, p, col, anim, anim, anim)
		prev = p


func rect(r: Rect2, col: Color, anim := STILL) -> void:
	var e := r.end
	poly([r.position, Vector2(e.x, r.position.y), e, Vector2(r.position.x, e.y)], col, anim)


func line(a: Vector2, b: Vector2, col: Color, width: float, anim := STILL) -> void:
	var n := (b - a).normalized().orthogonal() * width / 2.0
	poly([a + n, b + n, b - n, a - n], col, anim)


## Send everything collected to `ci`. Call from inside ci's _draw().
func commit(ci: CanvasItem) -> void:
	if points.is_empty():
		return
	var idx := PackedInt32Array()
	idx.resize(points.size())
	for i in points.size():
		idx[i] = i
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, points, colors, uvs)
