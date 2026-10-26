shader_type spatial;
render_mode unshaded, shadows_disabled;

// Cartoon brazier flame: licks sideways with height, orange edges, a yellow heart.
// `base_y` / `height` locate the flame in object space (the node origin is its base).

uniform vec4 edge : source_color = vec4(1.0, 0.22, 0.02, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.68, 0.12, 1.0);
uniform float height = 1.7;
uniform float energy = 0.95;
uniform float seed = 0.0;

varying float h;

void vertex() {
	h = clamp(VERTEX.y / height, 0.0, 1.0);
	float t = TIME * 7.0 + seed;
	VERTEX.x += sin(t + VERTEX.y * 3.0) * 0.09 * h;
	VERTEX.z += cos(t * 0.8 + VERTEX.y * 2.5) * 0.07 * h;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float inner = smoothstep(0.25, 0.9, facing) * (1.0 - h * 0.6);
	vec3 col = mix(edge.rgb, core.rgb, inner);
	col = mix(col, edge.rgb * 0.9, smoothstep(0.55, 1.0, h));
	ALBEDO = col * energy;
}
