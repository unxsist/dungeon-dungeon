shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Procedural room floors, one look per room type so rooms are recognisable at a glance
// (and still read under the furniture). Specs live in src/view/room_floors.gd.
//   0 Treasury   bevelled gold tiles with an embossed coin, dark red grout
//   1 Lair       tufted, quilted plush carpet with buttons
//   2 Break Room checkerboard office lino with a little wear
//   3 Library    herringbone parquet
//   4 Workshop   riveted steel tread plates with oil stains
//   5 Training   interlocking foam gym mats with painted lane lines
//   6 HR Office  office carpet tiles, each laid at right angles to its neighbours
//   7 Recycling  speckled green epoxy with seams, floor drains and painted walkway lines
//   8 Conference conference-centre carpet: diamonds and dots, nobody knows why
//   9 Server     raised access floor: perforated grey tiles, vent grilles, glowing seams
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

float fbm(vec2 p) {
	return 0.55 * noise(p) + 0.3 * noise(p * 2.1 + 3.7) + 0.15 * noise(p * 4.3 + 9.1);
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
	float groove = 0.0;  // darkened seams
	float lift = 0.0;    // raised highlights
	float glow_line = 0.0;  // Server Room: glowing floor seams
	if (style == 0) {
		// Gold tiles, 2x2, bevelled, each with an embossed coin; dark red grout.
		vec2 q = p * 0.5;
		vec2 id = floor(q);
		vec2 c = fract(q) - 0.5;
		float edge = max(abs(c.x), abs(c.y));
		float grout = smoothstep(0.455, 0.48, edge);
		float bevel = smoothstep(0.36, 0.45, edge) * (1.0 - grout);
		float r = length(c);
		float coin = smoothstep(0.25, 0.235, r) - smoothstep(0.2, 0.185, r) * 0.6;
		float alt = mod(id.x + id.y, 2.0);
		col = mix(color_a, color_a * vec3(1.0, 0.86, 0.7), alt) * (0.92 + 0.16 * hash(id));
		col *= 0.9 + 0.2 * fbm(p * 3.0);
		// Light from the top left: bevels facing it shine, the others shade.
		float facing = (c.x < -abs(c.y) || c.y < -abs(c.x)) ? 1.0 : -0.6;
		lift = bevel * facing * 0.35 + coin * 0.3;
		col = mix(col, color_b, smoothstep(0.08, 0.0, abs(r - 0.21)) * 0.55);
		col = mix(col, vec3(0.32, 0.06, 0.04), grout);
		rough = mix(0.28, 0.9, grout);
		metal = 0.65 * (1.0 - grout);
	} else if (style == 1) {
		// Tufted carpet: a diagonal quilt, a button at every crossing, soft pile.
		vec2 q = vec2(p.x + p.y, p.x - p.y) * 0.75;
		vec2 f = fract(q) - 0.5;
		float seam = 1.0 - smoothstep(0.0, 0.07, min(abs(f.x), abs(f.y)));
		float pillow = 1.0 - max(abs(f.x), abs(f.y)) * 2.0;
		col = mix(color_a, color_b, smoothstep(0.1, 0.9, pillow) * 0.45);
		col *= 0.9 + 0.07 * noise(p * 6.0) + 0.06 * noise(p * 23.0 + 7.0);
		vec2 k = fract(q + 0.5) - 0.5;
		float button = 1.0 - smoothstep(0.05, 0.08, length(k));
		groove = seam * 0.5;
		col = mix(col, color_b * 1.25, button);
		lift = button * 0.3;
		rough = 1.0;
	} else if (style == 2) {
		// Checkerboard lino, slightly worn in the middle of each tile.
		vec2 c = floor(p * 0.8);
		float check = mod(c.x + c.y, 2.0);
		col = mix(color_a, color_b, check);
		vec2 f = fract(p * 0.8) - 0.5;
		float grout = smoothstep(0.46, 0.49, max(abs(f.x), abs(f.y)));
		col *= 0.94 + 0.08 * fbm(p * 1.5);
		col = mix(col, col * 0.55, grout);
		rough = 0.3 + 0.25 * noise(p * 2.0);
		groove = grout;
	} else if (style == 3) {
		// Herringbone parquet: 1 x 0.25 planks in alternating zigzag rows.
		vec2 q = p * 2.0;
		float col_id = floor(q.x / 2.0);
		float dir = mod(col_id, 2.0);
		vec2 l = vec2(mod(q.x, 2.0), q.y + (dir > 0.5 ? mod(q.x, 2.0) : -mod(q.x, 2.0)));
		float plank_id = floor(l.y);
		float u = fract(l.y);
		float seam = smoothstep(0.42, 0.5, abs(u - 0.5)) + smoothstep(0.9, 0.98, abs(mod(q.x, 2.0) - 1.0));
		float tone = hash(vec2(col_id, plank_id));
		col = mix(color_a, color_b, tone * 0.75);
		col *= 0.85 + 0.2 * noise(vec2(l.x * 2.0 + tone * 9.0, u * 14.0 + tone * 5.0));
		groove = clamp(seam, 0.0, 1.0);
		rough = 0.5;
		lift = (1.0 - groove) * 0.06;
	} else if (style == 4) {
		// Steel tread plates (2x2) with rivets at the corners, oil stains and scuffs.
		vec2 q = p * 0.5;
		vec2 id = floor(q);
		vec2 c = fract(q) - 0.5;
		float seam = smoothstep(0.47, 0.49, max(abs(c.x), abs(c.y)));
		vec2 t = p * 3.0;
		vec2 g = fract(t) - 0.5;
		float alt = mod(floor(t.x) + floor(t.y), 2.0);
		vec2 r = alt > 0.5 ? vec2(g.x + g.y, g.x - g.y) : vec2(g.x - g.y, g.x + g.y);
		float stud = (1.0 - smoothstep(0.05, 0.09, abs(r.x))) * (1.0 - smoothstep(0.22, 0.28, abs(r.y)));
		vec2 rc = abs(c) - 0.41;
		float rivet = 1.0 - smoothstep(0.025, 0.04, length(rc));
		col = mix(color_a, color_b, 0.35 + 0.4 * hash(id));
		col = mix(col, color_a * 1.3, stud * 0.8);
		float oil = smoothstep(0.62, 0.75, fbm(p * 0.7 + 4.0));
		col = mix(col, vec3(0.13, 0.11, 0.1), oil * 0.55);
		float rust = smoothstep(0.66, 0.8, fbm(p * 1.3 + 17.0));
		col = mix(col, vec3(0.55, 0.28, 0.14), rust * 0.4);
		col = mix(col, col * 0.4, seam);
		lift = rivet * 0.5 + stud * 0.12;
		rough = 0.45 + oil * 0.3;
		metal = 0.55 * (1.0 - oil);
		groove = seam;
	} else if (style == 6) {
		// Carpet tiles (1x1), pile direction alternating like a checkerboard.
		vec2 id = floor(p);
		vec2 f = fract(p);
		float alt = mod(id.x + id.y, 2.0);
		float pile = alt > 0.5 ? f.x : f.y;
		float stripes = 0.5 + 0.5 * sin(pile * 6.2832 * 9.0 + hash(id) * 6.0);
		col = mix(color_a, color_b, 0.25 + 0.3 * alt);
		col *= 0.9 + 0.1 * stripes + 0.06 * noise(p * 14.0);
		float seam = smoothstep(0.47, 0.5, max(abs(f.x - 0.5), abs(f.y - 0.5)));
		groove = seam * 0.6;
		rough = 1.0;
	} else if (style == 7) {
		// Green epoxy (2x2 seams), speckled, with round drains and yellow walkway lines.
		vec2 q = p * 0.5;
		vec2 id = floor(q);
		vec2 c = fract(q) - 0.5;
		float seam = smoothstep(0.475, 0.49, max(abs(c.x), abs(c.y)));
		col = color_a * (0.92 + 0.12 * fbm(p * 0.8));
		float speck = step(0.93, hash(floor(p * 18.0)));
		col = mix(col, color_b, speck * 0.6);
		float drain_on = step(0.75, hash(id + 3.1));
		float r = length(c);
		float drain = drain_on * (1.0 - smoothstep(0.13, 0.15, r));
		float slots = drain * step(0.5, fract(c.x * 20.0));
		col = mix(col, vec3(0.25, 0.27, 0.28), drain);
		col = mix(col, vec3(0.06, 0.06, 0.07), slots);
		float lane = smoothstep(0.455, 0.47, abs(fract(p.y * 0.125 + 0.25) - 0.5));
		col = mix(col, vec3(0.95, 0.8, 0.15), lane * 0.85);
		groove = seam * 0.7;
		rough = 0.35 + 0.2 * fbm(p * 2.0);
		lift = drain * 0.1;
	} else if (style == 8) {
		// Hotel conference carpet: a diamond lattice with dots and little crosses.
		vec2 q = vec2(p.x + p.y, p.x - p.y) * 0.6;
		vec2 f = fract(q) - 0.5;
		vec2 id = floor(q);
		float lattice = 1.0 - smoothstep(0.035, 0.07, min(abs(f.x), abs(f.y)));
		float dot_ = 1.0 - smoothstep(0.08, 0.11, length(f));
		vec2 g2 = fract(p * 1.2) - 0.5;
		float cross_ = (1.0 - smoothstep(0.02, 0.04, abs(g2.x))) * (1.0 - smoothstep(0.1, 0.12, abs(g2.y)))
			+ (1.0 - smoothstep(0.02, 0.04, abs(g2.y))) * (1.0 - smoothstep(0.1, 0.12, abs(g2.x)));
		col = mix(color_a, color_a * 0.85, mod(id.x + id.y, 2.0));
		col = mix(col, color_b, lattice * 0.9);
		col = mix(col, glow_color, dot_ * 0.8);
		col = mix(col, color_b * 1.2, clamp(cross_, 0.0, 1.0) * 0.35);
		col *= 0.92 + 0.08 * noise(p * 20.0);
		rough = 1.0;
	} else if (style == 9) {
		// Raised access floor: 2x2 grey tiles, perforated, some with vent grilles; seams glow.
		vec2 q = p * 0.5;
		vec2 id = floor(q);
		vec2 c = fract(q) - 0.5;
		float seam = smoothstep(0.475, 0.495, max(abs(c.x), abs(c.y)));
		col = mix(color_a, color_b, 0.3 * hash(id));
		float vent = step(0.82, hash(id + 7.7));
		vec2 h = fract(p * 5.0) - 0.5;
		float hole = (1.0 - vent) * (1.0 - smoothstep(0.12, 0.16, length(h))) * step(max(abs(c.x), abs(c.y)), 0.42);
		float slat = vent * step(0.5, fract(c.y * 14.0)) * step(max(abs(c.x), abs(c.y)), 0.4);
		col = mix(col, col * 0.45, hole * 0.8);
		col = mix(col, col * 0.4, slat);
		groove = seam;
		rough = 0.4;
		metal = 0.3;
		lift = (1.0 - seam) * 0.05;
		glow_line = seam;
	} else {
		// Interlocking foam mats (2x2) with puzzle-tooth seams and painted lane lines.
		vec2 q = p * 0.5;
		vec2 id = floor(q);
		vec2 f = fract(q);
		float teeth_x = 0.03 * sin(f.y * 6.2832 * 4.0);
		float teeth_y = 0.03 * sin(f.x * 6.2832 * 4.0);
		float sx = 1.0 - smoothstep(0.0, 0.025, abs(fract(q.x + teeth_x + 0.5) - 0.5));
		float sy = 1.0 - smoothstep(0.0, 0.025, abs(fract(q.y + teeth_y + 0.5) - 0.5));
		float alt = mod(id.x + id.y, 2.0);
		col = mix(color_a, color_b, alt);
		col *= 0.93 + 0.1 * noise(p * 9.0);
		float lane = 1.0 - smoothstep(0.004, 0.009, abs(fract(p.x * 0.125) - 0.5));
		col = mix(col, vec3(0.95, 0.85, 0.3), lane * 0.8);
		groove = max(sx, sy) * 0.7;
		rough = 0.9;
	}
	// Trim band along the room outline, with a thin glowing inner line.
	float band = 1.0 - smoothstep(trim_width - 0.06, trim_width, border);
	float line = (1.0 - smoothstep(0.0, 0.06, abs(border - trim_width - 0.06))) * step(border, 8.0);
	vec3 trim = trim_color;
	if (style == 4 || style == 7) {
		// Workshop and Recycling: diagonal hazard stripes.
		trim = mix(trim_color, vec3(0.08, 0.07, 0.07), step(0.5, fract((p.x + p.y) * 0.9)));
	} else if (style == 0 || style == 3) {
		// Treasury and Library: a brass inlay inside the trim.
		trim = mix(trim, glow_color * 0.8, (1.0 - smoothstep(0.0, 0.05, abs(border - trim_width * 0.45))) * 0.8);
	}
	col = mix(col, trim, band);
	rough = mix(rough, 0.6, band);
	metal = mix(metal, 0.2, band);
	ALBEDO = col * COLOR.rgb * (1.0 - groove * 0.35) * (1.0 + lift);
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = glow_color * (line * 1.2 + glow * 0.15 + glow_line * 0.6 * (1.0 - band)) * COLOR.r;
}
