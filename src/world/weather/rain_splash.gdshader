shader_type particles;
// Rain splashes (M1-15): each particle is born at a random spot around the camera and sits on the
// terrain, found by a height lookup in the valley height map (R32F, one texel per metre).
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform vec2 center = vec2(0.0);
uniform float half_extent = 20.0;
uniform float ground_lift = 0.03;
uniform float start_scale = 0.35;
uniform float end_scale = 1.4;

uint hash(uint x) {
	x = ((x >> uint(16)) ^ x) * uint(73244475);
	x = ((x >> uint(16)) ^ x) * uint(73244475);
	x = (x >> uint(16)) ^ x;
	return x;
}

float rnd(inout uint s) {
	s = hash(s + uint(12345));
	return float(s & uint(0xFFFFFF)) / 16777215.0;
}

void start() {
	uint seed = hash(NUMBER + uint(1) + RANDOM_SEED);
	float rx = rnd(seed);
	float rz = rnd(seed);
	vec2 xz = center + (vec2(rx, rz) * 2.0 - 1.0) * half_extent;
	vec2 uv = (xz + vec2(512.5)) / 1025.0;
	float h = texture(height_tex, uv).r;
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = vec3(xz.x, h + ground_lift, xz.y);
	CUSTOM = vec4(0.0);
	ACTIVE = true;
}

void process() {
	CUSTOM.x += DELTA / LIFETIME;
	float t = clamp(CUSTOM.x, 0.0, 1.0);
	float s = mix(start_scale, end_scale, t);
	TRANSFORM[0].x = s;
	TRANSFORM[1].y = s;
	TRANSFORM[2].z = s;
	COLOR = vec4(1.0, 1.0, 1.0, 1.0 - t);
}
