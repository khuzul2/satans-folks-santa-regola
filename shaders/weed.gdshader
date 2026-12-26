shader_type spatial;
render_mode cull_disabled;
// Broad-leaved weeds of the vegetation field (PM1-R5-F): dock, burdock, plantain. FoliageMeshBuilder.build_weed gives the soft
// ovate leaves (the silhouette is geometry); here a muted green with a pale midrib and side veins, a red-brown tinge on some
// leaves and on the seed stalk, a gentle sway from g_wind and light through the leaf. Applied by GrassField to the kit
// plant-1 models, so the vegetation recipe is untouched.

global uniform vec3 g_wind;
global uniform float g_wetness;
#include "res://shaders/inc/leaf_green.gdshaderinc"
uniform float green_amount : hint_range(0.0, 1.0) = 1.0;

uniform vec3 col_base : source_color = vec3(0.085, 0.120, 0.045);
uniform vec3 col_tip : source_color = vec3(0.200, 0.240, 0.090);
uniform vec3 col_rib : source_color = vec3(0.250, 0.275, 0.150);
uniform vec3 col_red : source_color = vec3(0.220, 0.100, 0.050);
uniform vec3 col_seed : source_color = vec3(0.250, 0.115, 0.050);
uniform vec3 col_stalk : source_color = vec3(0.140, 0.085, 0.050);
uniform float veins = 7.0;
uniform float translucency : hint_range(0.0, 3.0) = 1.0;
uniform float mesh_height = 0.5;

varying float v_tone;
varying float v_along;
varying float v_kind;

#include "res://shaders/inc/autumn.gdshaderinc"

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ws = length(g_wind.xz);
	vec2 wdir = ws > 0.001 ? g_wind.xz / ws : vec2(1.0, 0.0);
	float k = clamp(VERTEX.y / max(mesh_height, 0.01), 0.0, 1.0);
	vec2 org = MODEL_MATRIX[3].xz;
	float travel = dot(org, wdir);
	float gust = 0.5 + 0.5 * sin(travel * 0.16 - TIME * (0.9 + 1.4 * ws));
	float flutter = sin(TIME * (3.0 + 3.0 * ws) + dot(org, vec2(1.7, 2.3)) + COLOR.r * 12.0);
	w.xz += wdir * (gust * 0.8 + 0.2 * flutter) * (0.015 + 0.10 * clamp(ws, 0.0, 1.4)) * k * k;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	v_tone = COLOR.r;
	v_along = COLOR.g;
	v_kind = COLOR.a;
	// LORE-5: a stubble field was mown: no plant stands in it
	if (au_field(MODEL_MATRIX[3].xz).x > 0.4) {
		VERTEX *= 0.0;
	}
}

void fragment() {
	vec3 c;
	if (v_kind < 0.25) {
		c = col_stalk * (0.8 + 0.4 * v_tone);
	} else if (v_kind < 0.75) {
		c = col_seed * (0.7 + 0.6 * v_tone);
	} else {
		float along = clamp(UV.y, 0.0, 1.0);
		float x = abs(UV.x);
		c = mix(col_base, col_tip, smoothstep(0.0, 1.0, along) * (0.5 + 0.5 * v_tone));
		// the odd reddened leaf (dock) and a ragged dry edge
		c = mix(c, col_red, step(0.86, fract(v_tone * 5.7)) * 0.55);
		float side = abs(fract(along * veins - x * 1.6) - 0.5) * 2.0;
		float vein = smoothstep(0.82, 1.0, side) * (1.0 - x) * step(0.12, along);
		float rib = smoothstep(0.1, 0.0, x) * (1.0 - 0.5 * along);
		c = mix(c, col_rib, max(vein * 0.32, rib * 0.7));
		c *= 0.85 + 0.3 * v_tone;
		c *= mix(0.55, 1.0, smoothstep(0.0, 0.35, along));
		c = mix(c, c * vec3(1.15, 1.0, 0.7), smoothstep(0.85, 1.0, x) * 0.5);
		c = leaf_green(c, green_amount);
	}
	c *= mix(1.0, 0.62, clamp(g_wetness, 0.0, 1.0));
	ALBEDO = c;
	ROUGHNESS = 0.7;
	SPECULAR = 0.25;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float diff = max(ndl, 0.0) * 0.6 + 0.4 * abs(ndl);
	float through = pow(clamp(dot(LIGHT, -VIEW), 0.0, 1.0), 2.0) * translucency;
	DIFFUSE_LIGHT += (diff + through) * ATTENUATION * LIGHT_COLOR / PI;
}
