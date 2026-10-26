shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded, shadows_disabled;

// Cartoon flame on wall torches and braziers: licks sway and stretch, the colour runs from
// a deep orange base to a bright tip, and the brightness flickers per instance.

uniform vec3 base_color : source_color = vec3(1.0, 0.5, 0.05);
uniform vec3 tip_color : source_color = vec3(0.95, 0.18, 0.03);
uniform float energy = 1.3;
uniform float height = 0.5;   // flame height in model units (the mesh origin is its base)

varying float rel_h;
varying float phase;

void vertex() {
	phase = dot(MODEL_MATRIX[3].xyz, vec3(1.7, 0.0, 2.3));
	float h = clamp(VERTEX.y / height, 0.0, 1.0);
	rel_h = h;
	float t = TIME * 7.0 + phase;
	VERTEX.x += sin(t + VERTEX.y * 9.0) * 0.035 * h;
	VERTEX.z += cos(t * 0.8 + VERTEX.y * 7.0) * 0.025 * h;
	VERTEX.y += (sin(t * 1.3) * 0.5 + 0.5) * 0.06 * h;
}

void fragment() {
	float flick = 0.85 + 0.15 * sin(TIME * 13.0 + phase) * sin(TIME * 7.3 + phase * 1.7);
	// Hot at the root, deep red-orange at the tips (bright emission washes out under the
	// tonemapper, so the colours carry the heat rather than the energy).
	vec3 c = mix(base_color, tip_color, smoothstep(0.15, 1.0, rel_h));
	// Unshaded: ALBEDO is already the final colour; keep emission low so bloom adds a halo
	// without blowing the flame out to white.
	ALBEDO = c * (0.8 + 0.2 * flick);
	EMISSION = c * energy * flick * 0.22;
}
