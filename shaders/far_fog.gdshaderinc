// The fog of the far hills (backdrop and far trees). The engine's depth and volumetric fog stay as they are; this only
// changes the surface so that the depth fog's result comes out as wanted: (1) in clear daylight its thickness is held
// back with the distance, so ridges recede in layers instead of one flat fog tone; (2) the fog on a far hill is never
// brighter than the sky behind that very pixel. A third change (LOOK-1) lays mist at the foot of the far wood, in its own
// colour, which may be brighter than that sky limit. FarHaze (src/render/far_haze.gd) copies the environment into these
// uniforms; at their defaults nothing changes.

uniform vec3 far_fog_color = vec3(0.0);        // linear, energy included
uniform float far_fog_begin = 0.0;
uniform float far_fog_end = 100.0;
uniform float far_fog_curve = 1.0;
uniform float far_fog_density = 0.0;
uniform float far_day = 0.0;                   // 0..1: how much the daylight layering applies
uniform vec2 far_ridge_fog = vec2(0.5, 0.82);  // most fog at the near and the far distance
uniform vec2 far_ridge_m = vec2(350.0, 1700.0);
uniform vec3 far_sky_horizon = vec3(0.0);      // linear, energy included (the ProceduralSkyMaterial's gradient)
uniform vec3 far_sky_top = vec3(0.0);
uniform float far_sky_curve = 0.15;
uniform float far_sky_affect = 0.0;            // the share of the depth fog on the sky itself
uniform float far_sky_gain = 0.92;             // a fogged hill is at most this bright against the sky behind it
uniform float far_mist = 0.0;                  // 0..1: the most the foot mist hides, weather and hour included
uniform vec3 far_mist_color = vec3(0.0);       // linear, energy included
uniform vec2 far_mist_m = vec2(90.0, 180.0);   // metres from the camera: the mist begins, is full
uniform vec3 far_mist_height = vec3(-6.0, 4.0, 40.0); // valley floor (world y); full below, none above (metres over it)
uniform vec2 far_mist_noise = vec2(90.0, 12.0); // size of the noise (m) and how far it moves the top edge (m)
uniform float far_mist_drift = 0.0;            // metres the noise has drifted
uniform float far_mist_high = 0.0;             // 0..1: the share of the mist that still lies above the top edge

float far_mist_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float far_mist_value(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(far_mist_hash(i), far_mist_hash(i + vec2(1.0, 0.0)), f.x),
			mix(far_mist_hash(i + vec2(0.0, 1.0)), far_mist_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// How much of a pixel at `wpos`, `dist` metres away, the foot mist takes: far things low in the valley, under an uneven
// top edge and a little thinner here and there.
float far_mist_amount(float dist, vec3 wpos) {
	if (far_mist <= 0.0) {
		return 0.0;
	}
	vec2 q = (wpos.xz + vec2(far_mist_drift, 0.0)) / far_mist_noise.x;
	float n = far_mist_value(q) * 0.67 + far_mist_value(q * 2.3 + 17.0) * 0.33;
	float above = wpos.y - far_mist_height.x + (n - 0.5) * 2.0 * far_mist_noise.y;
	return far_mist * smoothstep(far_mist_m.x, far_mist_m.y, dist)
			* mix(far_mist_high, 1.0, 1.0 - smoothstep(far_mist_height.y, far_mist_height.z, above)) * (0.8 + 0.2 * n);
}

// The engine's depth fog amount at `dist`, as far_fog_* copy it.
float far_engine_fog(float dist) {
	return pow(smoothstep(far_fog_begin, far_fog_end, dist), far_fog_curve) * far_fog_density;
}

// Only the mist, over a surface whose fog stays the engine's: changes albedo and returns the emission to write, so that
// out = (1 - mist) * (the engine's result) + mist * far_mist_color.
vec3 far_mist_over(float dist, float mist, inout vec3 albedo) {
	float engine = far_engine_fog(dist);
	albedo *= 1.0 - mist;
	return mist * (far_mist_color - engine * far_fog_color) / max(1.0 - engine, 0.05);
}

// The share of the mist a piece of ground takes, by its world normal's y. Level ground takes little: seen at a grazing
// angle, the mist's whole rise with the distance shrinks to a few pixels there and would read as a bright line.
float far_mist_ground_share(float normal_y) {
	return mix(0.25, 1.0, smoothstep(0.02, 0.2, 1.0 - normal_y));
}

// Changes albedo and returns the emission to write, for a pixel at `wpos`, `dist` seen towards `dir_y` (world y of the ray).
vec3 far_fog(float dist, float dir_y, vec3 wpos, float mist_share, inout vec3 albedo) {
	float engine = far_engine_fog(dist);
	float layer = mix(far_ridge_fog.x, far_ridge_fog.y, smoothstep(far_ridge_m.x, far_ridge_m.y, dist));
	float amount = mix(engine, min(engine, layer), far_day);
	float elevation = 1.0 - acos(clamp(dir_y, -1.0, 1.0)) / (PI * 0.5);
	float up = clamp(1.0 - pow(max(1.0 - elevation, 0.0), 1.0 / far_sky_curve), 0.0, 1.0);
	vec3 sky = mix(mix(far_sky_horizon, far_sky_top, up), far_fog_color, far_sky_affect);
	vec3 luma = vec3(0.2126, 0.7152, 0.0722);
	float over = dot(far_fog_color, luma);
	vec3 fog = far_fog_color * min(1.0, far_sky_gain * dot(sky, luma) / max(over, 0.00001));
	// Engine: out = (1 - engine) * surface + engine * far_fog_color.
	// Wanted: (1 - mist) * ((1 - amount) * lit + amount * fog) + mist * far_mist_color.
	float mist = far_mist_amount(dist, wpos) * mist_share;
	float keep = 1.0 / max(1.0 - engine, 0.05);
	albedo *= (1.0 - mist) * (1.0 - amount) * keep;
	return ((1.0 - mist) * amount * fog + mist * far_mist_color - engine * far_fog_color) * keep;
}
