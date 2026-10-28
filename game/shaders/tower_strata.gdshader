shader_type spatial;
render_mode unshaded;

// The cut face of the ground under Hell, Inc. (tower_strata.glb, TowerView): bands of rock by
// depth, in flat colours with wobbly inked boundaries, getting hotter all the way down. Soil and
// clay under the street, cool grey rock, warm ochre, rust, red with the first glowing seams,
// near-black basalt cracked with pulsing seams, orange magma under a crust of plates, and the
// white-hot molten core, flowing. Inside a band, softer sub-strata and a sparse scatter of
// pebbles; in the deep bands the pattern shimmers a little (heat haze). The band tops are BANDS
// in art/blender/tower.py (keep in step: its rocks are coloured to match).
//
// The rooms' lamps don't reach the rock, so the shader fakes their spill: the reveals around a
// lit level (and the face close to it) glow in that level's lamp colour, warmer the deeper it
// is, and the shaft glows around the car. Vertex colours darken parts (the shaft's back wall).

// Lit levels: x = floor y, y = how lit (0..1). spill: their lamp colour.
uniform vec4 levels[16];
uniform vec4 spill[16];
uniform int level_count = 0;
uniform float room_x0 = -8.5;
uniform float room_x1 = 8.5;
uniform float room_h = 5.2;
uniform vec2 shaft = vec2(-14.5, -9.1);
uniform float car_y = 0.0;
uniform float face_z = 1.6;
uniform float spill_strength = 1.6;
// How strongly the deep bands shimmer (0 turns it off).
uniform float shimmer = 1.0;

varying vec3 wp;
varying vec3 wn;

vec3 lin(vec3 c) {
	return pow(c, vec3(2.2));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// A boundary's height at x: a base, a gentle dip and a few slow waves.
float edge(float base, float amp, float x, float seed) {
	return base + amp * (0.55 * sin(x * 0.083 + seed) + 0.3 * sin(x * 0.21 + seed * 2.3) + 0.15 * sin(x * 0.53 + seed * 4.1))
		- x * 0.01;
}

const int BANDS = 9;
const float TOPS[9] = float[](0.0, -2.6, -6.0, -17.6, -31.0, -44.4, -57.8, -71.2, -86.0);
const float AMPS[9] = float[](0.0, 0.5, 1.4, 1.8, 2.0, 2.0, 2.2, 2.4, 1.6);
const vec3 COLS[9] = vec3[](vec3(0.42, 0.29, 0.21), vec3(0.66, 0.49, 0.32), vec3(0.5, 0.52, 0.58),
	vec3(0.72, 0.53, 0.29), vec3(0.64, 0.32, 0.19), vec3(0.58, 0.16, 0.12), vec3(0.16, 0.1, 0.1),
	vec3(0.22, 0.09, 0.07), vec3(0.98, 0.5, 0.1));
const vec3 SUBS[9] = vec3[](vec3(0.38, 0.26, 0.19), vec3(0.6, 0.44, 0.29), vec3(0.45, 0.47, 0.53),
	vec3(0.66, 0.47, 0.25), vec3(0.58, 0.28, 0.17), vec3(0.5, 0.13, 0.1), vec3(0.21, 0.12, 0.11),
	vec3(0.27, 0.1, 0.07), vec3(0.9, 0.3, 0.05));
// Sub-strata every so many units per band, and how many pebbles.
const float SUB_H[9] = float[](1.2, 1.4, 5.2, 5.4, 5.0, 4.6, 4.2, 5.0, 6.0);
const float PEBBLES[9] = float[](0.3, 0.2, 0.09, 0.08, 0.07, 0.05, 0.04, 0.0, 0.0);
// How much the sub-strata wave.
const float SUB_WOB[9] = float[](0.35, 0.35, 0.35, 0.35, 0.35, 0.35, 0.35, 0.3, 0.5);
// Glowing seams along the sub-strata lines: how many (a noise threshold, 1 = none) and how bright.
const float SEAM_AT[9] = float[](1.0, 1.0, 1.0, 1.0, 0.86, 0.78, 0.6, 0.55, 1.0);
const float SEAM_E[9] = float[](0.0, 0.0, 0.0, 0.0, 0.3, 0.5, 0.85, 0.9, 0.0);
const vec3 INK = vec3(0.09, 0.04, 0.04);
const vec3 HOT = vec3(1.0, 0.32, 0.06);

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Distance to the nearest cell edge (F2 - F1): the cracks between the magma's crust plates.
float cells(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			float d = length(g + hash2(i + g) - f);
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

// Distance from p to a rectangle (0 inside).
float rect_d(vec2 p, vec2 lo, vec2 hi) {
	vec2 d = max(max(lo - p, p - hi), vec2(0.0));
	return length(d);
}

// 0 at the street, 1 at the core: how hot it is at height y.
float heat_at(float y) {
	return clamp((-y - 12.0) / 82.0, 0.0, 1.0);
}

void fragment() {
	float heat = heat_at(wp.y);
	// The heat haze: the deep bands' pattern drifts and wavers a little.
	vec2 q = wp.xy;
	float hz = smoothstep(0.45, 1.0, heat) * shimmer;
	q += hz * vec2(0.09 * sin(q.y * 2.3 + TIME * 2.6 + q.x * 0.4), 0.07 * sin(q.x * 1.9 - TIME * 2.1 + q.y * 0.7));
	float x = q.x;
	float y = q.y;
	float aa = max(fwidth(y), 0.002) * 1.5;
	// Which band, and how close to its boundaries.
	int band = 0;
	float ink = 0.0;
	float hot_ink = 0.0;
	float top_y = 0.0;
	for (int i = 1; i < BANDS; i++) {
		float b = edge(TOPS[i], AMPS[i], x, float(i) * 1.7);
		if (y < b) {
			band = i;
			top_y = b;
		}
		float on = 1.0 - smoothstep(0.07, 0.07 + aa, abs(y - b));
		// The boundaries into the hot bands are seams themselves.
		if (i >= 6) {
			hot_ink = max(hot_ink, on);
		} else {
			ink = max(ink, on);
		}
	}
	bool front = wn.z > 0.5;
	// Sub-strata: alternate tones, divided by a thin darker line (glowing in the hot bands).
	float sh = SUB_H[band];
	float sy = (top_y - y) + SUB_WOB[band] * sh * (0.6 * sin(x * 0.17 + float(band)) + 0.4 * sin(x * 0.41 + float(band) * 3.0));
	float k = floor(sy / sh);
	vec3 col = mod(k, 2.0) < 1.0 ? COLS[band] : SUBS[band];
	float fy = fract(sy / sh) * sh;
	float line = 1.0 - smoothstep(0.03, 0.03 + aa, min(fy, sh - fy));
	vec3 em = vec3(0.0);
	if (band < 8) {
		col = mix(col, col * 0.72, line * 0.8);
	}
	if (band == 7) {
		// Magma: dark crust plates, glowing in the cracks between them (wider the deeper), and
		// brighter towards the core.
		vec2 cq = q * vec2(0.19, 0.3) + vec2(TIME * 0.01, 0.0);
		float e = cells(cq);
		float w = max(fwidth(e), 0.001);
		float deep = smoothstep(-72.0, -88.0, y);
		float cw = max(0.008 + 0.016 * deep, w * 0.8);
		float crack = 1.0 - smoothstep(cw, cw + w * 1.5, e);
		// Not every plate edge is open.
		crack *= smoothstep(0.3, 0.5, vnoise(cq * 1.7 + 2.0) + 0.35 * deep);
		float pulse = 0.75 + 0.25 * sin(TIME * 0.7 + x * 0.11 + y * 0.2);
		col = mix(col, vec3(0.95, 0.36, 0.06), crack * 0.9);
		em += HOT * crack * (0.25 + 0.45 * deep) * pulse * (front ? 1.0 : 0.6);
		em += vec3(0.1, 0.02, 0.0) * deep;
	} else if (band == 8) {
		// The molten core: white-hot, with slow orange currents.
		vec2 fq = vec2(x * 0.12 + TIME * 0.05, y * 0.35 + 0.6 * sin(x * 0.07 + TIME * 0.12));
		float n = vnoise(fq) * 0.65 + vnoise(fq * 2.7 - vec2(TIME * 0.09, 0.0)) * 0.35;
		float streak = smoothstep(0.42, 0.72, n);
		col = mix(COLS[8], SUBS[8], streak);
		// White-hot where it wells up, and a darker skin along the top, where it meets the magma.
		col = mix(col, vec3(1.0, 0.78, 0.32), smoothstep(0.32, 0.14, n) * 0.85);
		col = mix(col, vec3(0.85, 0.24, 0.04), (1.0 - smoothstep(0.2, 2.2, top_y - y)) * 0.7);
		em += lin(col) * 0.12 * (0.8 + 0.4 * smoothstep(-86.0, -110.0, y));
	}
	if (front) {
		// Pebbles: a sparse scatter of rounded stones, lighter or darker than the rock.
		vec2 p = wp.xy / 1.25;
		vec2 c = floor(p);
		vec2 o = hash2(c);
		float r = mix(0.12, 0.22, hash(c + 7.1));
		float d = length(fract(p) - (0.25 + 0.5 * o));
		if (hash(c + 3.3) < PEBBLES[band] && d < r) {
			float edge_ink = 1.0 - smoothstep(r - 0.06, r - 0.06 + aa, d);
			vec3 pc = col * (hash(c + 1.9) < 0.5 ? 1.18 : 0.86);
			col = mix(col * 0.7, pc, edge_ink);
		}
	} else if (band < 8) {
		// The reveals around the openings: the same rock, in shadow.
		col *= wn.y > 0.5 ? 0.8 : 0.55;
	}
	col = mix(col, INK, ink);
	col = mix(col, vec3(0.92, 0.3, 0.05), hot_ink);
	col *= COLOR.rgb;
	vec3 alb = lin(col);

	// Glowing seams along the sub-strata lines from the rust down, pulsing slowly.
	if (SEAM_E[band] > 0.0) {
		float seam = line * smoothstep(SEAM_AT[band], SEAM_AT[band] + 0.12, vnoise(vec2(x * 0.06, k * 3.1 + float(band) * 11.0)));
		float pulse = 0.65 + 0.35 * sin(TIME * 0.8 + x * 0.13 + k * 1.3);
		em += HOT * seam * SEAM_E[band] * pulse * (front ? 1.0 : 0.0);
	}
	em += HOT * hot_ink * (0.15 + 0.3 * heat);
	// A little warmth soaks through the rock from the basalt down.
	em += vec3(0.05, 0.01, 0.0) * smoothstep(0.55, 1.0, heat) * (0.85 + 0.15 * sin(TIME * 0.5 + x * 0.05));
	// The lit levels' lamps on the rock around them (warmer the deeper), and the car's in the shaft.
	vec3 sp = vec3(0.0);
	float inside = clamp(wp.z / face_z, 0.0, 1.0);
	for (int i = 0; i < 16; i++) {
		if (i >= level_count) {
			break;
		}
		vec4 lv = levels[i];
		if (lv.y <= 0.0) {
			continue;
		}
		float d = rect_d(wp.xy, vec2(room_x0, lv.x), vec2(room_x1, lv.x + room_h));
		float g = front ? exp(-d * 2.2) * 0.18 : exp(-d * 0.9) * mix(0.8, 0.3, inside);
		sp += spill[i].rgb * lv.y * g;
	}
	float dc = rect_d(wp.xy, vec2(shaft.x, car_y), vec2(shaft.y, car_y + 4.0));
	sp += vec3(1.0, 0.82, 0.55) * exp(-dc * 0.7) * (front ? 0.15 : 0.6);
	sp *= mix(vec3(1.0), vec3(1.3, 0.8, 0.5), heat);
	ALBEDO = alb * (1.0 + sp * spill_strength * (1.0 + 0.5 * heat)) + em;
}
