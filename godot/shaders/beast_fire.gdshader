shader_type spatial;
// A cartoon flame on a quad that always faces the camera (used by beast3d.gd on every node named
// "*Fire" in a beast's model, for example Emberpup's tail tip). A teardrop shape whose top is torn
// into flickering tongues by scrolling noise, in hard colour bands (core, middle, edge, dark rim).
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

uniform vec4 col_core : source_color = vec4(1.0, 0.95, 0.62, 1.0);
uniform vec4 col_mid : source_color = vec4(1.0, 0.64, 0.14, 1.0);
uniform vec4 col_edge : source_color = vec4(0.93, 0.27, 0.07, 1.0);
uniform vec4 col_rim : source_color = vec4(0.45, 0.07, 0.04, 1.0);
uniform float speed = 1.0;
uniform float seed = 0.0;
uniform float flash = 0.0;

void vertex() {
	// face the camera but keep the node's position and scale; the flame stays upright while the tail wags
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float t = TIME * speed + seed;
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);  // x -0.5..0.5, y 0 at the bottom .. 1 at the top
	float n = vnoise(vec2(p.x * 5.0, p.y * 4.0 - t * 3.2)) * 0.65
		+ vnoise(vec2(p.x * 11.0 + 3.0, p.y * 9.0 - t * 5.5)) * 0.35;
	// sway, more toward the top
	p.x += sin(p.y * 5.0 - t * 4.0) * 0.05 * p.y + (n - 0.5) * 0.2 * p.y;
	// teardrop: a round bottom (a circle of radius r) narrowing to a point at the top
	float r = 0.36;
	float w = p.y < r ? sqrt(max(0.0, r * r - (r - p.y) * (r - p.y))) : r * pow(max(0.0, 1.0 - (p.y - r) / (1.0 - r)), 0.85);
	float f = 1.0 - abs(p.x) / max(w, 0.001);
	f -= (n - 0.3) * 0.95 * smoothstep(0.25, 1.0, p.y);  // tongues that flicker at the top
	if (f <= 0.0) {
		discard;
	}
	vec3 c = col_rim.rgb;
	if (f > 0.1) c = col_edge.rgb;
	if (f > 0.38) c = col_mid.rgb;
	if (f > 0.6 + p.y * 0.3) c = col_core.rgb;
	ALBEDO = mix(c, vec3(1.0), clamp(flash, 0.0, 1.0));
	ALPHA = smoothstep(0.0, 0.05, f);
}
