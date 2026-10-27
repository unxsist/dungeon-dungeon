shader_type canvas_item;
// The campaign map: the painted lava rivers shimmer and pulse (bright orange pixels get a moving
// glow), and a faint heat haze wobbles them. Everything else is left as painted.

uniform float strength = 1.0;

float lava_mask(vec3 c) {
	// Bright orange-red, not gold (too much green) and not pink (too much blue).
	float red = smoothstep(0.62, 0.9, c.r);
	float low_blue = 1.0 - smoothstep(0.16, 0.34, c.b);
	float mid_green = smoothstep(0.12, 0.28, c.g) * (1.0 - smoothstep(0.55, 0.7, c.g));
	return red * low_blue * mid_green;
}

void fragment() {
	vec2 uv = UV;
	vec4 base = texture(TEXTURE, uv);
	float m = lava_mask(base.rgb);
	// Heat haze: only lava pixels sample a slightly wobbling neighbour.
	vec2 wob = vec2(sin(uv.y * 90.0 + TIME * 2.1), cos(uv.x * 80.0 + TIME * 1.7)) * 0.0012 * m;
	vec4 c = texture(TEXTURE, uv + wob);
	float n = sin(uv.x * 37.0 + TIME * 1.3) * sin(uv.y * 29.0 - TIME * 0.9)
		+ 0.6 * sin((uv.x - uv.y) * 61.0 + TIME * 2.4);
	float glow = m * (0.09 + 0.07 * n) * strength;
	c.rgb += glow * vec3(1.0, 0.62, 0.22);
	COLOR = c * COLOR;
}
