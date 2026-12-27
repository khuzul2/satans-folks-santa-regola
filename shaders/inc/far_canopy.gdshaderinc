// The far wood as the backdrop draws it (canopy in src/world/backdrop_rock.gdshader; keep both in step, a test compares them). Far
// off, the terrain's own edge takes this tone (master_world, far_terrain), so that no line shows where the backdrop begins: the
// backdrop has rows of tree tops there and no gloss, and bare ground beside it stood out as a pale slab.

uniform vec3 far_canopy_dark : source_color = vec3(0.0350, 0.0480, 0.0340);
uniform vec3 far_canopy_light : source_color = vec3(0.1500, 0.1750, 0.1150);

float far_canopy_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float far_canopy_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = far_canopy_hash(i);
	float b = far_canopy_hash(i + vec2(1.0, 0.0));
	float c = far_canopy_hash(i + vec2(0.0, 1.0));
	float d = far_canopy_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 far_canopy(vec3 wpos) {
	vec2 p = wpos.xz;
	vec2 q = p * 0.021 + 11.0;
	float n_mid = 0.6 * far_canopy_noise(q) + 0.3 * far_canopy_noise(q * 2.13 + 7.1) + 0.1 * far_canopy_noise(q * 4.7 + 3.3);
	float crowns = far_canopy_noise(p * 0.14 + vec2(wpos.y * 0.11, wpos.y * 0.07)) * 0.6 + far_canopy_noise(p * 0.29 + wpos.y * 0.13) * 0.4;
	return mix(far_canopy_dark, far_canopy_light, smoothstep(0.25, 0.8, crowns) * (0.45 + 0.8 * n_mid));
}
