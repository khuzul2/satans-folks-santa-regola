// The depth fog of the far hills (backdrop and far trees). The same curve as the engine's, but in clear daylight its
// thickness is held back with the distance, so ridges recede in layers instead of one flat fog tone. FarHaze
// (src/render/far_haze.gd) copies the environment into these uniforms; at their defaults there is no fog.

uniform vec3 far_fog_color = vec3(0.0);        // linear, energy included
uniform float far_fog_begin = 0.0;
uniform float far_fog_end = 100.0;
uniform float far_fog_curve = 1.0;
uniform float far_fog_density = 0.0;
uniform float far_day = 0.0;                   // 0..1: how much the daylight layering applies
uniform vec2 far_ridge_fog = vec2(0.5, 0.82);  // most fog at the near and the far distance
uniform vec2 far_ridge_m = vec2(350.0, 1700.0);

vec4 far_fog(float dist) {
	float amount = pow(smoothstep(far_fog_begin, far_fog_end, dist), far_fog_curve) * far_fog_density;
	float layer = mix(far_ridge_fog.x, far_ridge_fog.y, smoothstep(far_ridge_m.x, far_ridge_m.y, dist));
	amount = mix(amount, min(amount, layer), far_day);
	return vec4(far_fog_color, amount);
}
