shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// Rounded, pulsing selection rectangle drawn on a quad (UV 0..1).

uniform vec4 color : source_color = vec4(1.0, 0.6, 0.2, 1.0);
uniform vec2 size_tiles = vec2(1.0, 1.0);
uniform float border = 0.07;   // in tiles
uniform float fill_alpha = 0.12;
uniform float pulse = 1.0;

void fragment() {
	vec2 d = min(UV, 1.0 - UV) * size_tiles;
	float edge = min(d.x, d.y);
	float line = 1.0 - smoothstep(border * 0.6, border, edge);
	float p = 0.75 + 0.25 * sin(TIME * 6.0) * pulse;
	ALBEDO = color.rgb;
	ALPHA = clamp(line * color.a * p + fill_alpha, 0.0, 1.0);
}
