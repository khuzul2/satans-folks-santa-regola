shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_disabled;
// The water of the Nardis Waterfall, seen from 150 to 400 m (src/world/nardis_fall.gd). Ribbons of the forge:
// UV.y metres of flow from the lip, UV.x 0..1 across, COLOR.r foam, COLOR.g how far the edges break up. Long
// streaks in several layers fall at 15 to 25 m/s, knots of foam pulse among them and the edges are torn. Every
// layer fades to its mean where it gets finer than a pixel, so nothing shimmers. Fogged as the far hills are; it
// takes no snow.

#include "res://shaders/far_fog.gdshaderinc"

uniform vec3 water_colour : source_color = vec3(0.88, 0.91, 0.94);
uniform float fall_speed = 19.0;                // m/s
uniform float opacity = 0.95;
uniform vec2 lost_m = vec2(1000.0, 1001.0);      // from the first to the second metre of flow it is lost to sight, among trees say

varying vec4 vcol;
varying vec3 wpos;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// One layer of falling streaks: `across` of them over the width, each about `len` metres, at `speed` m/s.
float streaks(vec2 uv, float across, float len, float speed, float seed) {
	vec2 q = vec2(uv.x * across + seed, (uv.y - TIME * speed) / len);
	q.x += value(vec2(q.y * 0.45, seed)) * 0.8;       // the strands wander
	vec2 fine = fwidth(vec2(uv.x * across, uv.y / len));
	float n = value(q);
	return mix(n, 0.5, smoothstep(0.4, 1.1, max(fine.x, fine.y)));
}

void vertex() {
	vcol = COLOR;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float wide = streaks(UV, 3.0, 23.0, fall_speed * 0.82, 1.7);
	float mid = streaks(UV, 7.0, 10.0, fall_speed, 9.3);
	float fine = streaks(UV, 15.0, 4.5, fall_speed * 1.2, 23.1);
	float body = wide * 0.45 + mid * 0.35 + fine * 0.2;
	// Knots of foam that swell and thin as they come down.
	float knot = smoothstep(0.55, 0.85, streaks(UV, 2.2, 6.5, fall_speed * 1.05, 41.0))
			* (0.6 + 0.4 * sin(TIME * 2.1 + UV.y * 0.13 + value(vec2(UV.y * 0.05 - TIME * 0.9, 3.0)) * 6.0));
	float foam = clamp(vcol.r * 0.8 + knot * 0.6 + (body - 0.5) * 1.3, 0.0, 1.0);
	// Torn edges: the outer strands break away and come back.
	float side = 1.0 - abs(UV.x * 2.0 - 1.0);
	float tear = streaks(UV, 5.0, 7.0, fall_speed * 0.9, 57.0) - 0.5;
	float edge = smoothstep(0.0, 0.18 + 0.55 * vcol.g, side + tear * (0.35 + 0.8 * vcol.g));
	float alpha = edge * clamp(0.5 + 0.55 * foam + (body - 0.5) * 0.9, 0.0, 1.0) * opacity;
	alpha *= 1.0 - vcol.g * 0.35 * (1.0 - mid);
	alpha *= 1.0 - smoothstep(lost_m.x, lost_m.y, UV.y);
	vec3 albedo = water_colour * (0.72 + 0.34 * foam);
	float dist = length(VERTEX);
	EMISSION = far_fog(dist, (INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).y, wpos, 0.4, albedo);
	ALBEDO = albedo;
	ALPHA = alpha;
	ROUGHNESS = 1.0;
	// White water scatters the light: it is lit from above and from the village's side whatever the sheet's own fold.
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(0.45, 0.85, 0.25)), 0.0)).xyz);
}
