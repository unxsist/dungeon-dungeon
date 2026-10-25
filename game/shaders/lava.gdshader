shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Flowing, glowing lava surface. World-space so it is seamless across tiles.

uniform vec3 hot_color : source_color = vec3(1.0, 0.75, 0.2);
uniform vec3 mid_color : source_color = vec3(0.95, 0.3, 0.05);
uniform vec3 crust_color : source_color = vec3(0.18, 0.05, 0.03);
uniform float flow_speed : hint_range(0.0, 2.0) = 0.15;
uniform float scale : hint_range(0.01, 1.0) = 0.18;
uniform float emission_strength : hint_range(0.0, 8.0) = 2.5;
uniform float wave_height : hint_range(0.0, 0.5) = 0.08;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(world_pos.x * 0.7 + TIME * 1.3) * cos(world_pos.z * 0.6 + TIME * 1.1);
	VERTEX.y += w * wave_height;
}

void fragment() {
	vec2 p = world_pos.xz * scale;
	vec2 flow = vec2(TIME * flow_speed, TIME * flow_speed * 0.6);
	float n1 = fbm(p + flow);
	float n2 = fbm(p * 1.7 - flow * 1.3 + n1);
	float heat = smoothstep(0.35, 0.75, n2);
	float crust = smoothstep(0.55, 0.3, n2);
	vec3 col = mix(mid_color, hot_color, heat);
	col = mix(col, crust_color, crust * 0.85);
	ALBEDO = col * 0.4;
	ROUGHNESS = mix(0.35, 0.9, crust);
	EMISSION = col * emission_strength * (1.0 - crust * 0.9);
}
