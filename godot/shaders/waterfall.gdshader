// The waterfall picture (Cenji HERO_06_MultiWaterfall, baked by tools/nature_bake): its teal water is
// drawn in the lake's two colours only (owner: "the same colour as the water below ... the same palette";
// palette WATER_DEEP / WATER_LIGHT, like water_tiles.gdshader): deep blue with streaks of the light blue
// running down it, so the water seems to fall. The rocks, moss and foam are left as baked.
shader_type canvas_item;

uniform vec3 deep : source_color = vec3(0.247, 0.525, 0.690);
uniform vec3 light : source_color = vec3(0.486, 0.753, 0.847);
uniform float speed = 0.15;    // picture heights per second (owner: slower; it was 0.35)
uniform float streaks = 26.0;  // light streaks over the picture's height

float hash(float n) { return fract(sin(n * 91.345) * 47453.17); }

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	// the water is teal: blue and green well above red, and blue not below green (moss is greener)
	float water = smoothstep(0.08, 0.18, c.b - c.r) * smoothstep(-0.06, 0.0, c.b - c.g);
	if (water > 0.0 && c.a > 0.0) {
		// streaks falling down, each column of the picture with its own phase and length
		float col = floor(UV.x * 90.0);
		float t = fract(UV.y * streaks - TIME * speed * streaks + hash(col) * 7.0);
		float streak = smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.15, 0.45 + 0.3 * hash(col + 3.1), t));
		vec3 base = streak > 0.5 ? light : deep;  // only the lake's two colours, hard-edged like its pixels
		c.rgb = mix(c.rgb, base, water);
	}
	COLOR = c;
}
