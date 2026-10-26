shader_type spatial;
render_mode diffuse_burley, specular_disabled;

// The Dungeon Heart's ember core: churning magma that swells with every heartbeat, with a hot
// fresnel rim. `damage` (0..1) opens glowing cracks and makes it flicker.

uniform vec4 hot : source_color = vec4(1.0, 0.72, 0.3, 1.0);
uniform vec4 mid : source_color = vec4(0.95, 0.12, 0.08, 1.0);
uniform vec4 dark : source_color = vec4(0.4, 0.02, 0.05, 1.0);
uniform float beat = 0.0;
uniform float damage : hint_range(0.0, 1.0) = 0.0;
uniform float energy = 0.9;

varying vec3 lpos;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

// Distance to the nearest cell edge (crack lines).
float cracks(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int z = -1; z <= 1; z++)
	for (int y = -1; y <= 1; y++)
	for (int x = -1; x <= 1; x++) {
		vec3 g = vec3(float(x), float(y), float(z));
		vec3 o = vec3(hash3(i + g), hash3(i + g + 13.1), hash3(i + g + 27.7));
		float d = length(g + o - f);
		if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
	}
	return d2 - d1;
}

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	float t = TIME;
	vec3 p = normalize(lpos) * 1.6;
	// Two layers of noise sliding against each other look like slowly churning magma.
	float n = fbm(p * 1.6 + vec3(0.0, -t * 0.35, t * 0.12));
	float m = fbm(p * 3.2 + vec3(n * 1.4, t * 0.5, -t * 0.2));
	float heat = clamp(n * 0.6 + m * 0.55 - 0.15 + beat * 0.25, 0.0, 1.0);
	vec3 col = mix(dark.rgb, mid.rgb, smoothstep(0.2, 0.5, heat));
	// Thin hot veins where the two noise layers meet.
	float vein = 1.0 - smoothstep(0.0, 0.05, abs(n - m + 0.02));
	col = mix(col, hot.rgb, max(smoothstep(0.72, 0.95, heat), vein * 0.8));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	col += mid.rgb * rim * (0.5 + beat * 0.8);
	float e = energy * (0.75 + beat * 0.9);
	if (damage > 0.0) {
		float c = 1.0 - smoothstep(0.0, 0.06 + damage * 0.05, cracks(p * 2.2));
		float flicker = 0.75 + 0.25 * sin(t * 37.0) * sin(t * 13.0);
		col = mix(col * (1.0 - damage * 0.55), vec3(1.0, 0.95, 0.8) * 1.6, c * smoothstep(0.0, 0.25, damage));
		e *= mix(1.0, flicker, damage);
	}
	ALBEDO = col * 0.5;
	EMISSION = col * e;
	ROUGHNESS = 0.6;
}
