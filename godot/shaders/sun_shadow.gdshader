shader_type canvas_item;
// The shadows the sun (or the moon) casts on the ground (daynight.gd lays each picture flat on the
// ground, away from the sun). The picture's shape becomes a solid silhouette in `tint` (Pal.SHADOW, its
// alpha the strength for the time of day).

uniform vec4 tint = vec4(0.14, 0.11, 0.2, 0.36);

void fragment() {
	float a = texture(TEXTURE, UV).a;
	COLOR = vec4(tint.rgb, tint.a * step(0.45, a));
}
