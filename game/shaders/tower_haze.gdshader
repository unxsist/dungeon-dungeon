shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;

// Heat haze over the career map (TowerView): a quad that covers the camera's view and redraws
// what is behind it, wavering. It finds where each pixel lands on the cut face (z = face_z) and
// wavers more the deeper that is, nothing near the street. Drawn first among the see-through
// things (render priority), so the labels, sparks and embers drawn after it stay crisp.

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float face_z = 1.6;
// Where it starts and where it is strongest (world heights), and how far it moves (pixels).
uniform float from_y = -50.0;
uniform float full_y = -100.0;
uniform float pixels = 1.3;
// The rooms' column (x) wavers less: they are the readable part.
uniform vec2 rooms = vec2(-8.8, 8.8);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	// The quad covers the whole screen, whatever the camera.
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

void fragment() {
	// The ray through this pixel, to the cut face.
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.0, 1.0);
	vec3 dir = (INV_VIEW_MATRIX * vec4(normalize(v.xyz / v.w), 0.0)).xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 p = cam + dir * ((face_z - cam.z) / dir.z);
	float k = smoothstep(from_y, full_y, p.y);
	k *= p.x > rooms.x && p.x < rooms.y ? 0.35 : 1.0;
	if (k <= 0.001) {
		discard;
	}
	// Rising, wavering air: noise drifting upwards in world space.
	vec2 q = p.xy * vec2(0.55, 0.32) + vec2(0.0, -TIME * 0.9);
	vec2 o = vec2(vnoise(q) - 0.5, vnoise(q + vec2(5.2, 1.3)) - 0.5);
	o += 0.5 * vec2(sin(p.y * 3.1 + TIME * 4.0), 0.0) * vnoise(q * 0.5 + 3.0);
	vec2 px = 1.0 / vec2(textureSize(screen, 0));
	ALBEDO = texture(screen, SCREEN_UV + o * px * pixels * k * 2.0).rgb;
	ALPHA = 1.0;
}
