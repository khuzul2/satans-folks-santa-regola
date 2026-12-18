// Small procedural noise helpers shared by the world shaders (no textures, no TIME).

float nz_hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float nz_value(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = nz_hash21(i);
	float b = nz_hash21(i + vec2(1.0, 0.0));
	float c = nz_hash21(i + vec2(0.0, 1.0));
	float d = nz_hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Two octaves, range about 0..1, mean about 0.5.
float nz_fbm2(vec2 p) {
	return nz_value(p) * 0.62 + nz_value(p * 2.13 + vec2(7.7, 3.1)) * 0.38;
}
