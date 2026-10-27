shader_type spatial;
render_mode unshaded;

// The cut face of the ground under Hell, Inc. (tower_strata.glb, TowerView): bands of rock by
// depth, in flat colours with wobbly inked boundaries. Soil and clay under the street, grey rock,
// warming to red with glowing seams, near-black basalt in the lava band, blue ice at the bottom.
// Inside a band, softer sub-strata and a sparse scatter of pebbles. The band tops are BANDS in
// art/blender/tower.py (keep in step: its rocks are coloured to match).
//
// The rooms' lamps don't reach the rock, so the shader fakes their spill: the reveals around a
// lit level (and the face close to it) glow in that level's lamp colour, and the shaft glows
// around the car. Vertex colours darken parts (the shaft's back wall).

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

const int BANDS = 7;
const float TOPS[7] = float[](0.0, -2.6, -6.0, -23.4, -41.0, -50.2, -77.0);
const float AMPS[7] = float[](0.0, 0.5, 1.4, 2.2, 2.0, 2.4, 3.0);
const vec3 COLS[7] = vec3[](vec3(0.42, 0.29, 0.21), vec3(0.66, 0.49, 0.32), vec3(0.55, 0.55, 0.6),
	vec3(0.62, 0.45, 0.36), vec3(0.66, 0.27, 0.19), vec3(0.3, 0.16, 0.14), vec3(0.47, 0.56, 0.68));
const vec3 SUBS[7] = vec3[](vec3(0.38, 0.26, 0.19), vec3(0.6, 0.44, 0.29), vec3(0.5, 0.5, 0.55),
	vec3(0.57, 0.41, 0.33), vec3(0.59, 0.23, 0.17), vec3(0.36, 0.17, 0.14), vec3(0.52, 0.62, 0.75));
// Sub-strata every so many units per band, and how many pebbles.
const float SUB_H[7] = float[](1.2, 1.4, 5.2, 5.6, 4.4, 5.4, 7.0);
const float PEBBLES[7] = float[](0.3, 0.2, 0.09, 0.08, 0.07, 0.04, 0.0);
// How much the sub-strata wave (the ice lies flat).
const float SUB_WOB[7] = float[](0.35, 0.35, 0.35, 0.35, 0.35, 0.35, 0.06);
const vec3 INK = vec3(0.09, 0.04, 0.04);

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Distance to the nearest cell edge (F2 - F1): the cracks in the ice.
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

void fragment() {
	float x = wp.x;
	float y = wp.y;
	float aa = max(fwidth(y), 0.002) * 1.5;
	// Which band, and how close to its boundaries.
	int band = 0;
	float ink = 0.0;
	float top_y = 0.0;
	for (int i = 1; i < BANDS; i++) {
		float b = edge(TOPS[i], AMPS[i], x, float(i) * 1.7);
		if (y < b) {
			band = i;
			top_y = b;
		}
		ink = max(ink, 1.0 - smoothstep(0.07, 0.07 + aa, abs(y - b)));
	}
	// Sub-strata: alternate tones, divided by a thin darker line (glowing in the warm bands).
	float sh = SUB_H[band];
	float sy = (top_y - y) + SUB_WOB[band] * sh * (0.6 * sin(x * 0.17 + float(band)) + 0.4 * sin(x * 0.41 + float(band) * 3.0));
	float k = floor(sy / sh);
	vec3 col = mod(k, 2.0) < 1.0 ? COLS[band] : SUBS[band];
	float fy = fract(sy / sh) * sh;
	float line = 1.0 - smoothstep(0.03, 0.03 + aa, min(fy, sh - fy));
	col = mix(col, col * 0.72, line * 0.8);
	// The lava band darkens and reddens towards its middle; the ice band brightens with depth.
	if (band == 6) {
		// Frost: a pale crust under the band's top, and the ice paler the deeper it goes.
		col = mix(col, vec3(0.66, 0.76, 0.86), smoothstep(-84.0, -110.0, y) * 0.7);
		col = mix(col, vec3(0.8, 0.88, 0.96), (1.0 - smoothstep(0.15, 0.6 + aa, top_y - y)) * 0.9);
		if (wn.z > 0.5) {
			// Cracked ice: a few long pale cracks (cell edges, most of them hidden).
			vec2 q = wp.xy * vec2(0.09, 0.14);
			float e = cells(q);
			float w = max(fwidth(e), 0.001);
			float show = smoothstep(0.5, 0.7, vnoise(q * 2.3 + 4.0));
			col = mix(col, vec3(0.88, 0.94, 1.0), (1.0 - smoothstep(0.012, 0.012 + w * 1.5, e)) * show * 0.6);
		}
	}
	bool front = wn.z > 0.5;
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
	} else {
		// The reveals around the openings: the same rock, in shadow; frost on the ice band's ledges.
		col *= wn.y > 0.5 ? 0.8 : 0.55;
		if (band == 6 && wn.y > 0.5) {
			col = vec3(0.7, 0.78, 0.88);
		}
	}
	col = mix(col, INK, ink);
	col *= COLOR.rgb;
	vec3 alb = lin(col);

	// Glow: seams in the red and lava bands, a little heat, the cold at the bottom.
	vec3 em = vec3(0.0);
	if (band >= 4 && band <= 5) {
		float seam = line * smoothstep(0.72, 0.86, vnoise(vec2(x * 0.06, k * 3.1 + float(band) * 11.0)));
		float heat = band == 5 ? 1.0 : 0.55;
		float pulse = 0.75 + 0.25 * sin(TIME * 0.9 + x * 0.13 + k);
		em += vec3(1.0, 0.32, 0.06) * seam * heat * pulse * 2.2 * (front ? 1.0 : 0.0);
		if (band == 5) {
			em += vec3(0.05, 0.008, 0.0) * (0.8 + 0.2 * sin(TIME * 0.5 + x * 0.05));
		}
	}
	if (band == 6) {
		em += vec3(0.006, 0.012, 0.024);
	}
	// The lit levels' lamps on the rock around them, and the car's in the shaft.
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
	ALBEDO = alb * (1.0 + sp * spill_strength) + em;
}
