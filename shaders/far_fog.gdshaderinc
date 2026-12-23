// The fog of the far hills (backdrop and far trees). The engine's depth and volumetric fog stay as they are; this only
// changes the surface so that the depth fog's result comes out as wanted: (1) in clear daylight its thickness is held
// back with the distance, so ridges recede in layers instead of one flat fog tone; (2) the fog on a far hill is never
// brighter than the sky behind that very pixel. FarHaze (src/render/far_haze.gd) copies the environment into these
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

// Changes albedo and returns the emission to write, for a pixel at `dist` seen towards `dir_y` (world y of the ray).
vec3 far_fog(float dist, float dir_y, inout vec3 albedo) {
	float engine = pow(smoothstep(far_fog_begin, far_fog_end, dist), far_fog_curve) * far_fog_density;
	float layer = mix(far_ridge_fog.x, far_ridge_fog.y, smoothstep(far_ridge_m.x, far_ridge_m.y, dist));
	float amount = mix(engine, min(engine, layer), far_day);
	float elevation = 1.0 - acos(clamp(dir_y, -1.0, 1.0)) / (PI * 0.5);
	float up = clamp(1.0 - pow(max(1.0 - elevation, 0.0), 1.0 / far_sky_curve), 0.0, 1.0);
	vec3 sky = mix(mix(far_sky_horizon, far_sky_top, up), far_fog_color, far_sky_affect);
	vec3 luma = vec3(0.2126, 0.7152, 0.0722);
	float over = dot(far_fog_color, luma);
	vec3 fog = far_fog_color * min(1.0, far_sky_gain * dot(sky, luma) / max(over, 0.00001));
	// Engine: out = (1 - engine) * surface + engine * far_fog_color. Wanted: (1 - amount) * lit + amount * fog.
	float keep = 1.0 / max(1.0 - engine, 0.05);
	albedo *= (1.0 - amount) * keep;
	return (amount * fog - engine * far_fog_color) * keep;
}
