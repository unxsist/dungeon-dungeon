shader_type spatial;
render_mode unshaded, shadows_disabled;

// The heat on the career map (TowerView swaps the "seam" and "magma" materials of the tower
// models for this): glowing seams that breathe slowly, and lava. `flow` > 0 pours it down (the
// lava fall beside the shaft), 0 lets it churn in place under a few dark crust flecks (pools,
// pockets, the furnace's floor). Patterns are in world space, so every piece moves on its own.

uniform vec3 hot : source_color = vec3(1.0, 0.42, 0.08);
uniform vec3 bright : source_color = vec3(1.0, 0.66, 0.2);
uniform float energy = 2.4;
// How much it breathes (0..1), and how fast lava pours (world units a second; 0: still).
uniform float pulse = 0.35;
uniform float flow = 0.0;
uniform float lava = 0.0;
// Dark crust flecks on still lava (0: none, the view out of the Executive Suite's windows).
uniform float flecks = 1.0;

varying vec3 wp;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = hot;
	float e = energy;
	if (lava > 0.5) {
		vec2 p;
		if (flow > 0.0) {
			// Pouring: long streaks, stretched down and scrolling.
			p = vec2(wp.x * 2.2 + wp.z * 1.3, wp.y * 0.28 + TIME * flow * 0.28);
		} else {
			p = vec2(wp.x * 0.9 + TIME * 0.05, wp.y * 0.9 + wp.z * 0.9 - TIME * 0.04);
		}
		float n = vnoise(p) * 0.6 + vnoise(p * 2.4 + vec2(7.3, 1.1) - vec2(0.0, TIME * 0.2)) * 0.4;
		c = mix(vec3(0.85, 0.16, 0.02), bright, smoothstep(0.45, 0.85, n));
		float fl = flow > 0.0 ? 0.0 : smoothstep(0.7, 0.78, vnoise(p * 1.7 + vec2(3.0, 9.0)));
		c = mix(c, vec3(0.12, 0.04, 0.03), fl * flecks * 0.85);
		e *= 0.75 + 0.5 * n;
	}
	e *= 1.0 - pulse * 0.5 + pulse * 0.5 * sin(TIME * 0.8 + wp.x * 0.31 + wp.y * 0.23);
	ALBEDO = c * e;
}
