shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

// Prop flames (candles, campfires, forges). The mesh's origin sits at the flame's base, so
// VERTEX.y is the height in the flame: the tip sways and stretches more than the base.
// Every flame flickers out of step with the others (phase from its world position).

uniform vec3 core : source_color = vec3(1.0, 0.95, 0.55);
uniform vec3 mid : source_color = vec3(1.0, 0.6, 0.12);
uniform vec3 tip : source_color = vec3(0.95, 0.22, 0.05);
uniform float boost = 1.0;  // >1 blows out to white under glow + tonemap
uniform float sway = 1.0;
uniform float flame_h = 0.55;  // mesh height, set per flame size by Models

varying float height;

void vertex() {
	float ph = dot(NODE_POSITION_WORLD, vec3(1.7, 3.1, 2.3));
	float t = TIME * 6.0 + ph;
	float h = max(VERTEX.y, 0.0) / flame_h;
	float stretch = 1.0 + 0.16 * sin(t * 1.7) + 0.08 * sin(t * 3.7 + 1.0);
	VERTEX.y *= stretch;
	VERTEX.x += sin(t + h * 3.0) * 0.07 * h * flame_h * sway;
	VERTEX.z += cos(t * 1.3 + h * 2.5) * 0.06 * h * flame_h * sway;
	VERTEX.xz *= 1.0 + 0.07 * sin(t * 2.3);
	height = h;
}

void fragment() {
	float f = clamp(height, 0.0, 1.0);
	vec3 col = mix(core, mid, smoothstep(0.0, 0.45, f));
	col = mix(col, tip, smoothstep(0.45, 1.0, f));
	float edge = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 0.6);
	ALBEDO = col * boost;
	ALPHA = clamp(edge * 1.4, 0.0, 1.0) * (1.0 - smoothstep(0.75, 1.15, f) * 0.6);
}
