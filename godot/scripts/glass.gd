extends ColorRect
## A disc of "liquid glass" (shaders/liquid_glass.gdshader) for the touch controls: the stick's
## base and knob and the A and B buttons. A square rect a little bigger than the disc, so its
## soft shadow fits; place it by its middle with `place`.
## Use with: const Glass := preload("res://scripts/glass.gd")

const SHADER := preload("res://shaders/liquid_glass.gdshader")
const MARGIN := 0.16  # room for the shadow, as a share of the radius

var radius := 40.0
var mat: ShaderMaterial


func setup(p_radius: float, p_tint: Color, tint_mix := 0.12) -> void:
	radius = p_radius
	var half := radius * (1.0 + MARGIN)
	size = Vector2(half, half) * 2.0
	color = Color.WHITE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("tint", p_tint)
	mat.set_shader_parameter("tint_mix", tint_mix)
	mat.set_shader_parameter("inner", 1.0 / (1.0 + MARGIN))
	mat.set_shader_parameter("radius_px", radius)
	material = mat


## Put the disc's middle at `c` (in the parent's coordinates).
func place(c: Vector2) -> void:
	position = c - size * 0.5


func set_press(v: float) -> void:
	mat.set_shader_parameter("press", v)


func set_tint(c: Color, amount: float) -> void:
	mat.set_shader_parameter("tint", c)
	mat.set_shader_parameter("tint_mix", amount)
