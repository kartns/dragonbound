extends RefCounted
## Procedural art, ported from the HTML version: dragons and people drawn with shapes.
## Usage inside a CanvasItem's _draw():  var art := Art.new(self); art.dragon(...)

var ci: CanvasItem
var xf := Transform2D.IDENTITY
var alpha := 1.0
var flash := 0.0


func _init(canvas: CanvasItem) -> void:
	ci = canvas


func col(c: Color) -> Color:
	var o := c.lerp(Color.WHITE, flash) if flash > 0.0 else c
	o.a *= alpha
	return o


func hex(h: String) -> Color:
	return col(Color.html(h))


func _pts(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var i := 0
	while i < pts.size():
		out.append(xf * Vector2(pts[i], pts[i + 1]))
		i += 2
	return out


func poly(pts: Array, c: Color) -> void:
	ci.draw_colored_polygon(_pts(pts), col(c))


func ell(x: float, y: float, rx: float, ry: float, c: Color, rot := 0.0, from := 0.0, to := TAU) -> void:
	var pts := PackedVector2Array()
	var n := 20
	for i in n + 1:
		var a := from + (to - from) * i / n
		var v := Vector2(cos(a) * rx, sin(a) * ry).rotated(rot) + Vector2(x, y)
		pts.append(xf * v)
	ci.draw_colored_polygon(pts, col(c))


func rect(x: float, y: float, w: float, h: float, c: Color) -> void:
	poly([x, y, x + w, y, x + w, y + h, x, y + h], c)


func stroke_quad(p0: Vector2, p1: Vector2, p2: Vector2, width: float, c: Color) -> void:
	var pts := PackedVector2Array()
	for i in 13:
		var tt := i / 12.0
		var v := p0 * (1 - tt) * (1 - tt) + p1 * 2 * (1 - tt) * tt + p2 * tt * tt
		pts.append(xf * v)
	var w := width * absf(xf.get_scale().y)
	var cc := col(c)
	ci.draw_polyline(pts, cc, w, true)
	ci.draw_circle(pts[0], w / 2.0, cc)
	ci.draw_circle(pts[pts.size() - 1], w / 2.0, cc)


func line(a: Vector2, b: Vector2, width: float, c: Color) -> void:
	ci.draw_line(xf * a, xf * b, col(c), width * absf(xf.get_scale().y), true)


# ---------- dragons ----------

func _wing(x: float, y: float, c: Color, sz: float, flap: float, back: bool) -> void:
	var saved := xf
	xf = xf.translated_local(Vector2(x, y)).scaled_local(Vector2(sz * (0.85 if back else 1.0), sz * (0.7 + 0.3 * flap) * (0.9 if back else 1.0)))
	poly([0, 0, -8, -58, -24, -42, -38, -52, -42, -26, -30, -10], c)
	line(Vector2.ZERO, Vector2(-24, -42), 2, Color(1, 1, 1, 0.25))
	line(Vector2.ZERO, Vector2(-38, -50), 2, Color(1, 1, 1, 0.25))
	xf = saved


## Draw species `sp_id` with its feet at (x, y).
## opts: phase, alpha, flash (0..1), lift
func dragon(sp_id: String, x: float, y: float, s: float, flip: bool, t: float, opts := {}) -> void:
	var S: Dictionary = Data.game.species[sp_id]
	var sz := float(S.get("size", 1.0))
	var ph := float(opts.get("phase", 0.0))
	var ghost: bool = S.get("ghost", false)
	var saved_alpha := alpha
	var saved_flash := flash
	alpha = float(opts.get("alpha", 1.0)) * (0.72 if ghost else 1.0)
	flash = float(opts.get("flash", 0.0))
	xf = Transform2D(0.0, Vector2((-1.0 if flip else 1.0) * s * sz, s * sz), 0.0, Vector2(x, y))
	var nat := Color.html(Data.game.natures[S.el])
	var body := Color.html(S.col)
	var dark := Color.html(S.dark)
	ell(0, 0, 46, 9, Color(0, 0, 0, 0.28))
	if S.get("glow", false):
		for i in 4:
			ell(0, -40, 78 - i * 16, 78 - i * 16, Color(1, 0.94, 0.67, 0.1))
	var bob := sin(t * 3 + ph) * 3
	var flap := sin(t * 5 + ph)
	xf = xf.translated_local(Vector2(0, -bob - float(opts.get("lift", 0.0)) - (10.0 if ghost else 0.0)))
	var tip := -46 + sin(t * 2 + ph) * 5
	stroke_quad(Vector2(-18, -28), Vector2(-56, -18), Vector2(-70, tip), 12, body)
	poly([-70, tip - 10, -80, tip + 2, -66, tip + 6], nat)
	_wing(-4, -48, dark, float(S.wing), flap, true)
	rect(-24, -22, 10, 22, dark)
	rect(10, -22, 10, 22, dark)
	ell(0, -32, 32, 20, body)
	if S.get("spikes", false):
		for i in 4:
			var o := absf(i - 1.5) * 2
			poly([-22 + i * 11, -46 + o, -17 + i * 11, -58 + o, -12 + i * 11, -46 + o], nat)
	ell(6, -24, 22, 10, Color.html(S.belly))
	if S.get("ribs", false):
		for i in 4:
			line(Vector2(-4 + i * 8, -31), Vector2(-2 + i * 8, -19), 2, dark)
	rect(-16, -20, 10, 20, body)
	rect(16, -20, 10, 20, body)
	for fx in [-16, 16]:
		for o in [0, 4, 7]:
			rect(fx + o, -3, 3, 3, Color.html("#f4efe4"))
	stroke_quad(Vector2(18, -42), Vector2(32, -54), Vector2(36, -68), 14, body)
	ell(40, -74, 16, 11, body, -0.2)
	ell(54, -69, 11, 7, body, 0.1)
	for h in int(S.horns):
		var hx := 34 - h * 7
		poly([hx, -82, hx - 14, -96 + h * 3, hx - 4, -80], Color.html("#f2e6c9"))
	if S.get("fins", false):
		poly([28, -76, 18, -70, 26, -66], nat)
	ell(45, -77, 4, 4, Color.WHITE)
	ell(46.5, -77, 2.2, 2.6, Color.html(S.get("eye", "#14121c")))
	ell(61, -71, 1.6, 1.2, dark)
	_wing(4, -48, body, float(S.wing), flap, false)
	xf = Transform2D.IDENTITY
	alpha = saved_alpha
	flash = saved_flash


# ---------- people ----------

func _accessory(cls: String, y: float) -> void:
	match cls:
		"warrior":
			ell(0, y - 33, 8, 8, Color.html("#aab1c0"), 0, PI, TAU)
			rect(-8, y - 33, 16, 2, Color.html("#aab1c0"))
			rect(-1, y - 44, 2, 6, Color.html("#c0392b"))
			rect(10, y - 32, 2.5, 22, Color.html("#dfe6ee"))
			rect(7.5, y - 10, 7.5, 2.5, Color.html("#8a5a2b"))
			poly([-16, y - 24, -7, y - 24, -7, y - 13, -11.5, y - 8, -16, y - 13], Color.html("#c0392b"))
			rect(-12.5, y - 22, 2, 9, Color.html("#e9c46a"))
		"mage":
			rect(11, y - 36, 2, 36, Color.html("#7a5230"))
			ell(12, y - 38, 3.8, 3.8, Color.html("#7be0ff"))
			ell(11, y - 39, 1.2, 1.2, Color.WHITE)
		"healer":
			rect(11, y - 34, 2, 34, Color.html("#8a5a2b"))
			rect(8, y - 39, 8, 2.2, Color.html("#ffd166"))
			rect(11, y - 43, 2.2, 9, Color.html("#ffd166"))


## A villager or the hero standing at (x, y). pal holds hex colours (skin, hair, shirt, trim, pants, ...).
func person(x: float, y: float, t: float, pal: Dictionary, front: bool, moving: bool, ph := 0.0, k := 1.0, a := 1.0) -> void:
	var saved_alpha := alpha
	alpha = a
	xf = Transform2D(0.0, Vector2(k, k), 0.0, Vector2(x, y))
	var b := absf(sin(t * 14)) * 2 if moving else sin(t * 2 + ph) * 0.8
	var yy := -b
	ell(0, 0, 10, 4, Color(0, 0, 0, 0.3))
	rect(-5, yy - 10, 4, 10, Color.html(pal.pants))
	rect(1, yy - 10, 4, 10, Color.html(pal.pants))
	poly([-9, yy - 7, 9, yy - 7, 6, yy - 25, -6, yy - 25], Color.html(pal.shirt))
	rect(-8, yy - 12, 16, 3, Color.html(pal.trim))
	ell(0, yy - 31, 7, 7, Color.html(pal.skin))
	if pal.has("beard") and front:
		poly([-6, yy - 30, 6, yy - 30, 0, yy - 19], Color.html(pal.beard))
	ell(0, yy - 32, 7.5, 7.5, Color.html(pal.hair), 0, PI, TAU)
	if front:
		ell(-2.5, yy - 30, 1.2, 1.5, Color.html("#1b1b1b"))
		ell(2.5, yy - 30, 1.2, 1.5, Color.html("#1b1b1b"))
	else:
		ell(0, yy - 30, 7, 5, Color.html(pal.hair))
	if pal.has("band"):
		rect(-7.5, yy - 35, 15, 2.5, Color.html(pal.band))
	if pal.has("cap"):
		ell(0, yy - 34, 8, 8, Color.html(pal.cap), 0, PI, TAU)
		rect(0, yy - 35, 11, 2, Color.html(pal.cap))
	if pal.has("hat"):
		ell(0, yy - 37, 11, 3.2, Color.html(pal.hat))
		poly([-7, yy - 37, 7, yy - 37, 1, yy - 60], Color.html(pal.hat))
	if pal.has("cls"):
		_accessory(pal.cls, yy)
	xf = Transform2D.IDENTITY
	alpha = saved_alpha
