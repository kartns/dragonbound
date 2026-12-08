// Campfire flames on the map (the shrines' fire rings), the 2D twin of beast_fire.gdshader: a teardrop
// torn into flickering tongues by scrolling noise, in hard colour bands. world.gd draws each flame as a
// rect (UV 0..1) and passes a seed in COLOR.r; a rect with COLOR.g = 1 is the warm glow on the ground.
// The rooms' fireplaces also use COLOR.b: 1 = sparks rising through the rect, 0.5 = a bed of glowing coals.
shader_type canvas_item;

uniform vec4 col_core : source_color = vec4(1.0, 0.95, 0.62, 1.0);
uniform vec4 col_mid : source_color = vec4(1.0, 0.64, 0.14, 1.0);
uniform vec4 col_edge : source_color = vec4(0.93, 0.27, 0.07, 1.0);
uniform vec4 col_rim : source_color = vec4(0.45, 0.07, 0.04, 1.0);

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
	float seed = COLOR.r * 37.0;
	float t = TIME + seed;
	if (COLOR.b > 0.75) {
		// sparks: a few bright dots rising from the bottom, drifting, fading out as they climb
		const vec2 SPARKS_RECT = vec2(16.0, 24.0);  // the sparks rect in world.gd, map pixels
		float best = 0.0;
		for (int i = 0; i < 7; i++) {
			float fi = float(i);
			float life = fract(t * (0.45 + 0.35 * hash(vec2(fi, 1.7))) + hash(vec2(fi, seed)));
			vec2 sp = vec2(0.5 + (hash(vec2(fi, 5.3)) - 0.5) * 0.7 + sin(life * 7.0 + fi * 2.1) * 0.1, 1.0 - life);
			vec2 d = (UV - sp) * SPARKS_RECT;  // map pixels from the spark
			float on = step(length(d), 0.7) * (1.0 - life * life) * step(0.04, life);
			best = max(best, on);
		}
		if (best <= 0.05) {
			discard;
		}
		COLOR = vec4(mix(col_edge.rgb, col_core.rgb, best), best);
	} else if (COLOR.b > 0.25) {
		// the coals: an ellipse of embers that brighten and dim in slow patches, in hard bands
		vec2 q = UV * 2.0 - 1.0;
		float d = length(q);
		if (d > 1.0) {
			discard;
		}
		float n = vnoise(UV * vec2(9.0, 4.0) + vec2(seed, 0.0)) * 0.55
			+ vnoise(UV * vec2(5.0, 2.0) + vec2(t * 0.9, -t * 0.6)) * 0.45;
		float v = n * (1.15 - d * 0.6);
		vec3 c = col_rim.rgb;
		if (v > 0.34) c = col_edge.rgb;
		if (v > 0.5) c = col_mid.rgb;
		if (v > 0.66) c = col_core.rgb;
		COLOR = vec4(c, smoothstep(1.0, 0.85, d));
	} else if (COLOR.g > 0.5) {
		// the glow: a soft warm ellipse that flickers with the fire
		float d = length(UV * 2.0 - 1.0);
		float a = clamp(1.0 - d, 0.0, 1.0);
		float flick = 0.8 + 0.12 * sin(t * 9.0) + 0.08 * sin(t * 23.0);
		COLOR = vec4(1.0, 0.62, 0.22, a * a * 0.5 * flick);
	} else {
		vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);  // x -0.5..0.5, y 0 at the bottom .. 1 at the top
		float n = vnoise(vec2(p.x * 5.0, p.y * 4.0 - t * 3.2)) * 0.65
			+ vnoise(vec2(p.x * 11.0 + 3.0, p.y * 9.0 - t * 5.5)) * 0.35;
		p.x += sin(p.y * 5.0 - t * 4.0) * 0.05 * p.y + (n - 0.5) * 0.2 * p.y;
		float r = 0.36;
		float w = p.y < r ? sqrt(max(0.0, r * r - (r - p.y) * (r - p.y))) : r * pow(max(0.0, 1.0 - (p.y - r) / (1.0 - r)), 0.85);
		float f = 1.0 - abs(p.x) / max(w, 0.001);
		f -= (n - 0.3) * 0.95 * smoothstep(0.25, 1.0, p.y);
		if (f <= 0.0) {
			discard;
		}
		vec3 c = col_rim.rgb;
		if (f > 0.1) c = col_edge.rgb;
		if (f > 0.38) c = col_mid.rgb;
		if (f > 0.6 + p.y * 0.3) c = col_core.rgb;
		COLOR = vec4(c, smoothstep(0.0, 0.05, f));
	}
}
