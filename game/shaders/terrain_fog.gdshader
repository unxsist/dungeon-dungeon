shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Fog of war: "uncharted bedrock", the blank part of an old survey map laid over the dungeon.
// Dark hatched parchment on top, a torn cream paper edge with an ink line where it meets explored
// ground (UV2.y = distance to the nearest explored tile), a soft shadow just inside the edge, and
// a slow drift of darker ink so it does not look painted on. Side faces fade to black at the foot.

#include "res://shaders/terrain_common.gdshaderinc"

uniform sampler2D parchment : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D parchment_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Parchment repeats per tile.
uniform float repeat = 0.42;
uniform vec3 tint : source_color = vec3(0.8, 0.78, 0.95);
uniform float brightness = 1.2;
uniform float saturation = 0.55;
// Cartographer's hatching drawn over the parchment (world units between strokes).
uniform float hatch_spacing = 0.42;
uniform float hatch_strength : hint_range(0.0, 1.0) = 0.65;
// Torn paper edge: width (world units), paper colour, ink line.
uniform float edge_width = 0.55;
uniform vec3 edge_color : source_color = vec3(0.86, 0.74, 0.56);
uniform vec3 ink_color : source_color = vec3(0.07, 0.03, 0.03);
uniform float ink_width = 0.09;
// Interior darkening further from the edge, and the drifting ink clouds.
uniform float depth_dark : hint_range(0.0, 1.0) = 0.35;
uniform float drift : hint_range(0.0, 1.0) = 0.25;
// Marked for digging (a blind tunnel order): the same pulsing hazard frame as on walls.
uniform float mark_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 mark_color : source_color = vec3(1.0, 0.7, 0.15);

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

// Thin wobbly pen strokes along one direction; 1 on a stroke.
float strokes(vec2 p, vec2 dir, float spacing, float width) {
	float t = dot(p, dir) / spacing + t_noise(p * 0.9) * 0.6;
	float d = abs(fract(t) - 0.5) * spacing;
	float w = max(fwidth(dot(p, dir)), 1e-4);
	return 1.0 - smoothstep(width - w, width + w, d);
}

void fragment() {
	bool is_side = side_f >= -0.5;
	vec2 uv = is_side ? UV * vec2(repeat, repeat) : world_pos.xz / 4.0 * repeat;
	NoTile s = t_sample_notile(parchment, parchment_normal, uv, world_pos.xz * 0.05);
	vec3 col = t_saturate(s.albedo.rgb, saturation) * tint * brightness;
	vec3 emission = vec3(0.0);
	// Slow drifting ink clouds.
	float cloud = t_fbm(world_pos.xz * 0.06 + vec2(TIME * 0.012, -TIME * 0.008));
	col *= 1.0 - drift * smoothstep(0.45, 0.8, cloud);
	// Cross-hatching in patches, like the blank areas of an old survey map. Strokes fade out
	// when they get too fine to read (zoomed out), leaving the tone.
	vec2 hp = is_side ? vec2(world_pos.x + world_pos.z, world_pos.y * 1.4) : world_pos.xz;
	float patch_a = smoothstep(0.35, 0.65, t_noise(hp * 0.22 + 3.1));
	float patch_b = smoothstep(0.45, 0.75, t_noise(hp * 0.19 + 11.7));
	float h1 = strokes(hp, normalize(vec2(1.0, 1.0)), hatch_spacing, 0.045) * patch_a;
	float h2 = strokes(hp, normalize(vec2(1.0, -1.0)), hatch_spacing * 1.15, 0.04) * patch_b;
	float fine = 1.0 - smoothstep(0.08, 0.2, fwidth(hp.x));
	col = mix(col, ink_color, clamp(h1 + h2, 0.0, 1.0) * hatch_strength * fine);
	col *= 1.0 - 0.12 * (patch_a + patch_b) * (1.0 - fine);

	if (is_side) {
		float f = clamp(side_f, 0.0, 1.0);
		col *= 0.8;
		// Ink crease along the top, a deep shadow towards the foot.
		col = mix(col, ink_color, (1.0 - aa_step(0.035, f)) * 0.9);
		col *= 1.0 - 0.75 * smoothstep(0.2, 1.0, f);
	} else {
		// Deckled edge: the outline distance with a little paper-fibre noise.
		float n = t_noise(world_pos.xz * 2.3) * 0.6 + t_noise(world_pos.xz * 7.1) * 0.25;
		float e = outline - 0.08 + (n - 0.42) * 0.35;
		float paper = 1.0 - smoothstep(edge_width * 0.55, edge_width, e);
		float shade = smoothstep(edge_width, edge_width + 1.4, e);
		col *= 1.0 - depth_dark * smoothstep(1.5, 6.0, outline);
		col *= mix(0.72, 1.0, 1.0 - (1.0 - shade) * (1.0 - paper));
		vec3 paper_col = edge_color * (0.85 + 0.25 * t_noise(world_pos.xz * 5.0)) * (0.75 + 0.25 * s.albedo.r * 3.0);
		col = mix(col, paper_col, paper * 0.9);
		col = mix(col, ink_color, (1.0 - aa_step(ink_width, e)) * 0.95);
		// A second, thinner border line just inside, like the frame of a map.
		float inner = edge_width + 0.28;
		col = mix(col, ink_color, (aa_step(inner - 0.03, e) * (1.0 - aa_step(inner + 0.03, e))) * 0.8);
		// A faint warm glow on the torn edge so it reads at night-time zoom.
		emission += edge_color * paper * 0.04;
	}

	if (mark_strength > 0.0 && !is_side) {
		float pulse = 0.65 + 0.35 * sin(TIME * 4.0);
		vec2 tl = fract(world_pos.xz / 4.0);
		float d = min(min(tl.x, 1.0 - tl.x), min(tl.y, 1.0 - tl.y)) * 4.0;
		float frame = aa_step(0.14, d) * (1.0 - aa_step(0.27, d));
		float stripe = aa_step(0.75, fract((world_pos.x + world_pos.z) * 0.5));
		col = mix(col, mark_color * 0.7, mark_strength * stripe * 0.25);
		col = mix(col, mark_color, mark_strength * frame * 0.9);
		emission += mark_color * mark_strength * frame * 0.4 * pulse;
	}

	ALBEDO = col * COLOR.rgb;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	EMISSION = emission;
	NORMAL_MAP = s.normal;
	NORMAL_MAP_DEPTH = 0.6;
}
