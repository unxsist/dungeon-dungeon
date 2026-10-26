shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;

// Inverted-hull ink outline for 3D props, so they match the inked paper characters.
// Used as next_pass on prop materials.

uniform vec4 ink : source_color = vec4(0.12, 0.05, 0.05, 1.0);
uniform float width = 0.035;

void vertex() {
	VERTEX += NORMAL * width;
}

void fragment() {
	ALBEDO = ink.rgb;
}
