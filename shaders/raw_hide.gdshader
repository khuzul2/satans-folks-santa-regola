// raw_hide: the flayed skins in the square (MOOD-8, mat_hide only). What master_world does to such a painted, UV-mapped surface and nothing else,
// with two differences, which would cost every other surface of the world something if they stood there:
//  - under a lamp it takes less of the light and little of its amber: amber drove its red out of the grade's red window into the fire
//    window, orange leather split in two along the edge between them;
//  - it does not pale from Shadow 4 on with the rest of the world: it would turn brown just when most of the hides hang.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#define NZ_LATTICE
#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/woodcut.gdshaderinc"

global uniform float g_wetness;
global uniform float g_time_of_day;

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float value_gain : hint_range(0.0, 3.0) = 0.68;          // the strength of the red, as the owner chose it: a dark blood red
uniform float specular : hint_range(0.0, 1.0) = 0.2;
uniform float roughness_min : hint_range(0.0, 1.0) = 0.24;
uniform float normal_scale : hint_range(0.0, 2.0) = 1.2;
uniform float macro_variation : hint_range(0.0, 1.0) = 0.1;      // no two hides are equally bright
uniform float porosity : hint_range(0.0, 1.0) = 0.3;
uniform float lamp_neutral : hint_range(0.0, 1.0) = 0.85;        // how far a lamp's colour turns neutral on it
uniform float lamp_share : hint_range(0.0, 1.0) = 0.42;          // the share of a lamp's light it takes

varying vec3 v_world_pos;
varying vec3 v_world_n;

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 dx = dFdx(v_world_pos);
	vec3 dy = dFdy(v_world_pos);
	float fade = woodcut_fade(length(VERTEX));
	float ao = texture(ao_tex, UV).r;
	float drift = nz_fbm2(v_world_pos.xz * 0.11 + v_world_pos.y * 0.07) - 0.5;
	vec3 albedo = texture(albedo_tex, UV).rgb * tint.rgb * (1.0 + drift * 2.0 * macro_variation) * value_gain;
	albedo = mix(albedo, ink_color, clamp(ink_crevice * (1.0 - smoothstep(0.2, 0.75, ao)) * fade * 1.6, 0.0, 1.0));
	// rain, as on every other surface
	float day_k = smoothstep(5.2, 7.5, g_time_of_day) * (1.0 - smoothstep(18.0, 20.0, g_time_of_day));    // mud_day_k (inc/road_map.gdshaderinc)
	float wet = clamp(g_wetness * porosity, 0.0, 1.0);
	ALBEDO = albedo * mix(1.0, mix(0.5, 0.75, day_k), wet);
	ROUGHNESS = clamp(max(texture(roughness_tex, UV).r * (1.0 - 0.35 * wet), roughness_min), 0.02, 1.0);
	SPECULAR = specular * (1.0 - mix(0.5, 0.9, day_k) * wet);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale * (1.0 - 0.5 * wet);
	AO = ao;
	AO_LIGHT_AFFECT = 0.6;
	v_hatch = vec4(0.0);
	v_hatch_plain = 0.0;
	if (hatch_strength > 0.001 && fade > 0.01) {
		v_hatch = woodcut_sample(v_world_pos, dx, dy, woodcut_weights(normalize(v_world_n), 4.0),
				woodcut_level(length(VERTEX), PROJECTION_MATRIX[1][1])) * fade;
	}
}

void light() {
	vec3 lamp = LIGHT_IS_DIRECTIONAL ? LIGHT_COLOR : mix(LIGHT_COLOR, vec3(dot(LIGHT_COLOR, LUMA)), lamp_neutral) * lamp_share;
	woodcut_light(NORMAL, LIGHT, VIEW, lamp, ATTENUATION, ALBEDO, ROUGHNESS, 0.0, SPECULAR_AMOUNT, LIGHT_IS_DIRECTIONAL, v_hatch, v_hatch_plain, 1.0,
			DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
