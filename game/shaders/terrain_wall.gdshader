shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Every raised terrain block (earth, gold, rock, reinforced brick) and the cliff / lava bank
// faces between elevation levels. Side faces use a side-view texture, tops a top-down one.
// Readable form: darker cap, a light bevel along the cap edge, a thin ink crease line,
// a lit lip at the top of each face and occlusion towards the foot.

#include "res://shaders/terrain_common.gdshaderinc"

uniform sampler2D face_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D face_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D top_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D top_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Texture repeats per tile (faces: along the wall and up; tops: both axes).
uniform vec2 face_repeat = vec2(1.0, 1.0);
uniform float top_repeat = 1.0;

uniform vec3 face_tint : source_color = vec3(1.0);
uniform vec3 top_tint : source_color = vec3(0.6);
uniform float saturation = 1.0;
uniform float top_saturation = 1.0;
uniform float macro_variation : hint_range(0.0, 0.5) = 0.22;
// Per-tile brightness step on caps, so each block reads from afar
uniform float tile_variation : hint_range(0.0, 0.3) = 0.09;
// Soft dark seam between neighbouring caps (diggable blocks read as a grid)
uniform float block_seam : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform float normal_depth : hint_range(0.0, 3.0) = 1.0;

// Cap rim (world units) and colours
uniform float rim_width = 0.32;
uniform vec3 rim_color : source_color = vec3(1.0, 0.78, 0.62);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.45;
uniform vec3 ink_color : source_color = vec3(0.09, 0.03, 0.03);
uniform float ink_width = 0.07;
// Lit lip along the top of side faces, and darkening at the foot
uniform float lip_strength : hint_range(0.0, 1.0) = 0.3;
uniform float foot_darkening : hint_range(0.0, 1.0) = 0.35;

// 1 = gold vein: nuggets (yellow in the texture) shine and twinkle
uniform float gold_amount : hint_range(0.0, 1.0) = 0.0;
// 1 = gem seam: saturated crystals (magenta, cyan, violet) glow softly and sparkle
uniform float gem_amount : hint_range(0.0, 1.0) = 0.0;
// Glowing cracks: emission where the texture is saturated red (rock)
uniform float crack_glow : hint_range(0.0, 4.0) = 0.0;
uniform vec3 crack_color : source_color = vec3(1.0, 0.2, 0.05);

// Reinforced walls: faction-coloured trim band at the top of the face and on the cap edge
uniform float trim_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 trim_color : source_color = vec3(0.95, 0.25, 0.2);
uniform vec3 skirting_color : source_color = vec3(0.16, 0.1, 0.12);

// Dig marks: hazard stripes plus a pulse
uniform float mark_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 mark_color : source_color = vec3(1.0, 0.7, 0.15);

// Lava heat on faces (from COLOR.a)
uniform float heat_glow : hint_range(0.0, 4.0) = 0.7;

varying vec3 world_pos;
varying float side_f;
varying float outline;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	side_f = UV2.y - SIDE_BASE;
	outline = UV2.y;
}

float aa_step(float edge, float x) {
	float w = max(fwidth(x), 1e-4);
	return clamp((x - edge) / w + 0.5, 0.0, 1.0);
}

void fragment() {
	bool is_side = side_f >= -0.5;
	vec3 col;
	vec3 tex;   // raw texture colour (masks for gold and cracks)
	vec3 nrm;
	float f = clamp(side_f, 0.0, 1.0);
	if (is_side) {
		vec2 uv = UV * face_repeat;
		NoTile s = t_sample_notile(face_texture, face_normal, uv, world_pos.xz * 0.06 + world_pos.y * 0.05);
		tex = s.albedo.rgb;
		col = t_saturate(tex, saturation) * face_tint;
		nrm = s.normal;
	} else {
		vec2 uv = UV * top_repeat;
		NoTile s = t_sample_notile(top_texture, top_normal, uv, world_pos.xz * 0.08);
		tex = s.albedo.rgb;
		col = t_saturate(tex, top_saturation) * top_tint;
		col *= 1.0 + (UV2.x - 0.5) * 2.0 * tile_variation;
		vec2 tl = abs(fract(UV + 0.5) - 0.5);  // distance to the tile edge, in tiles
		float seam = 1.0 - smoothstep(0.0, 0.045, min(tl.x, tl.y));
		col *= 1.0 - seam * block_seam * 0.25;
		nrm = s.normal;
	}
	col = t_macro(col, world_pos.xz, macro_variation);

	vec3 emission = vec3(0.0);
	float rough = roughness;
	float metal = 0.0;

	// Gold: nuggets from the texture's yellow
	if (gold_amount > 0.0) {
		float nug = smoothstep(0.28, 0.5, tex.g - tex.b) * smoothstep(0.45, 0.7, tex.r) * gold_amount;
		float tw = t_noise(world_pos.xz * 1.7 + world_pos.y * 2.3 + vec2(TIME * 0.9, -TIME * 0.6));
		float glint = pow(tw, 10.0) * 14.0;
		col = mix(col, tex * vec3(1.1, 1.0, 0.75), nug);
		emission += vec3(1.0, 0.72, 0.2) * nug * (0.22 + glint);
		rough = mix(rough, 0.25, nug);
		metal = mix(metal, 0.6, nug);
	}
	// Gem seam: the crystals are the bright, saturated parts of the texture
	if (gem_amount > 0.0) {
		float hi = max(tex.r, max(tex.g, tex.b));
		float sat = hi - min(tex.r, min(tex.g, tex.b));
		float gem = smoothstep(0.25, 0.5, sat) * smoothstep(0.4, 0.65, hi) * gem_amount;
		float tw = t_noise(world_pos.xz * 2.1 + world_pos.y * 2.7 + vec2(-TIME * 0.7, TIME * 0.5));
		float glint = pow(tw, 9.0) * 16.0;
		col = mix(col, tex * 1.15, gem);
		emission += tex * gem * (0.35 + 0.15 * sin(TIME * 2.0 + world_pos.x) + glint);
		rough = mix(rough, 0.18, gem);
		metal = mix(metal, 0.3, gem);
	}
	// Glowing cracks: saturated red in the texture
	if (crack_glow > 0.0) {
		float crack = smoothstep(0.25, 0.5, tex.r - max(tex.g, tex.b));
		float pulse = 0.75 + 0.25 * sin(TIME * 1.3 + world_pos.x * 0.4 + world_pos.z * 0.3);
		emission += crack_color * crack * crack_glow * pulse;
	}

	if (is_side) {
		// Lit lip at the top, occlusion at the foot
		col *= 1.0 + lip_strength * (1.0 - smoothstep(0.0, 0.12, f));
		col *= 1.0 - foot_darkening * smoothstep(0.55, 1.0, f);
		if (trim_amount > 0.0) {
			// Painted corporate trim band near the top, a light pinstripe, and a skirting board.
			float band = aa_step(0.04, f) * (1.0 - aa_step(0.17, f));
			float pin = aa_step(0.185, f) * (1.0 - aa_step(0.205, f));
			float skirt = aa_step(0.9, f);
			col = mix(col, trim_color * 0.8, band * trim_amount);
			col = mix(col, vec3(0.95, 0.88, 0.75), pin * trim_amount);
			col = mix(col, skirting_color, skirt * trim_amount);
			emission += trim_color * band * trim_amount * 0.12;
			nrm = mix(nrm, vec3(0.5, 0.5, 1.0), max(band, skirt) * trim_amount);
		}
		// Ink crease where the face meets the cap
		col = mix(col, ink_color, (1.0 - aa_step(ink_width / 3.0, f)) * 0.85);
		// Lava heat glow creeping up from below
		float heat = COLOR.a * smoothstep(0.35, 1.0, f);
		heat *= heat;
		emission += t_heat_color(COLOR.a) * heat * heat_glow;
		col = mix(col, col * vec3(1.2, 0.75, 0.6), heat * 0.6);
	} else {
		// Cap: rim bevel near open edges plus the ink crease
		float edge = outline;
		float rim = 1.0 - smoothstep(0.0, rim_width, edge);
		col = mix(col, col * 0.55 + rim_color * 0.5, rim * rim_strength);
		if (trim_amount > 0.0) {
			float tline = aa_step(0.1, edge) * (1.0 - aa_step(0.24, edge));
			col = mix(col, trim_color, tline * trim_amount);
			emission += trim_color * tline * trim_amount * 0.25;
		}
		col = mix(col, ink_color, (1.0 - aa_step(ink_width, edge)) * 0.85);
		emission += t_heat_color(COLOR.a) * COLOR.a * heat_glow * 0.15;
	}

	if (mark_strength > 0.0) {
		// Marked for digging: each cap gets a bright pulsing frame, a warm wash and faint
		// hazard stripes; faces get a soft wash.
		float pulse = 0.65 + 0.35 * sin(TIME * 4.0);
		float m = mark_strength;
		if (!is_side) {
			vec2 tl = fract(UV);
			float d = min(min(tl.x, 1.0 - tl.x), min(tl.y, 1.0 - tl.y)) * 4.0;
			float frame = aa_step(0.14, d) * (1.0 - aa_step(0.27, d));
			float stripe = aa_step(0.75, fract((world_pos.x + world_pos.z) * 0.5));
			col = mix(col, col * 1.25 + mark_color * 0.05, m);
			col = mix(col, mark_color * 0.8, m * stripe * 0.15);
			col = mix(col, mark_color, m * frame * 0.9);
			emission += mark_color * m * (0.02 + frame * 0.4 * pulse);
		} else {
			col = mix(col, col * 1.2 + mark_color * 0.05, m);
			emission += mark_color * m * 0.05 * pulse * (1.0 - f);
		}
	}

	ALBEDO = col * COLOR.rgb;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.35;
	EMISSION = emission;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = normal_depth;
}
