// Tall-grass pictures sway in the wind: the top of each picture (UV.y = 0) moves, the foot stays put.
// The phase follows the position, so the wind runs across the field in waves.
shader_type canvas_item;

void vertex() {
	float tip = 1.0 - UV.y;
	VERTEX.x += sin(TIME * 2.2 + VERTEX.x * 0.03 + VERTEX.y * 0.06) * 2.5 * tip;
}
