// The animated water tile (Super Retro World water animation: a 16 x 16 pixel tile, 5 frames side by
// side) laid on the water tiles. world.gd gives every corner of a water diamond its tile coordinates
// as UV, so the pattern runs on across neighbouring tiles; `repeat` tiles per map tile side.
shader_type canvas_item;

uniform sampler2D sheet : filter_nearest, repeat_disable;
uniform float frames = 5.0;
uniform float fps = 5.0;
uniform float repeat = 1.0;
// the sheet's two cyans are mapped onto the game's lake colours (palette.gd WATER_DEEP / WATER_LIGHT)
uniform vec4 deep : source_color = vec4(0.247, 0.525, 0.690, 1.0);
uniform vec4 light : source_color = vec4(0.486, 0.753, 0.847, 1.0);

void fragment() {
	vec2 t = fract(UV * repeat);
	float f = mod(floor(TIME * fps), frames);
	// stay half a texel inside each frame, so neighbouring frames never bleed in
	t = clamp(t, vec2(0.5 / 16.0), vec2(1.0 - 0.5 / 16.0));
	vec4 c = texture(sheet, vec2((t.x + f) / frames, t.y));
	float k = clamp((c.g - 0.80) / (0.918 - 0.80), 0.0, 1.0);  // 0 on the darker cyan (g 204), 1 on the lighter (g 234)
	COLOR = vec4(mix(deep.rgb, light.rgb, k), c.a) * COLOR;
}
