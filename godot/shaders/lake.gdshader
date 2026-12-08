// The lake with a smooth, rounded shore (VISUAL_IDEAS.md 2). world.gd _paint_lake draws one fine
// mesh over the lake and its beach: UV is the map tile position (so the water pattern runs on like
// water_tiles.gdshader), COLOR.r how much water is around (a blurred map of the water tiles) and
// COLOR.g the same for water and sand together. The shore is where they cross 0.5.
shader_type canvas_item;

uniform sampler2D sheet : filter_nearest, repeat_disable;
uniform float frames = 5.0;
uniform float fps = 5.0;
// palette.gd WATER_DEEP / WATER_LIGHT / SAND
uniform vec4 deep : source_color = vec4(0.247, 0.525, 0.690, 1.0);
uniform vec4 light : source_color = vec4(0.486, 0.753, 0.847, 1.0);
uniform vec4 sand : source_color = vec4(0.863, 0.776, 0.565, 1.0);
// 0: the shore only; 1: with foam at the water's edge, a lighter shallow band and wet sand
uniform int style = 1;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float w = COLOR.r;
	float s = COLOR.g;
	// the water laps up and down the beach a little, in a slow wave along the shore
	float lap = 0.018 * sin(TIME * 1.2 + (UV.x + UV.y) * 0.8);
	if (w >= 0.5) {
		vec2 t = clamp(fract(UV), vec2(0.5 / 16.0), vec2(1.0 - 0.5 / 16.0));
		float f = mod(floor(TIME * fps), frames);
		vec4 c = texture(sheet, vec2((t.x + f) / frames, t.y));
		float k = clamp((c.g - 0.80) / (0.918 - 0.80), 0.0, 1.0);
		vec3 col = mix(deep.rgb, light.rgb, k);
		if (style >= 1) {
			if (w < 0.535 + lap)
				col = mix(light.rgb, vec3(1.0), 0.55);  // foam where the water meets the sand
			else if (w < 0.64 + lap * 0.5)
				col = mix(col, light.rgb, 0.45);  // shallow water
		}
		COLOR = vec4(col, 1.0);
	} else if (s >= 0.5) {
		// sand, with a few darker grains on the water tile's 16 x 16 grid
		vec3 col = sand.rgb;
		float g = hash(floor(UV * 16.0));
		if (g > 0.86)
			col *= 0.93;
		else if (g < 0.06)
			col *= 1.04;
		if (style >= 1 && w > 0.41 + lap)
			col *= vec3(0.86, 0.84, 0.82);  // wet sand
		COLOR = vec4(col, 1.0);
	} else {
		COLOR = vec4(0.0);
	}
}
