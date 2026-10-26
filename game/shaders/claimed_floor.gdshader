shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Claimed floor: one office floor tile per map tile. The texture's alpha masks the emblem
// (painted cyan, baked to grey by art/tools/install_terrain_textures.sh), which takes the
// owner's colour and glows softly; a coloured line runs along the territory outline
// (UV2.y = distance to it) so ownership reads at a glance.

#include "res://shaders/terrain_common.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 faction_color : source_color = vec3(0.95, 0.25, 0.2);
uniform vec3 stone_tint : source_color = vec3(1.2, 1.1, 1.25);
uniform float stone_saturation = 0.3;
uniform float tile_variation : hint_range(0.0, 0.3) = 0.08;
uniform float macro_variation : hint_range(0.0, 0.5) = 0.1;
uniform float emblem_glow : hint_range(0.0, 2.0) = 0.12;
uniform float outline_glow : hint_range(0.0, 3.0) = 0.35;
uniform float normal_depth : hint_range(0.0, 3.0) = 1.0;
uniform float heat_glow : hint_range(0.0, 4.0) = 0.6;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float aa_step(float edge, float x) {
	float w = max(fwidth(x), 1e-4);
	return clamp((x - edge) / w + 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 uv = fract(UV);
	// Keep mip selection continuous across the tile seam.
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec4 texa = textureGrad(albedo_texture, uv, dx, dy);
	vec3 tex = texa.rgb;
	vec3 nrm = textureGrad(normal_texture, uv, dx, dy).rgb;
	// Partial mask (antialiased or mipmapped edges) still counts: the baked emblem is white.
	float cyan = smoothstep(0.0, 0.55, texa.a);
	float shade = clamp(dot(tex, vec3(0.333)) * 1.1, 0.0, 1.2);
	vec3 stone = t_saturate(tex, stone_saturation) * stone_tint;
	float seed = UV2.x;
	stone *= 1.0 + (seed - 0.5) * 2.0 * tile_variation;
	stone = t_macro(stone, world_pos.xz, macro_variation);
	vec3 emblem = faction_color * shade * 0.7;
	vec3 col = mix(stone, emblem, cyan);
	// Territory outline: a bright inner line and a soft tinted band.
	float d = UV2.y;
	float line = aa_step(0.12, d) * (1.0 - aa_step(0.3, d));
	float band = 1.0 - smoothstep(0.3, 1.4, d);
	col = mix(col, col * mix(vec3(1.0), faction_color * 1.6, 0.35), band * 0.6);
	col = mix(col, faction_color, line * 0.9);
	float heat = COLOR.a;
	col = mix(col, col * vec3(1.25, 0.8, 0.6), heat * 0.5);
	ALBEDO = col * COLOR.rgb;
	ROUGHNESS = mix(0.55, 0.35, cyan);
	SPECULAR = 0.45;
	EMISSION = faction_color * (cyan * emblem_glow + line * outline_glow + band * 0.05) * COLOR.r
		+ t_heat_color(heat) * heat * heat * heat_glow;
	NORMAL_MAP = mix(nrm, vec3(0.5, 0.5, 1.0), line);
	NORMAL_MAP_DEPTH = normal_depth;
}
