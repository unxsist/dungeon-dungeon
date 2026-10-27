shader_type spatial;
render_mode unshaded, shadows_disabled;

// The lava sea under Hell, Inc.'s tower: dark crust plates (cellular noise) with thin glowing
// seams that breathe slowly, hotter near the tower's rock, fading into the horizon's haze.

uniform vec3 hot : source_color = vec3(1.0, 0.45, 0.1);
uniform vec3 crust : source_color = vec3(0.13, 0.03, 0.025);
uniform vec3 haze : source_color = vec3(0.62, 0.15, 0.05);
uniform float scale = 0.07;
uniform vec2 center = vec2(-3.0, 0.0);

varying vec3 world;

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Distance to the nearest cell edge (F2 - F1).
float cells(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash2(i + g);
			o = 0.5 + 0.4 * sin(TIME * 0.15 + 6.2831 * o);
			float d = length(g + o - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return d2 - d1;
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz * scale;
	// Warp the cells so the plates are irregular, and let only some seams glow.
	vec2 w = vec2(vnoise(p * 0.6 + vec2(TIME * 0.02, 0.0)), vnoise(p * 0.6 + vec2(5.2, 1.3))) - 0.5;
	float e = cells(p + w * 1.1);
	float near = 1.0 - smoothstep(10.0, 70.0, length(world.xz - center));
	float seam = 1.0 - smoothstep(0.0, 0.05 + 0.07 * near, e);
	float live = smoothstep(0.35, 0.75, vnoise(p * 0.35 + vec2(0.0, TIME * 0.015)));
	float pulse = 0.7 + 0.3 * sin(TIME * 0.9 + p.x * 1.7 + p.y * 1.3);
	vec3 col = mix(crust, hot * 1.3, seam * pulse * mix(0.12, 1.0, max(live, near)));
	col += hot * 0.35 * near * near;
	float far = smoothstep(40.0, 240.0, -world.z);
	ALBEDO = mix(col, haze, far);
}
