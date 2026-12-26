shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// The far mountain ring (PM1-R2-T). Vertex colour carries masks baked by content_src/world/height_base.py:
// R forest, G snow, B steep rock. The shader breaks the mask edges with noise (ragged conifer treeline,
// snow in patches that follow the slope), adds rock strata and scree, and roughens the normal. Dark and
// desaturated on purpose: the engine fog does the rest (art-direction.md, far = grey-green, low contrast).

#include "res://shaders/far_fog.gdshaderinc"
#include "res://shaders/inc/snow_line.gdshaderinc"

uniform vec3 forest_dark : source_color = vec3(0.0350, 0.0480, 0.0340);
uniform vec3 forest_light : source_color = vec3(0.1500, 0.1750, 0.1150);
uniform vec3 scree_col : source_color = vec3(0.150, 0.150, 0.130);
uniform vec3 rock_col : source_color = vec3(0.200, 0.198, 0.188);
// Forest by the land itself, where the baked mask calls a steep wall bare: up to this height, on slopes whose
// normal.y is above the limit (about 65 degrees).
uniform float tree_line = 520.0;
uniform float tree_line_jitter = 180.0;
uniform float forest_normal_y = 0.45;
uniform vec3 haze_col : source_color = vec3(0.32, 0.37, 0.41);
uniform float haze_amount = 0.55;              // daylight aerial perspective in the colour, far_ridge_m.y = full
uniform vec3 snow_col : source_color = vec3(0.30, 0.33, 0.37);
uniform float normal_roughen = 0.55;

varying vec3 wpos;
varying vec3 vmask;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm2(vec2 p) {
	return 0.6 * vnoise(p) + 0.3 * vnoise(p * 2.13 + 7.1) + 0.1 * vnoise(p * 4.7 + 3.3);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vmask = COLOR.rgb;
}

void fragment() {
	vec2 p = wpos.xz;
	float n_big = fbm2(p * 0.004);
	float n_mid = fbm2(p * 0.021 + 11.0);
	float n_fine = vnoise(p * 0.11 + wpos.y * 0.05);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Ragged conifer treeline: the mask edge is torn by noise and by a saw of tree tops along the contour.
	float tops = abs(fract(p.x * 0.045 + p.y * 0.031 + n_mid * 2.0) * 2.0 - 1.0);
	float edge = vmask.r + (n_mid - 0.5) * 0.55 + (tops - 0.5) * 0.22 + (n_fine - 0.5) * 0.18;
	float line = tree_line + (n_big - 0.5) * 2.0 * tree_line_jitter + (tops - 0.5) * 30.0;
	float slope_ok = smoothstep(forest_normal_y - 0.04, forest_normal_y + 0.04, wn.y + (n_fine - 0.5) * 0.08);
	float land = (1.0 - smoothstep(line - 25.0, line + 25.0, wpos.y)) * slope_ok;
	float forest = max(smoothstep(0.44, 0.54, edge), land);
	// Rock and scree: steepness from the mask and from the smoothed normal; strata bands on the rock.
	float steep = smoothstep(0.18, 0.62, vmask.b + (n_mid - 0.5) * 0.5 + (0.78 - wn.y) * 0.9);
	float strata = 0.82 + 0.18 * sin(wpos.y * 0.21 + n_mid * 9.0) * (0.5 + 0.5 * n_fine);
	vec3 rock = mix(scree_col, rock_col * strata, steep);
	rock *= 0.75 + 0.5 * n_fine;
	// Tree-crown mottling (rows of tops 9 to 20 m apart), so a slope reads as forest and not as a slab.
	// Height shifts the pattern, so that it does not smear into streaks down a steep wall.
	float crowns = vnoise(p * 0.14 + vec2(wpos.y * 0.11, wpos.y * 0.07)) * 0.6 + vnoise(p * 0.29 + wpos.y * 0.13) * 0.4;
	vec3 canopy = mix(forest_dark, forest_light, smoothstep(0.25, 0.8, crowns) * (0.45 + 0.8 * n_mid));
	vec3 col = mix(rock, canopy, forest);
	// Snow settles on the gentle ground above the rock line and clings in streaks to steeper rock.
	float snow = smoothstep(0.42, 0.56, vmask.g + (n_mid - 0.5) * 0.45 + (n_fine - 0.5) * 0.15 + (wn.y - 0.6) * 0.25);
	col = mix(col, snow_col * (0.85 + 0.3 * n_fine), snow * (1.0 - forest));
	// The snow line of the Shadow (LORE-4): all of it on open ground, on steep rock mostly the ledges, and in the
	// forest white ground between the crowns, which stay mostly dark (the ridge trees stand against it).
	float fallen = snow_cover(wpos, wn);
	if (fallen > 0.0) {
		float ledge = smoothstep(0.35, 0.85, sin(wpos.y * 0.33 + n_mid * 11.0 + n_big * 7.0) * 0.5 + 0.5 + (n_fine - 0.5) * 0.7);
		float rocky = smoothstep(0.25, 0.75, steep);
		float open_snow = fallen * mix(1.0, max(ledge, snow_limits.z * n_fine), rocky);
		float dust = fallen * mix(1.0, 1.0 - snow_limits.w * 0.8, smoothstep(0.35, 0.75, crowns));
		// By day the haze takes most of a far ridge: its snow is a little brighter there, so that it still reads.
		float carry = 1.0 + far_day * 1.4 * smoothstep(400.0, 1400.0, length(VERTEX));
		col = mix(col, snow_colour * carry * (0.88 + 0.22 * n_fine), mix(open_snow, dust, forest));
	}
	float dist = length(VERTEX);
	vec3 albedo = mix(col, haze_col, haze_amount * far_day * smoothstep(far_ridge_m.x, far_ridge_m.y, dist));
	EMISSION = far_fog(dist, (INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).y, wpos, 1.0, albedo);
	ALBEDO = albedo;
	ROUGHNESS = 1.0;
	// Rough, rocky shading instead of smooth slabs.
	float e = 6.0;
	float hx = vnoise((p + vec2(e, 0.0)) * 0.09) - vnoise((p - vec2(e, 0.0)) * 0.09);
	float hz = vnoise((p + vec2(0.0, e)) * 0.09) - vnoise((p - vec2(0.0, e)) * 0.09);
	vec3 pert = normalize(wn + normal_roughen * (1.0 - forest * 0.6) * vec3(hx, 0.0, hz));
	NORMAL = normalize((VIEW_MATRIX * vec4(pert, 0.0)).xyz);
}
