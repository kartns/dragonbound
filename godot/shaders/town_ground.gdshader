// Emberhold's streets and squares, drawn over the town's paving and street tiles (world.gd
// _paint_town_ground). UV is the position on the map in tiles, so the pattern runs on from tile to tile;
// COLOR.r is 1 on the streets (path tiles), 0 on the paving. Big flagstones on the squares, cobbles on
// the streets (owner's pick, version F: the first, smaller stones were "too much information").
shader_type canvas_item;

uniform vec4 paving : source_color = vec4(0.651, 0.612, 0.557, 1.0);  // palette PAVING
uniform vec4 street : source_color = vec4(0.70, 0.60, 0.47, 1.0);
uniform float cobble_n = 2.0;  // cobbles across a tile
uniform vec2 flag_n = vec2(0.67, 1.34);  // flagstones a tile: along x, rows along y
uniform float gap_dark = 0.3;  // how much darker the gaps between stones are

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

// Cobbles: Voronoi cells. Returns the stone's shade (0 in the gaps) and its random tone.
vec3 cobble(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 9.0;
	float d2 = 9.0;
	vec2 cell = vec2(0.0);
	vec2 rel = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = 0.15 + 0.7 * hash2(i + g);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				cell = i + g;
				rel = r;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float edge = sqrt(d2) - sqrt(d1);
	float w = fwidth(edge) + 0.001;
	float t = 0.016 * cobble_n;  // gaps about the same width whatever the size
	float stone = smoothstep(t, t + w * 1.5, edge);
	// rounded: lighter on the side facing the light (up-left on screen is -x, -y in tile space)
	float light = clamp(0.5 + 0.9 * dot(normalize(rel + 0.0001), vec2(0.7, 0.7)) * min(1.0, sqrt(d1) * 2.2), 0.0, 1.0);
	return vec3(stone, hash1(cell), light);
}

// Flagstones: staggered slabs, flag_n.y rows a tile, flag_n.x slabs a row.
vec3 flag(vec2 p) {
	vec2 q = p * flag_n;
	float row = floor(q.y);
	q.x += 0.5 * mod(row, 2.0) + 0.23 * hash1(vec2(row, 7.0));
	vec2 cell = floor(q);
	vec2 f = fract(q);
	float e = min(min(f.x, 1.0 - f.x) / flag_n.x, min(f.y, 1.0 - f.y) / flag_n.y);  // distance to the edge, in tiles
	float w = fwidth(e) + 0.0005;
	float stone = smoothstep(0.012, 0.012 + w * 1.5, e);
	float bevel = smoothstep(0.012, 0.05, e);
	// a crack across some slabs
	float h = hash1(cell + 3.1);
	float crack = 1.0;
	if (h < 0.18) {
		float c = abs((f.y - 0.5) - (f.x - 0.5) * (h * 4.0 - 0.4));
		crack = smoothstep(0.0, 0.03, c);
	}
	return vec3(stone * mix(0.85, 1.0, crack), hash1(cell), mix(0.35, 0.6, bevel) + 0.25 * (1.0 - f.y));
}

void fragment() {
	bool is_street = COLOR.r > 0.5;
	vec2 p = UV;
	vec4 base = is_street ? street : paving;
	vec3 s = is_street ? cobble(p * cobble_n) : flag(p);
	float tone = 0.88 + 0.22 * s.y;
	vec3 col = base.rgb * tone * (0.9 + 0.2 * s.z);
	vec3 gap = base.rgb * (1.0 - gap_dark);
	COLOR = vec4(mix(gap, col, s.x), 1.0);
}
