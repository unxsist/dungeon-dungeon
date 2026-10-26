shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Animated emissive prop materials, shared by every prop (phase from world position).
//   0 coals / hot metal: a slow, uneven smoulder
//   1 LEDs: blink on and off, each light on its own beat
//   2 lava lamp: wax blobs rising and sinking inside the glass
//   3 magic: shimmering bands drifting upwards
// `boost` brightens a prop in use (set per instance by RoomLife when needed).

uniform int mode = 0;
uniform vec3 base_color : source_color = vec3(1.0, 0.4, 0.1);
uniform float energy = 3.0;
uniform float boost = 1.0;

varying vec3 local_pos;
varying vec3 world_pos;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float ph = dot(NODE_POSITION_WORLD, vec3(0.37, 0.0, 0.53));
	vec3 col = base_color;
	float e = 1.0;
	if (mode == 0) {
		float n = noise(world_pos * 3.0 + vec3(0.0, TIME * 0.4, 0.0));
		float flick = 0.8 + 0.2 * sin(TIME * 3.1 + ph) * sin(TIME * 1.7 + ph * 2.0);
		e = mix(0.35, 1.25, n) * flick;
		col = mix(vec3(0.9, 0.15, 0.03), vec3(1.0, 0.75, 0.25), n);
	} else if (mode == 1) {
		float cell = hash(floor(world_pos * 6.0));
		float rate = 0.6 + cell * 1.6;
		e = step(0.35, fract(TIME * rate + cell * 7.0));
		col = cell > 0.66 ? vec3(0.3, 1.0, 0.45) : (cell > 0.33 ? vec3(1.0, 0.8, 0.2) : vec3(1.0, 0.25, 0.2));
		e = mix(0.08, 1.2, e);
	} else if (mode == 2) {
		vec2 q = vec2(atan(local_pos.x, local_pos.z) * 0.6, local_pos.y * 3.0);
		float blobs = 0.0;
		for (int k = 0; k < 4; k++) {
			float fk = float(k);
			float y = fract(TIME * (0.05 + 0.02 * fk) + fk * 0.27 + ph * 0.1);
			y = 0.5 - 0.5 * cos(y * 6.2832);  // up then down
			vec2 c = vec2(sin(fk * 2.4 + TIME * 0.2) * 0.8, 0.2 + y * 3.2);
			blobs += 0.12 / (0.02 + dot(q - c, q - c));
		}
		float b = smoothstep(0.9, 1.3, blobs);
		col = mix(vec3(0.55, 0.12, 0.45), vec3(1.0, 0.62, 0.18), b);
		e = mix(0.55, 1.25, b);
	} else {
		float band = sin(world_pos.y * 9.0 - TIME * 2.5 + noise(world_pos * 2.0) * 4.0);
		e = 0.75 + 0.35 * band + 0.15 * sin(TIME * 1.3 + ph);
		col = mix(base_color, vec3(0.85, 0.95, 1.0), clamp(band, 0.0, 1.0) * 0.4);
	}
	ALBEDO = col * 0.35;
	ROUGHNESS = 0.4;
	EMISSION = col * e * energy * boost * 0.35;
}
