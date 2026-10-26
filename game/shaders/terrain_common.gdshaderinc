// Shared helpers for the terrain shaders (see TerrainMesher for the vertex data layout:
// COLOR.rgb = baked AO, COLOR.a = lava heat, UV2.x = tile seed, UV2.y = outline distance on
// tops or 10 + height fraction on side faces).

const float SIDE_BASE = 10.0;

float t_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float t_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(t_hash(i), t_hash(i + vec2(1.0, 0.0)), u.x),
			mix(t_hash(i + vec2(0.0, 1.0)), t_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float t_fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * t_noise(p);
		p = p * 2.07 + vec2(5.3, 1.9);
		a *= 0.5;
	}
	return v / 0.875;
}

// Hides tiling: two samples at different offsets, blended by a low-frequency noise
// (after Inigo Quilez's "texture repetition" technique, variant 3). The same offsets
// are used for albedo and normal, so pass both samplers in one call.
struct NoTile {
	vec4 albedo;
	vec3 normal;
};

NoTile t_sample_notile(sampler2D albedo, sampler2D nmap, vec2 uv, vec2 macro_pos) {
	float k = t_noise(macro_pos);
	float l = k * 6.0;
	float ia = floor(l);
	float f = fract(l);
	vec2 offa = sin(vec2(3.0, 7.0) * ia);
	vec2 offb = sin(vec2(3.0, 7.0) * (ia + 1.0));
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec4 ca = textureGrad(albedo, uv + offa, dx, dy);
	vec4 cb = textureGrad(albedo, uv + offb, dx, dy);
	vec3 na = textureGrad(nmap, uv + offa, dx, dy).rgb;
	vec3 nb = textureGrad(nmap, uv + offb, dx, dy).rgb;
	vec3 diff = ca.rgb - cb.rgb;
	float b = smoothstep(0.2, 0.8, f - 0.1 * (diff.x + diff.y + diff.z));
	NoTile o;
	o.albedo = mix(ca, cb, b);
	o.normal = mix(na, nb, b);
	return o;
}

// Large soft brightness / hue drift so big areas do not look uniform.
vec3 t_macro(vec3 col, vec2 world_xz, float amount) {
	float m = t_fbm(world_xz * 0.045) - 0.5;
	float m2 = t_noise(world_xz * 0.11 + vec2(40.0, 17.0)) - 0.5;
	col *= 1.0 + m * amount * 2.0;
	col.r *= 1.0 + m2 * amount;
	col.b *= 1.0 - m2 * amount;
	return col;
}

vec3 t_saturate(vec3 c, float s) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	return mix(vec3(l), c, s);
}

// Lava heat glow colour for a given heat (0..1).
vec3 t_heat_color(float h) {
	return mix(vec3(1.0, 0.25, 0.04), vec3(1.0, 0.62, 0.18), h * h);
}
