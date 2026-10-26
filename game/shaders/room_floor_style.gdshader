shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Procedural room floors, one look per room type so rooms are recognisable at a glance.
//   0 Treasury   gold tiles with diamond inlays
//   1 Lair       plush striped carpet
//   2 Break Room checkerboard office tiles
//   3 Library    wooden parquet planks
//   4 Workshop   diamond-plate metal
// UV2.y carries the distance to the room outline (world units): a trim band is drawn there.
// COLOR carries baked ambient occlusion.

uniform int style = 0;
uniform vec3 color_a : source_color = vec3(0.9, 0.7, 0.2);
uniform vec3 color_b : source_color = vec3(0.6, 0.4, 0.1);
uniform vec3 trim_color : source_color = vec3(0.3, 0.15, 0.1);
uniform vec3 glow_color : source_color = vec3(1.0, 0.8, 0.3);
uniform float trim_width = 0.45;
uniform float glow = 0.25;

varying vec3 world_pos;
varying float border;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	border = UV2.y;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 col = color_a;
	float rough = 0.7;
	float metal = 0.0;
	float bump = 0.0;  // grooves; darkened below
	if (style == 0) {
		// Gold tiles, 1x1, with a diamond inlay and dark grout.
		vec2 c = fract(p) - 0.5;
		float grout = smoothstep(0.44, 0.47, max(abs(c.x), abs(c.y)));
		float diamond = 1.0 - smoothstep(0.17, 0.2, abs(c.x) + abs(c.y));
		col = mix(color_a * (0.9 + 0.2 * hash(floor(p))), color_b, diamond * 0.8);
		col = mix(col, trim_color * 0.6, grout);
		rough = 0.3;
		metal = 0.7 * (1.0 - grout);
		bump = grout;
	} else if (style == 1) {
		// Carpet: soft stripes along x with fluffy noise.
		float stripe = step(0.5, fract(p.x * 0.5));
		col = mix(color_a, color_b, stripe * 0.6);
		// Soft pile: two octaves of smooth noise, low contrast.
		col *= 0.92 + 0.08 * noise(p * 3.0) + 0.06 * noise(p * 11.0 + 7.0);
		rough = 1.0;
	} else if (style == 2) {
		// Checkerboard office tiles.
		vec2 c = floor(p * 0.8);
		float check = mod(c.x + c.y, 2.0);
		col = mix(color_a, color_b, check);
		vec2 f = fract(p * 0.8) - 0.5;
		float grout = smoothstep(0.46, 0.49, max(abs(f.x), abs(f.y)));
		col = mix(col, col * 0.55, grout);
		rough = 0.35;
		bump = grout;
	} else if (style == 3) {
		// Parquet: planks 0.5 wide, staggered lengths.
		float row = floor(p.y * 2.0);
		float plank = floor((p.x + hash(vec2(row, 3.0)) * 3.0) * 0.6);
		float seam = smoothstep(0.42, 0.48, abs(fract(p.y * 2.0) - 0.5));
		float joint = smoothstep(0.47, 0.5, abs(fract((p.x + hash(vec2(row, 3.0)) * 3.0) * 0.6) - 0.5));
		float tone = hash(vec2(row, plank));
		col = mix(color_a, color_b, tone * 0.7);
		col *= 0.85 + 0.2 * noise(vec2(p.x * 6.0, p.y * 30.0));
		col = mix(col, col * 0.5, max(seam, joint));
		rough = 0.6;
		bump = max(seam, joint);
	} else {
		// Diamond plate: brushed metal with raised diagonal studs.
		vec2 q = p * 3.0;
		vec2 c = fract(q) - 0.5;
		float alt = mod(floor(q.x) + floor(q.y), 2.0);
		vec2 r = alt > 0.5 ? vec2(c.x + c.y, c.x - c.y) : vec2(c.x - c.y, c.x + c.y);
		float stud = 1.0 - smoothstep(0.05, 0.09, abs(r.x)) * 1.0;
		stud *= 1.0 - smoothstep(0.22, 0.28, abs(r.y));
		col = mix(color_a, color_b, 0.5 + 0.5 * noise(p * 2.0));
		col = mix(col, color_a * 1.35, stud);
		rough = 0.45;
		metal = 0.6;
		bump = stud;
	}
	// Trim band along the room outline, with a thin glowing inner line.
	float band = 1.0 - smoothstep(trim_width - 0.06, trim_width, border);
	float line = (1.0 - smoothstep(0.0, 0.06, abs(border - trim_width - 0.06))) * step(border, 8.0);
	vec3 trim = trim_color;
	if (style == 4) {
		// Workshop: diagonal hazard stripes.
		trim = mix(trim_color, vec3(0.08, 0.07, 0.07), step(0.5, fract((p.x + p.y) * 0.9)));
	}
	col = mix(col, trim, band);
	rough = mix(rough, 0.6, band);
	metal = mix(metal, 0.2, band);
	ALBEDO = col * COLOR.rgb * (1.0 - bump * 0.15);
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = glow_color * (line * 1.2 + glow * 0.15) * COLOR.r;
}
