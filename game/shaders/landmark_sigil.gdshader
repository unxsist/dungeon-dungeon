shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// The ritual circle inlaid around the Dungeon Heart: rings, a rune band, a star and spokes in
// gold, plus the owner's colour. A wave of light runs outwards on every heartbeat.

uniform vec4 gold : source_color = vec4(1.0, 0.6, 0.18, 1.0);
uniform vec4 tint : source_color = vec4(0.0, 1.0, 1.0, 1.0);
uniform float beat = 0.0;
uniform float wave = 0.0;       // 0..1: radius of the travelling heartbeat ring
uniform float energy = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float line(float d, float w) {
	return 1.0 - smoothstep(w * 0.5, w * 0.5 + fwidth(d) * 1.5, abs(d));
}

// Distance from p to segment a-b.
float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;     // -1..1
	float r = length(p);
	float a = atan(p.y, p.x);
	float ink = 0.0;
	float fill = 0.0;
	// Concentric rings.
	ink += line(r - 0.97, 0.018);
	ink += line(r - 0.93, 0.007);
	ink += line(r - 0.735, 0.007);
	float owner = line(r - 0.7, 0.016) + line(r - 0.345, 0.014);
	// Rune band between 0.74 and 0.92: little glyphs from a stroke vocabulary.
	float cells = 28.0;
	float ca = a / 6.2831853 * cells;
	float id = floor(ca);
	vec2 g = vec2(fract(ca) - 0.5, (r - 0.83) / 0.08);   // glyph-local coords, ~-0.5..0.5
	float h = hash(vec2(id, 3.0));
	float glyph = 0.0;
	glyph = max(glyph, line(g.x, 0.08) * step(abs(g.y), 0.5));
	if (h < 0.33) {
		glyph = max(glyph, line(g.y - 0.3, 0.1) * step(abs(g.x), 0.3));
		glyph = max(glyph, line(seg(g, vec2(-0.3, -0.45), vec2(0.0, 0.0)), 0.09));
	} else if (h < 0.66) {
		glyph = max(glyph, line(length(g - vec2(0.0, -0.2)) - 0.25, 0.08));
	} else {
		glyph = max(glyph, line(seg(g, vec2(-0.3, 0.45), vec2(0.3, -0.45)), 0.09));
		glyph = max(glyph, line(g.y + 0.35, 0.09) * step(abs(g.x), 0.3));
	}
	glyph *= step(abs(g.y), 0.62) * step(0.0, 0.42 - abs(fract(ca) - 0.5));
	ink += glyph;
	// Five-pointed star inside the inner ring.
	for (int i = 0; i < 5; i++) {
		float a0 = 1.5708 + float(i) * 1.2566371;
		float a1 = 1.5708 + float(i + 2) * 1.2566371;
		vec2 v0 = vec2(cos(a0), sin(a0)) * 0.69;
		vec2 v1 = vec2(cos(a1), sin(a1)) * 0.69;
		ink += line(seg(p, v0, v1), 0.011);
	}
	// Spokes to the outer ring and dots at the star points.
	float spoke = abs(fract(a / 6.2831853 * 8.0 + 0.0625) - 0.5);
	ink += line(spoke * r * 6.2831853 / 8.0, 0.012) * step(0.97, r) * step(r, 1.0);
	fill += (1.0 - smoothstep(0.69, 0.7, r)) * step(0.34, r) * 0.18;
	fill += step(r, 0.34) * 0.3;
	ink = clamp(ink, 0.0, 1.0) * step(r, 1.0);
	owner = clamp(owner, 0.0, 1.0);
	// Heartbeat wave travelling outwards.
	float w = exp(-pow((r - wave) * 9.0, 2.0)) * (1.0 - wave);
	vec3 col = mix(gold.rgb, vec3(1.0, 0.85, 0.55), w);
	float glow = energy * (0.6 + beat * 0.3 + w * 1.6);
	vec3 base = mix(vec3(0.1, 0.02, 0.02), tint.rgb * 0.4, 0.3);
	vec3 c = mix(base, col * glow, ink);
	c = mix(c, tint.rgb * energy * (0.8 + beat * 0.5 + w), owner);
	ALBEDO = c;
	ALPHA = clamp(max(ink, owner) * 0.9 + fill * (0.5 + w), 0.0, 1.0) * (1.0 - smoothstep(0.995, 1.0, r));
}
