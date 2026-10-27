shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

// Overlay for a locked floor of the career tower: lights off, dust sheets over everything
// ("under renovation"). Drawn as GeometryInstance3D.material_overlay: a translucent dusty tone,
// so the furniture still reads as shapes instead of a black hole.

uniform vec3 dust : source_color = vec3(0.13, 0.1, 0.14);
uniform float amount : hint_range(0.0, 1.0) = 0.8;

void fragment() {
	ALBEDO = dust;
	ALPHA = amount;
}
