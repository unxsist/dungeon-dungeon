shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Unclaimed, freshly dug floor: dusty dirt with hidden tiling and macro variation.

#include "res://shaders/terrain_common.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float texture_repeat = 0.7;   // per tile
uniform vec3 tint : source_color = vec3(1.0);
uniform float macro_variation : hint_range(0.0, 0.5) = 0.18;
uniform vec3 dust_color : source_color = vec3(0.62, 0.52, 0.46);
uniform float dust_amount : hint_range(0.0, 1.0) = 0.25;
uniform float normal_depth : hint_range(0.0, 3.0) = 0.8;
uniform float heat_glow : hint_range(0.0, 4.0) = 0.6;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	NoTile s = t_sample_notile(albedo_texture, normal_texture, UV * texture_repeat, world_pos.xz * 0.07);
	vec3 col = s.albedo.rgb * tint;
	col = t_macro(col, world_pos.xz, macro_variation);
	// Soft patches of pale ash dust
	float dust = smoothstep(0.55, 0.8, t_fbm(world_pos.xz * 0.35 + vec2(13.0, 7.0)));
	col = mix(col, dust_color * (0.8 + 0.4 * t_noise(world_pos.xz * 3.0)), dust * dust_amount);
	float heat = COLOR.a;
	col = mix(col, col * vec3(1.25, 0.8, 0.6), heat * 0.5);
	ALBEDO = col * COLOR.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.25;
	EMISSION = t_heat_color(heat) * heat * heat * heat_glow;
	NORMAL_MAP = s.normal;
	NORMAL_MAP_DEPTH = normal_depth;
}
