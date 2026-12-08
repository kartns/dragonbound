// Tall-grass pictures sway in the wind: the top of each picture (UV.y = 0) moves, the foot stays put.
// Each clump bends as one piece: every corner works out the clump's foot and takes its phase from
// there (taking it from the corner itself stretched the clump's top like rubber). Gusts, slow bands of
// stronger wind, roll across the field; the grass leans with them and flutters a little as they pass.
shader_type canvas_item;

const float CLUMP_H = 27.0;  // about world.gd GRASS_H, to find the foot from a corner

void vertex() {
	float tip = 1.0 - UV.y;
	float w = CLUMP_H * TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x;
	vec2 f = VERTEX + vec2((0.5 - UV.x) * w, tip * CLUMP_H);
	float g = 0.5 + 0.5 * sin(TIME * 0.9 - f.x * 0.011 - f.y * 0.022);
	g = g * g * g;
	float dx = 3.2 * g + (0.5 + 1.0 * g) * sin(TIME * 2.6 + f.x * 0.05 + f.y * 0.09);
	VERTEX.x += dx * tip;
	VERTEX.y += abs(dx) * 0.18 * tip;  // bending lowers the tips a little
}
