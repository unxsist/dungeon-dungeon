shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// The portal's swirling surface: a spiral of tinted energy around a bright eye. Drawn on a
// disc whose object-space origin is the centre; `radius` is the disc radius.

uniform vec4 tint : source_color = vec4(0.7, 0.3, 1.0, 1.0);
uniform float radius = 1.58;
uniform float flare = 0.0;      // 0..1, set when a creature arrives
uniform float energy = 1.15;

varying vec2 lp;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	lp = VERTEX.xy / radius;
}

void fragment() {
	float t = TIME;
	float r = length(lp);
	float a = atan(lp.y, lp.x);
	// Spiral arms: angle twisted by log-radius, rotating over time.
	float twist = a + log(r + 0.05) * 2.6 - t * (1.6 + flare * 4.0);
	float arms = 0.5 + 0.5 * sin(twist * 3.0);
	float n = noise(vec2(twist * 1.3, r * 5.0 - t * 1.5));
	float swirl = smoothstep(0.25, 1.0, arms * 0.7 + n * 0.55);
	vec3 deep = tint.rgb * 0.18;
	vec3 bright = mix(tint.rgb, vec3(1.0), 0.35);
	vec3 col = mix(deep, tint.rgb, swirl);
	col = mix(col, bright, smoothstep(0.75, 1.0, swirl) * 0.8);
	// A glowing eye in the middle and a hot rim where it meets the stone.
	float eye = 1.0 - smoothstep(0.0, 0.32 + flare * 0.4, r);
	col += mix(tint.rgb, vec3(1.0), 0.6) * eye * (1.2 + flare * 2.0);
	col += bright * smoothstep(0.82, 1.0, r) * 0.9;
	// Sparkles drifting inwards.
	vec2 sp = vec2(a * 6.0, r * 9.0 + t * 2.0);
	float star = step(0.985, hash(floor(sp))) * (1.0 - smoothstep(0.0, 0.35, length(fract(sp) - 0.5)));
	col += vec3(1.0) * star * 1.5;
	ALBEDO = col * energy * (1.0 + flare * 1.5);
}
