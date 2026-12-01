extends RefCounted
## Procedural art: beasts (dragons, hounds, felines, birds) and people drawn with shapes.
## Usage inside a CanvasItem's _draw():  var art := Art.new(self); art.creature(...)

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


## Draw a beast of species `sp_id` with its feet at (x, y), facing right (or left if `flip`).
## The body shape follows the species' type: Dragon, Hound, Feline or Flying.
## opts: phase, alpha, flash (0..1), lift
func creature(sp_id: String, x: float, y: float, s: float, flip: bool, t: float, opts := {}) -> void:
	var S: Dictionary = Data.game.species[sp_id]
	var sz := float(S.get("size", 1.0))
	var ph := float(opts.get("phase", 0.0))
	var ghost: bool = S.get("ghost", false)
	var saved_alpha := alpha
	var saved_flash := flash
	alpha = float(opts.get("alpha", 1.0)) * (0.72 if ghost else 1.0)
	flash = float(opts.get("flash", 0.0))
	xf = Transform2D(0.0, Vector2((-1.0 if flip else 1.0) * s * sz, s * sz), 0.0, Vector2(x, y))
	var lift := float(opts.get("lift", 0.0)) + (10.0 if ghost else 0.0)
	match S.get("type", "Dragon"):
		"Hound":
			_hound(S, t, ph, lift)
		"Feline":
			_feline(S, t, ph, lift)
		"Flying":
			_bird(S, t, ph, lift)
		"Plant":
			_plant(S, t, ph, lift)
		"Rodent":
			_rodent(S, t, ph, lift)
		"Bug":
			_bug(S, t, ph, lift)
		_:
			_dragon(S, t, ph, lift)
	xf = Transform2D.IDENTITY
	alpha = saved_alpha
	flash = saved_flash


func _glow(S: Dictionary, y: float, r: float) -> void:
	if S.get("glow", false):
		for i in 4:
			ell(0, y, r - i * r / 5.0, r - i * r / 5.0, Color(1, 0.94, 0.67, 0.1))


func _dragon(S: Dictionary, t: float, ph: float, lift: float) -> void:
	var nat := Color.html(Data.game.natures[S.el])
	var body := Color.html(S.col)
	var dark := Color.html(S.dark)
	ell(0, 0, 46, 9, Color(0, 0, 0, 0.28))
	_glow(S, -40, 78)
	var bob := sin(t * 3 + ph) * 3
	var flap := sin(t * 5 + ph)
	xf = xf.translated_local(Vector2(0, -bob - lift))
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


# ---------- hounds ----------

## A sturdy pup: big head, floppy ear, wagging tail with a tuft in its nature's colour.
## Species flags: "mane" (tufts along the neck in the nature colour).
func _hound(S: Dictionary, t: float, ph: float, lift: float) -> void:
	var nat := Color.html(Data.game.natures[S.el])
	var body := Color.html(S.col)
	var dark := Color.html(S.dark)
	var belly := Color.html(S.belly)
	ell(0, 0, 40, 8, Color(0, 0, 0, 0.28))
	_glow(S, -36, 66)
	var bob := absf(sin(t * 3 + ph)) * 2.5
	xf = xf.translated_local(Vector2(0, -bob - lift))
	# tail wags quickly
	var wag := sin(t * 9 + ph) * 7
	var tail_tip := Vector2(-36 + wag * 0.4, -58 + absf(wag) * 0.3)
	stroke_quad(Vector2(-22, -30), Vector2(-36, -36), tail_tip, 8, body)
	poly([tail_tip.x - 7, tail_tip.y + 3, tail_tip.x - 1, tail_tip.y - 12, tail_tip.x + 6, tail_tip.y + 2], nat)
	poly([tail_tip.x - 3, tail_tip.y + 1, tail_tip.x + 1, tail_tip.y - 6, tail_tip.x + 4, tail_tip.y + 1], Color.html("#ffe08a"))
	# far legs
	rect(-20, -18, 9, 18, dark)
	rect(15, -18, 9, 18, dark)
	# body
	ell(0, -26, 28, 15, body)
	ell(4, -19, 18, 7, belly)
	# near legs and paws
	rect(-14, -18, 9, 18, body)
	rect(20, -18, 9, 18, body)
	for fx in [-14, 20]:
		ell(fx + 5, -1, 6, 3, belly)
	# neck and head
	ell(19, -36, 13, 13, body)
	if S.get("mane", false):
		for i in 3:
			var mx := 8.0 + i * 7
			poly([mx - 5, -42 + i * 2, mx, -56 + i * 3, mx + 5, -42 + i * 2], nat)
	ell(30, -50, 17, 15, body)
	ell(43, -43, 11, 7.5, belly)
	ell(53, -46, 3.8, 3, Color.html("#2a1a14"))
	ell(46, -37, 2.6, 3.2, Color.html("#ff7b8a"))  # tongue
	# eye with a sparkle
	ell(37, -53, 3.4, 3.8, Color.html(S.get("eye", "#2a1a14")))
	ell(38.2, -54.6, 1.2, 1.2, Color.WHITE)
	# floppy ear, drawn over the head
	poly([28, -63, 17, -62, 12, -46, 17, -38, 25, -45], dark)


# ---------- felines ----------

## A slender cat: pointed ears, almond eyes, whiskers and a long swishing tail.
## Species flags: "stripes" (marks on the back in the nature colour).
func _feline(S: Dictionary, t: float, ph: float, lift: float) -> void:
	var nat := Color.html(Data.game.natures[S.el])
	var body := Color.html(S.col)
	var dark := Color.html(S.dark)
	var belly := Color.html(S.belly)
	ell(0, 0, 38, 7, Color(0, 0, 0, 0.28))
	_glow(S, -36, 62)
	var bob := sin(t * 2.4 + ph) * 1.5
	xf = xf.translated_local(Vector2(0, -bob - lift))
	# long tail curling up behind
	var sway := sin(t * 2 + ph) * 8
	var tail_tip := Vector2(-38 + sway, -72)
	stroke_quad(Vector2(-20, -30), Vector2(-50, -30), tail_tip, 6, body)
	ell(tail_tip.x, tail_tip.y, 3.5, 3.5, nat)
	# far legs
	rect(-19, -21, 6, 21, dark)
	rect(15, -21, 6, 21, dark)
	# body
	ell(0, -30, 26, 11, body)
	ell(3, -24, 16, 5, belly)
	if S.get("stripes", false):
		for i in 3:
			var sx := -12.0 + i * 9
			poly([sx, -40, sx + 4, -40, sx + 2, -31], nat)
	# near legs and paws
	rect(-14, -21, 6, 21, body)
	rect(20, -21, 6, 21, body)
	for fx in [-14, 20]:
		ell(fx + 3, -1, 4.5, 2.5, belly)
	# neck and head
	ell(20, -39, 8, 10, body)
	ell(29, -50, 13, 11, body)
	# ears
	poly([19, -55, 20, -72, 29, -59], body)
	poly([21, -58, 22, -67, 26, -59], Color.html("#ff9fb8"))
	poly([29, -59, 36, -73, 39, -56], body)
	poly([31, -59, 35, -68, 37, -57], Color.html("#ff9fb8"))
	# muzzle, nose, eye, whiskers
	ell(38, -46, 6.5, 4.5, belly)
	poly([42, -50, 45.5, -50, 43.7, -47.5], Color.html("#ff7b9c"))
	ell(34, -53, 3.4, 2.5, Color.html(S.get("eye", "#ffd84a")))
	ell(34.6, -53, 0.9, 2.3, Color.html("#141018"))
	var wc := Color(1, 1, 1, 0.55)
	line(Vector2(41, -46), Vector2(53, -49), 0.8, wc)
	line(Vector2(41, -45), Vector2(53, -44), 0.8, wc)


# ---------- birds ----------

func _feather_wing(x: float, y: float, c: Color, sz: float, flap: float, back: bool) -> void:
	var saved := xf
	xf = xf.translated_local(Vector2(x, y)).scaled_local(Vector2(sz * (0.85 if back else 1.0), sz * (0.45 + 0.55 * flap) * (0.9 if back else 1.0)))
	poly([0, 0, -4, -26, -14, -40, -28, -42, -40, -34, -36, -22, -24, -8], c)
	line(Vector2(-6, -6), Vector2(-26, -36), 1.5, Color(1, 1, 1, 0.3))
	line(Vector2(-10, -4), Vector2(-36, -28), 1.5, Color(1, 1, 1, 0.3))
	xf = saved


## A small round bird hovering above the ground, flapping hard.
## Species flags: "wing" (wing size), "crest" (head feathers in the nature colour).
func _bird(S: Dictionary, t: float, ph: float, lift: float) -> void:
	var nat := Color.html(Data.game.natures[S.el])
	var body := Color.html(S.col)
	var dark := Color.html(S.dark)
	var belly := Color.html(S.belly)
	ell(0, 0, 26, 5, Color(0, 0, 0, 0.22))
	_glow(S, -44, 60)
	var hover := 14.0 + sin(t * 3 + ph) * 4
	var flap := (sin(t * 9 + ph) + 1.0) / 2.0
	var wsz := float(S.get("wing", 1.0))
	xf = xf.translated_local(Vector2(0, -hover - lift))
	# tucked legs
	line(Vector2(-3, -24), Vector2(-6, -15), 2, Color.html("#e09a2b"))
	line(Vector2(5, -24), Vector2(3, -15), 2, Color.html("#e09a2b"))
	# tail feathers
	poly([-16, -36, -42, -48, -46, -40, -42, -30, -16, -28], dark)
	poly([-36, -45, -46, -40, -40, -38], nat)
	_feather_wing(-2, -44, dark, wsz, flap, true)
	# body and head
	ell(0, -36, 20, 16, body)
	ell(6, -31, 13, 10, belly)
	ell(18, -52, 12, 11, body)
	if S.get("crest", false):
		poly([10, -59, 2, -74, 15, -62], nat)
		poly([14, -61, 12, -77, 20, -62], nat)
	poly([28, -55, 39, -51, 28, -47], Color.html("#f2b134"))
	ell(22, -54, 3, 3.2, Color.html(S.get("eye", "#14121c")))
	ell(23, -55.2, 1, 1, Color.WHITE)
	_feather_wing(4, -42, body, wsz, flap, false)


# ---------- plants ----------

## A walking seed sprout: round bulb body, root feet, two leaves on top that sway.
func _plant(S: Dictionary, t: float, ph: float, lift: float) -> void:
	var nat := Color.html(Data.game.natures[S.el])
	var body := Color.html(S.col)
	var dark := Color.html(S.dark)
	var belly := Color.html(S.belly)
	ell(0, 0, 26, 6, Color(0, 0, 0, 0.28))
	_glow(S, -30, 50)
	var hop := absf(sin(t * 3 + ph)) * 3
	xf = xf.translated_local(Vector2(0, -hop - lift))
	# root feet
	for fx in [-8.0, 8.0]:
		ell(fx, -3, 7, 3.5, dark)
		line(Vector2(fx - 4, -1), Vector2(fx - 9, 2), 1.5, dark)
		line(Vector2(fx + 3, -1), Vector2(fx + 7, 2), 1.5, dark)
	# bulb body
	ell(0, -22, 18, 20, body)
	ell(3, -17, 11, 12, belly)
	# stubby leaf arm, low on the side
	poly([12, -12, 24, -8, 17, -4], nat.darkened(0.15))
	# stem and swaying leaves
	rect(-1.5, -50, 3, 10, dark)
	var saved := xf
	xf = xf.translated_local(Vector2(0, -50)).rotated_local(sin(t * 2 + ph) * 0.18)
	poly([0, 0, -10, -10, -24, -10, -16, -2], nat.darkened(0.1))
	line(Vector2(0, 0), Vector2(-20, -8), 1, dark)
	poly([0, 0, 8, -14, 22, -18, 16, -5], nat)
	line(Vector2(0, 0), Vector2(18, -15), 1, dark)
	xf = saved
	# face
	ell(6, -27, 2.6, 3.2, Color.html(S.get("eye", "#14121c")))
	ell(13, -27, 2.2, 3, Color.html(S.get("eye", "#14121c")))
	ell(6.8, -28.2, 0.9, 0.9, Color.WHITE)
	ell(13.6, -28.2, 0.8, 0.8, Color.WHITE)
	ell(10, -20, 2.5, 1.2, dark)


# ---------- rodents ----------

## A stocky mouse standing on its hind legs: round ears, long tail, bandaged fists, a headband.
## Species fields: "band" (headband colour).
func _rodent(S: Dictionary, t: float, ph: float, lift: float) -> void:
	var body := Color.html(S.col)
	var dark := Color.html(S.dark)
	var belly := Color.html(S.belly)
	var pink := Color.html("#ef9aa8")
	var wrap := Color.html("#f4efe4")
	ell(0, 0, 26, 6, Color(0, 0, 0, 0.28))
	_glow(S, -32, 52)
	var bob := sin(t * 4 + ph) * 1.5
	xf = xf.translated_local(Vector2(0, -absf(bob) - lift))
	# long thin tail
	var sway := sin(t * 2.5 + ph) * 5
	stroke_quad(Vector2(-10, -10), Vector2(-30, -4), Vector2(-36 + sway, -24), 3, pink)
	# feet
	ell(-6, -2, 7, 3, dark)
	ell(9, -2, 7, 3, dark)
	# back fist (guard up)
	ell(-9, -32, 5, 5, wrap.darkened(0.2))
	# body
	ell(0, -22, 15, 19, body)
	ell(3, -19, 9, 13, belly)
	# head and ears
	ell(-4, -61, 7, 7, body)
	ell(-4, -61, 4.5, 4.5, pink)
	ell(10, -62, 7, 7, body)
	ell(10, -62, 4.5, 4.5, pink)
	ell(5, -48, 12, 11, body)
	if S.has("band"):
		poly([-6, -55, 16, -56, 16, -52, -6, -51], Color.html(S.band))
		poly([-6, -54, -14, -50, -12, -47, -6, -51], Color.html(S.band))
	ell(15, -45, 6, 4.5, belly)
	ell(20.5, -46, 2.2, 2, Color.html("#ff7b9c"))
	ell(10, -49, 2.4, 2.8, Color.html(S.get("eye", "#14121c")))
	ell(10.8, -50.2, 0.9, 0.9, Color.WHITE)
	var wc := Color(1, 1, 1, 0.5)
	line(Vector2(17, -44), Vector2(26, -46), 0.8, wc)
	line(Vector2(17, -43), Vector2(26, -41), 0.8, wc)
	# front fist jabs
	var jab := absf(sin(t * 4 + ph)) * 4
	ell(16 + jab, -28, 5.5, 5.5, wrap)
	line(Vector2(13 + jab, -30), Vector2(19 + jab, -30), 1, wrap.darkened(0.25))


# ---------- bugs ----------

## A round beetle with a spotted shell, six little legs, antennae and small wings buzzing behind the shell.
func _bug(S: Dictionary, t: float, ph: float, lift: float) -> void:
	var nat := Color.html(Data.game.natures[S.el])
	var body := Color.html(S.col)
	var dark := Color.html(S.dark)
	ell(0, 0, 30, 6, Color(0, 0, 0, 0.28))
	_glow(S, -26, 50)
	var bob := sin(t * 3 + ph) * 1.2
	xf = xf.translated_local(Vector2(0, -bob - lift))
	# far legs
	for lx in [-10.0, 2.0, 14.0]:
		line(Vector2(lx, -10), Vector2(lx - 3, -1), 2, dark.darkened(0.3))
	# buzzing wings behind the shell
	var buzz := 0.55 + 0.45 * absf(sin(t * 26 + ph))
	ell(-10, -36, 16, 7 * buzz, Color(nat, 0.45), -0.5)
	ell(-2, -38, 14, 6 * buzz, Color(1, 1, 1, 0.35), -0.8)
	# underside and head
	ell(0, -13, 22, 9, dark)
	ell(20, -15, 8, 7, dark)
	# shell (top half dome), highlight and spots
	ell(-3, -14, 24, 20, body, 0, PI, TAU)
	line(Vector2(-3, -34), Vector2(-3, -14), 1.2, dark)
	ell(-11, -26, 7, 3.5, Color(1, 1, 1, 0.3))
	for sp in [Vector2(-13, -19), Vector2(4, -25), Vector2(9, -18)]:
		ell(sp.x, sp.y, 3, 3, nat)
	# near legs
	for lx in [-6.0, 6.0, 18.0]:
		line(Vector2(lx, -9), Vector2(lx + 2, 0), 2, dark)
	# face and antennae
	ell(23, -17, 2.8, 3, Color.html("#f4efe4"))
	ell(24, -17, 1.4, 1.8, Color.html(S.get("eye", "#14121c")))
	var wig := sin(t * 3 + ph) * 2
	line(Vector2(22, -21), Vector2(30 + wig, -34), 1.2, dark)
	line(Vector2(19, -21), Vector2(23 + wig, -37), 1.2, dark)
	ell(30 + wig, -34, 2, 2, nat)
	ell(23 + wig, -37, 2, 2, nat)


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
