shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley;

// The bedrock skirt around the map: the map's rock continues outwards and fades into
// the background darkness, so the edge of the world never shows a hard cut.

#include "res://shaders/terrain_common.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.5, 0.45, 0.55);
uniform vec3 fade_color : source_color = vec3(0.09, 0.04, 0.035);
uniform float fade_distance = 22.0;
uniform vec3 bounds_min = vec3(0.0);
uniform vec3 bounds_max = vec3(288.0, 0.0, 288.0);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 d2 = max(bounds_min.xz - world_pos.xz, world_pos.xz - bounds_max.xz);
	float outside = max(max(d2.x, d2.y), 0.0);
	float t = smoothstep(0.0, fade_distance, outside + (t_fbm(world_pos.xz * 0.08) - 0.5) * 8.0);
	NoTile s = t_sample_notile(albedo_texture, normal_texture, world_pos.xz / 4.0, world_pos.xz * 0.06);
	vec3 col = s.albedo.rgb * tint;
	ALBEDO = mix(col, vec3(0.0), t);
	EMISSION = fade_color * t;
	ROUGHNESS = 0.95;
	NORMAL_MAP = s.normal;
}
