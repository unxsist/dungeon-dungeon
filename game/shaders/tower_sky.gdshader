shader_type sky;

// The career map's sky over the street: an ordinary city night. Deep blue overhead, the dull
// orange of street lights along the horizon, a few stars and a thin moon. Nothing hellish up
// here; that's all underneath.

uniform vec3 top_color : source_color = vec3(0.015, 0.02, 0.05);
uniform vec3 mid_color : source_color = vec3(0.05, 0.06, 0.12);
uniform vec3 horizon_color : source_color = vec3(0.36, 0.2, 0.15);
uniform vec3 moon_color : source_color = vec3(0.95, 0.92, 0.8);
uniform vec3 moon_dir = vec3(0.42, 0.34, -0.84);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void sky() {
	float y = EYEDIR.y;
	vec3 col = mix(mid_color, top_color, smoothstep(0.0, 0.5, y));
	col = mix(col, horizon_color, exp(-max(y, 0.0) * 14.0) * 0.8);
	// Stars: sparse, small, twinkling a little; fewer near the glow of the city.
	vec2 uv = vec2(atan(EYEDIR.x, -EYEDIR.z), y) * 180.0;
	vec2 c = floor(uv);
	float s = hash(c);
	if (s > 0.992) {
		float d = length(fract(uv) - 0.5);
		float tw = 0.7 + 0.3 * sin(TIME * (1.0 + s * 3.0) + s * 40.0);
		col += vec3(0.8, 0.85, 1.0) * (1.0 - smoothstep(0.08, 0.3, d)) * tw * smoothstep(0.03, 0.2, y);
	}
	// A thin crescent moon with a soft halo.
	vec3 md = normalize(moon_dir);
	float a = acos(clamp(dot(EYEDIR, md), -1.0, 1.0));
	vec3 off = normalize(md + vec3(-0.012, 0.01, 0.0));
	float b = acos(clamp(dot(EYEDIR, off), -1.0, 1.0));
	float disk = (1.0 - smoothstep(0.024, 0.026, a)) * smoothstep(0.022, 0.025, b);
	col += moon_color * disk * 1.4;
	col += moon_color * exp(-a * 18.0) * 0.06;
	if (y < 0.0) {
		col = mix(horizon_color, vec3(0.04, 0.03, 0.04), smoothstep(0.0, -0.2, y));
	}
	COLOR = col;
}
