// Moves the island's animated bits on the GPU, so the map never has to be redrawn per frame.
// world.gd puts an animation id in UV.x (0 = still) and a phase in UV.y (see scripts/geo.gd).
shader_type canvas_item;

void vertex() {
	float m = UV.x;
	float ph = UV.y;
	if (m > 1.5 && m < 2.5) {
		// 2: water surface shimmers
		COLOR.rgb *= 1.0 + sin(TIME * 2.0 + ph) * 0.09;
	} else if (m > 2.5 && m < 3.5) {
		// 3: wave highlight drifts sideways
		VERTEX.x += sin(TIME * 1.5 + ph) * 6.0;
	} else if (m > 3.5 && m < 4.5) {
		// 4: tip of a grass blade sways
		VERTEX.x += sin(TIME * 2.0 + ph) * 2.0;
	} else if (m > 4.5 && m < 5.5) {
		// 5: gem or material pickup bobs
		VERTEX.y += sin(TIME * 3.0 + ph) * 2.0;
	} else if (m > 5.5 && m < 6.5) {
		// 6: shrine crystal bobs
		VERTEX.y += sin(TIME * 2.0) * 3.0;
	} else if (m > 6.5 && m < 7.5) {
		// 7: shrine glow bobs and pulses
		VERTEX.y += sin(TIME * 2.0) * 3.0;
		COLOR.a = 0.25 + 0.15 * sin(TIME * 3.0);
	}
}
