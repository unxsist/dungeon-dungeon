shader_type sky;

// The career map's Hell sky: a dark red gradient with a lava glow along the horizon, a few
// smudges of smoke and slow-drifting embers of light. Kept simple on purpose.

uniform vec3 top_color : source_color = vec3(0.06, 0.012, 0.018);
uniform vec3 mid_color : source_color = vec3(0.24, 0.035, 0.03);
uniform vec3 horizon_color : source_color = vec3(0.85, 0.22, 0.06);
uniform float horizon_height = 0.02;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void sky() {
	float y = EYEDIR.y;
	vec3 col = mix(mid_color, top_color, smoothstep(0.05, 0.55, y));
	float glow = exp(-max(y - horizon_height, 0.0) * 9.0);
	col = mix(col, horizon_color, glow * 0.85);
	// Smoke bands: slow, soft and dark.
	vec2 uv = vec2(atan(EYEDIR.x, -EYEDIR.z) * 2.0, y * 6.0);
	float smoke = noise(uv * vec2(1.2, 2.0) + vec2(TIME * 0.01, 0.0)) * noise(uv * 2.3 - vec2(TIME * 0.006, 0.0));
	col *= 1.0 - smoke * 0.45 * smoothstep(-0.05, 0.25, y);
	if (y < horizon_height) {
		col = mix(horizon_color, vec3(0.3, 0.05, 0.02), smoothstep(horizon_height, -0.25, y));
	}
	COLOR = col;
}
