// Dream fog volume: smoke whose density drifts slowly (3D value noise moved by TIME), thicker low down,
// faintly self-lit amber where it is dense (the candles' glow caught in it).
shader_type fog;

uniform vec3 smoke_albedo : source_color = vec3(0.20, 0.13, 0.085);
uniform vec3 inner_glow : source_color = vec3(1.0, 0.5, 0.18);
uniform float base_density = 0.035;
uniform float variation = 1.0;
uniform float scale = 0.07;
uniform float glow_amount = 0.0;
uniform float low_bias = 0.6;

float h31(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fog() {
	vec3 p = WORLD_POSITION * scale;
	vec3 flow = vec3(TIME * 0.012, TIME * 0.02, -TIME * 0.009);
	float n = vnoise(p + flow) * 0.65 + vnoise(p * 2.3 - flow * 1.7 + 5.0) * 0.35;
	float dens = mix(1.0, smoothstep(0.25, 0.8, n) * 2.2, variation);
	float low = mix(1.0, 1.0 - UVW.y, low_bias);
	DENSITY = base_density * dens * (0.35 + 1.3 * low);
	ALBEDO = smoke_albedo;
	EMISSION = inner_glow * glow_amount * dens * 0.04;
}
