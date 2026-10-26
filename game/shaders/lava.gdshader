shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Flowing lava: the painted crust/molten texture drifts along a noise flow field
// (two-phase flow so it never stretches), molten channels glow and pulse, and the
// crust darkens and cools. World-space, so it is seamless across tiles.

#include "res://shaders/terrain_common.gdshaderinc"

uniform sampler2D lava_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lava_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float texture_repeat = 0.55;     // per tile
uniform float flow_speed = 0.06;
uniform float emission_strength : hint_range(0.0, 8.0) = 0.95;
uniform vec3 crust_tint : source_color = vec3(0.3, 0.22, 0.24);
uniform float wave_height : hint_range(0.0, 0.5) = 0.06;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(world_pos.x * 0.7 + TIME * 1.3) * cos(world_pos.z * 0.6 + TIME * 1.1);
	VERTEX.y += w * wave_height;
}

vec2 flow_dir(vec2 p) {
	float a = t_fbm(p * 0.05) * 6.2832 * 1.5;
	return vec2(cos(a), sin(a));
}

void fragment() {
	vec2 uv = world_pos.xz / 4.0 * texture_repeat;
	vec2 fdir = flow_dir(world_pos.xz) * flow_speed;
	float ph0 = fract(TIME * 0.12);
	float ph1 = fract(TIME * 0.12 + 0.5);
	float w0 = 1.0 - abs(ph0 * 2.0 - 1.0);
	vec2 uv0 = uv - fdir * ph0 * 8.0;
	vec2 uv1 = uv - fdir * ph1 * 8.0 + vec2(0.37, 0.61);
	vec3 c0 = texture(lava_texture, uv0).rgb;
	vec3 c1 = texture(lava_texture, uv1).rgb;
	vec3 n0 = texture(lava_normal, uv0).rgb;
	vec3 n1 = texture(lava_normal, uv1).rgb;
	vec3 tex = mix(c1, c0, w0);
	vec3 nrm = mix(n1, n0, w0);
	float lum = dot(tex, vec3(0.299, 0.587, 0.114));
	float molten = smoothstep(0.22, 0.5, tex.r - tex.b * 0.5);
	float crust = 1.0 - molten;
	float pulse = 0.85 + 0.15 * sin(TIME * 2.0 + t_fbm(world_pos.xz * 0.2) * 8.0);
	// Hot seams brighten towards yellow-white.
	// Keep the molten colour saturated (bright emission washes out under the tonemapper);
	// only the hottest seams go yellow.
	vec3 hot = mix(tex * vec3(1.0, 0.62, 0.25), vec3(1.0, 0.72, 0.2), smoothstep(0.65, 0.95, lum));
	ALBEDO = mix(hot * 0.25, tex * crust_tint, crust);
	ROUGHNESS = mix(0.3, 0.85, crust);
	SPECULAR = 0.4;
	EMISSION = hot * molten * emission_strength * pulse + tex * crust * 0.05;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), nrm, crust);
	NORMAL_MAP_DEPTH = 1.2;
}
