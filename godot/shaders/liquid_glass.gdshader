shader_type canvas_item;
// "Liquid glass" disc for the touch controls (2026-12-10, owner: "let's try liquid glass for joystick
// and buttons"): a clear lens over the map. What lies behind it is blurred a little, bent inward
// toward the rim like a thick drop of glass, lifted and lightly tinted, with a bright rim lit from
// the top left, a soft highlight, a darker lower edge and a soft shadow round it. Drawn on a square
// ColorRect (glass.gd); the disc fills `inner` of its half-size, the rest holds the shadow.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec4 tint : source_color = vec4(1.0);
uniform float tint_mix = 0.12;    // how much of the tint colours the glass
uniform float inner = 0.86;       // the disc's radius as a share of the rect's half-size
uniform float radius_px = 40.0;   // the disc's radius in pixels (for the blur and the bend)
uniform float bend = 0.35;        // how far the rim bends what is behind it, as a share of the radius
uniform float blur = 3.0;         // blur radius in pixels
uniform float lift = 0.07;        // brightens what is behind
uniform float press = 0.0;        // 0..1, pressed: brighter, more tint

vec3 sample_blur(vec2 uv, vec2 px) {
	vec3 c = texture(screen_tex, uv).rgb * 0.2;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785398;
		vec2 o = vec2(cos(a), sin(a)) * blur * px;
		c += texture(screen_tex, uv + o).rgb * 0.06;
		c += texture(screen_tex, uv + o * 2.0).rgb * 0.04;
	}
	return c;
}

void fragment() {
	vec4 base = COLOR;  // carries the node's modulate (the faded resting stick)
	vec2 p = (UV - 0.5) * 2.0 / inner;  // -1..1 across the disc
	float d = length(p);
	float aa = fwidth(d) * 1.5;
	float disc = 1.0 - smoothstep(1.0 - aa, 1.0, d);
	// the shadow outside the disc, a little lower
	vec2 ps = (UV - vec2(0.5, 0.47)) * 2.0 / inner;
	float sh = (1.0 - smoothstep(0.9, 1.0 / inner, length(ps))) * 0.28;
	vec4 outc = vec4(0.0, 0.0, 0.0, sh * (1.0 - disc));
	if (disc > 0.0) {
		vec2 dir = d > 0.0001 ? p / d : vec2(0.0);
		// the rim bends the view inward, like the thick edge of a lens
		float rim = pow(clamp(d, 0.0, 1.0), 4.0);
		vec2 shift = -dir * rim * bend * radius_px * SCREEN_PIXEL_SIZE;
		vec3 col = sample_blur(SCREEN_UV + shift, SCREEN_PIXEL_SIZE);
		col = mix(col, tint.rgb, tint_mix + press * 0.18);
		col += vec3(lift + press * 0.08);
		// light from the top left: a bright upper rim, a darker lower one
		float lit = dot(dir, normalize(vec2(-0.6, -0.8)));
		float edge = smoothstep(0.78, 1.0, d);
		col += vec3(1.0) * edge * max(lit, 0.0) * 0.55;
		col -= vec3(0.12) * edge * max(-lit, 0.0);
		// a thin glint all round the edge
		col += vec3(1.0) * smoothstep(0.9, 0.99, d) * (1.0 - smoothstep(0.99, 1.0, d)) * 0.25;
		// a soft highlight in the upper left
		float hl = 1.0 - smoothstep(0.0, 0.42, length(p - vec2(-0.32, -0.42)) );
		col += vec3(1.0) * hl * 0.12;
		outc = mix(outc, vec4(col, 1.0), disc);
	}
	COLOR = vec4(outc.rgb, outc.a * base.a);
}
