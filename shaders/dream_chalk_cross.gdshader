// A cross chalked on a door of the drowned village (DreamTownShadow): two uneven strokes gone over by hand, broken by
// the grain of the wood, pale and cold, with a faint glow of its own. No two alike (INSTANCE_CUSTOM.r).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

uniform vec4 chalk : source_color = vec4(0.62, 0.7, 0.8, 1.0);

varying float seed;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// x: distance to the stroke from a to b, y: how far along it (0..1)
vec2 stroke(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float h = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
	return vec2(length(p - a - ab * h), h);
}

void vertex() {
	seed = INSTANCE_CUSTOM.r * 37.0;
}

void fragment() {
	// metres-like, the card being taller than wide
	vec2 p = (UV - 0.5) * vec2(0.74, 1.0);
	vec2 wobble = vec2(noise(p * 9.0 + seed), noise(p * 9.0 + seed + 11.0)) - 0.5;
	p += wobble * 0.045;
	float tilt = (hash(vec2(seed, 1.0)) - 0.5) * 0.12;
	vec2 down = stroke(p, vec2(tilt * 0.6, -0.4), vec2(-tilt * 0.4, 0.42));
	vec2 across = stroke(p, vec2(-0.27, -0.16 + tilt * 0.5), vec2(0.26, -0.18 - tilt * 0.5));
	float body = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 s = i == 0 ? down : across;
		// pressed hard at the start, thinning where the hand lifts
		float wide = mix(0.042, 0.022, s.y) * (0.75 + 0.5 * noise(vec2(s.y * 7.0, seed + float(i) * 5.0)));
		body = max(body, 1.0 - smoothstep(wide * 0.55, wide, s.x));
	}
	float grain = noise(UV * vec2(90.0, 120.0) + seed) * 0.6 + noise(UV * vec2(260.0, 30.0) + seed) * 0.4;
	float chalked = body * smoothstep(0.22, 0.55, grain);
	float glow = exp(-min(down.x, across.x) * 18.0) * 0.08;
	ALBEDO = chalk.rgb * (0.82 + 0.3 * grain);
	ALPHA = clamp(chalked * 0.92 + glow, 0.0, 1.0);
}
