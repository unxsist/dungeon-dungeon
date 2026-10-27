shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_back, shadows_disabled;

// Overlay for a locked floor of the career tower: darkens whatever is under it (lights off,
// "under renovation"). Used as GeometryInstance3D.material_overlay.

uniform vec3 shade : source_color = vec3(0.3, 0.25, 0.34);

void fragment() {
	ALBEDO = shade;
}
