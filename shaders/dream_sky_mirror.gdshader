// Dream look A, "Drowned mirror": the sky is the village, upside down, seen from under the water. Three skylines
// of gabled roofs and bell towers hang from a dim luminous ceiling (the surface, with slow ripple light);
// a few windows burn amber. Everything fades into the horizon haze, so the world is doubled, not missing.
shader_type sky;

#include "res://shaders/inc/noise.gdshaderinc"

uniform vec3 horizon_color : source_color = vec3(0.12, 0.08, 0.06);
uniform vec3 haze_color : source_color = vec3(0.24, 0.16, 0.115);
uniform vec3 surface_color : source_color = vec3(0.9, 0.62, 0.38);
uniform vec3 window_color : source_color = vec3(1.0, 0.58, 0.22);
uniform float village_visibility : hint_range(0.0, 1.0) = 1.0;

const float TAU_C = 6.2831853;

// One skyline layer. Returns 1.0 inside a building, writes the window glow.
float layer(vec3 d, float ground_y, float drop, float cells, float seed, out float window) {
	window = 0.0;
	float a = atan(d.x, d.z) / TAU_C + 0.5;
	float x = a * cells;
	float id = floor(x);
	float f = fract(x);
	float h = nz_hash21(vec2(id, seed));
	float h2 = nz_hash21(vec2(id * 1.7, seed + 5.0));
	float present = step(0.12, h2);
	float body = drop * (0.35 + 0.65 * h);
	float eave = ground_y - body;
	float tri = 1.0 - abs(2.0 * f - 1.0);                 // 1 in the middle of the cell
	float tip = eave;
	float lo = 0.04 + 0.28 * nz_hash21(vec2(id, seed + 2.0));
	float hi = 0.96 - 0.28 * nz_hash21(vec2(id, seed + 3.0));
	float inside_w = step(lo, f) * step(f, hi);
	tri = 1.0 - abs(2.0 * (f - lo) / max(hi - lo, 0.05) - 1.0);
	tip = eave - drop * 0.95 * (0.5 + h) * tri;
	bool tower = h2 > 0.965;
	if (tower) {
		float tw = step(0.38, f) * step(f, 0.62);
		float tc = 1.0 - abs(2.0 * f - 1.0);
		float spire = ground_y - drop * 3.2 * pow(tc, 1.6);
		tip = spire;
		inside_w = tw;
		eave = ground_y - drop * 1.6;
	}
	float inside = step(tip, d.y) * step(d.y, ground_y + 0.02) * inside_w * present;
	// windows: only in the walls (between the ground line and the eave)
	float wall = step(eave, d.y) * step(d.y, ground_y - 0.01);
	vec2 g = vec2(fract(f * 3.0), fract((ground_y - d.y) / max(drop * 0.28, 0.001)));
	float wh = nz_hash21(vec2(id * 3.0 + floor(f * 3.0), floor((ground_y - d.y) / max(drop * 0.28, 0.001)) + seed));
	float lit = step(0.84, wh) * step(0.3, g.x) * step(g.x, 0.7) * step(0.3, g.y) * step(g.y, 0.75);
	window = lit * wall * inside * (0.7 + 0.3 * sin(TIME * (1.0 + wh * 3.0) + wh * 40.0));
	return inside;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = clamp(d.y, 0.0, 1.0);
	// The ceiling of the world: dim light, with slow ripple bands like the surface seen from below.
	vec2 puv = d.xz / max(d.y, 0.12);
	float n = nz_fbm2(puv * 1.3 + vec2(TIME * 0.02, -TIME * 0.015));
	float bands = pow(1.0 - abs(sin(n * 14.0 + TIME * 0.25)), 5.0);
	float zenith = smoothstep(0.25, 1.0, up);
	vec3 col = mix(horizon_color, haze_color, smoothstep(0.0, 0.35, up));
	col += surface_color * (0.10 + 0.55 * bands * 0.5) * zenith * (0.55 + 0.45 * n);
	// The village, three layers deep, nearest highest.
	float win;
	float l0 = layer(d, 0.58, 0.10, 46.0, 1.0, win);
	float win0 = win;
	float l1 = layer(d, 0.42, 0.07, 74.0, 9.0, win);
	float win1 = win;
	float l2 = layer(d, 0.28, 0.045, 118.0, 21.0, win);
	float win2 = win;
	vec3 far_col = mix(col, horizon_color, 0.55);
	vec3 mid_col = mix(col * 0.35, horizon_color, 0.45);
	vec3 near_col = vec3(0.016, 0.010, 0.008);
	float v = village_visibility;
	col = mix(col, far_col * 0.7, l2 * v);
	col += window_color * win2 * 0.35 * v;
	col = mix(col, mid_col, l1 * v);
	col += window_color * win1 * 0.55 * v;
	col = mix(col, near_col, l0 * v);
	col += window_color * win0 * 0.9 * v;
	// Everything dissolves into the horizon.
	col = mix(horizon_color, col, smoothstep(0.015, 0.22, d.y));
	if (d.y < 0.0) {
		col = horizon_color;
	}
	COLOR = col;
}
