shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// What lies about on the ground (tools/forge/ground/litter.py, src/world/dressing/ground_litter.gd): stones, clods, straw, twigs and scraps, a
// metre of them in one mesh. Nothing here moves with time: every lamp nearby would draw its shadows anew in each frame.
// COLOR.rgb the square root of the colour, a how open the place is to the sky; UV.x -1 and 1 at the edges of a blade, UV.y how much stone
// grain; UV2.x how much of the colour is soil; TANGENT points across a blade. INSTANCE_CUSTOM.x how dry and pale the ground there is by day.

global uniform float g_wetness;
global uniform float g_time_of_day;
#include "res://shaders/inc/day_k.gdshaderinc"

uniform sampler2D grain_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float grain_tile = 0.45;                               // metres of stone in one tile
uniform float grain_mean = 0.2;                                // the mean of grain_tex (linear), taken out of it
uniform float value : hint_range(0.0, 3.0) = 1.0;
uniform float night_value : hint_range(0.0, 1.0) = 0.42;        // the approved nights: the ground there is darker too, pale stones glowed on it
uniform float dry_soil : hint_range(0.0, 4.0) = 1.9;           // soil on dry ground beside that on the wet road, by day
uniform float wet_value : hint_range(0.0, 1.0) = 0.27;         // soaked by rain, as the mud round them darkens
uniform float reach = 26.0;                                    // metres from the eye where the last piece has gone into the ground
uniform float sink = 0.13;                                     // how deep: the tallest stone
uniform bool fold = false;                                     // tall things bow down to the ground instead: brushwood, boughs
uniform float blade_px = 0.0011;                               // half a pixel at 1 m: a straw is never drawn thinner, or it flickers

varying vec3 v_local;
varying vec3 v_face;
varying float v_tone;
varying float v_sky;

#include "res://shaders/inc/pit_cut.gdshaderinc"
#include "res://shaders/inc/sky_share.gdshaderinc"

void vertex() {
	vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;                 // the player's eye in the lamps' shadow passes too
	vec3 org = MODEL_MATRIX[3].xyz;
	float dist = distance(eye, org);
	float gone = smoothstep(reach * 0.7, reach, dist + fract(org.x * 3.7 + org.z * 5.3) * reach * 0.12);
	v_local = VERTEX + vec3(fract(org.x * 0.37), 0.0, fract(org.z * 0.41));
	v_face = NORMAL;
	v_sky = sky_share((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, vec3(0.0, 1.0, 0.0));
	float day_k = mud_day_k(g_time_of_day);
	v_tone = value * mix(1.0, wet_value, clamp(g_wetness, 0.0, 1.0)) * mix(night_value, 1.0, day_k) * mix(1.0, dry_soil, UV2.x * INSTANCE_CUSTOM.x * day_k * (1.0 - g_wetness));
	VERTEX += TANGENT * UV.x * max(blade_px * dist - 0.0022, 0.0);
	VERTEX.y = fold ? mix(VERTEX.y, min(VERTEX.y, 0.0) - 0.01, gone) : VERTEX.y - sink * gone;
	if (gone >= 1.0 || au_in_pit(org.xz, 0.3)) {
		VERTEX = vec3(0.0);                                     // all corners in one point: nothing is drawn (never 0/0: what a card does with that is its own affair)
	}
}

void fragment() {
	vec3 c = COLOR.rgb * COLOR.rgb;
	vec3 n = abs(normalize(v_face));
	vec2 at = (n.y > max(n.x, n.z) ? v_local.xz : (n.x > n.z ? v_local.zy : v_local.xy)) / grain_tile;
	float g = dot(texture(grain_tex, at).rgb, vec3(0.299, 0.587, 0.114)) / grain_mean;
	c *= mix(1.0, clamp(g, 0.35, 1.9), UV.y);
	vec2 bump = (texture(grain_normal, at).xy * 2.0 - 1.0) * UV.y;
	vec3 right = normalize(cross(NORMAL, vec3(0.21, 0.13, 0.97)));
	NORMAL = normalize(NORMAL + (right * bump.x + cross(NORMAL, right) * bump.y) * 0.9);
	float wet = clamp(g_wetness, 0.0, 1.0);
	ALBEDO = c * v_tone * mix(0.45, 1.0, COLOR.a);
	vec2 sky_ao = sky_share_ao(v_sky, COLOR.a, 0.35);
	AO = sky_ao.x;
	AO_LIGHT_AFFECT = sky_ao.y;
	ROUGHNESS = mix(0.92, mix(0.6, 0.5, UV.y), wet);
	SPECULAR = mix(0.3, 0.4, wet);
}
