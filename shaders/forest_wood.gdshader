shader_type spatial;
render_mode diffuse_burley;
// Dead and living wood on the forest floor: the scanned trunks, stumps and branches of tools/forge/forest/wood.py and the roots of floor.py.
// Moss grows on what faces the sky and keeps damp, rain blackens the wood and makes it shine. COLOR is white on the scans; on the roots rgb
// is the square root of a tone and a how open the place is to the sky. With `reach` above 0 the piece sinks into the ground at that distance.

global uniform float g_wetness;
global uniform float g_time_of_day;
#include "res://shaders/inc/day_k.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 tile = vec2(1.0);                                 // the sheet's size in the mesh's own coordinates
uniform vec3 tint : source_color = vec3(1.0);
uniform float value : hint_range(0.0, 3.0) = 1.0;
uniform float night_value : hint_range(0.0, 1.0) = 0.7;
uniform float wet_value : hint_range(0.0, 1.0) = 0.42;
uniform float relief : hint_range(0.0, 2.0) = 1.0;
uniform float moss : hint_range(0.0, 1.0) = 0.6;
uniform float moss_low = 0.5;                                  // metres above its own foot up to which moss grows thickest
uniform vec3 moss_color = vec3(0.040, 0.058, 0.024);           // linear, as the moss of the churchyard and the square (master_world)
uniform float reach = 0.0;
uniform float sink = 0.4;

varying vec3 v_world;
varying vec3 v_up;
varying float v_low;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x), mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x), mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	if (reach > 0.0) {
		float dist = distance(MAIN_CAM_INV_VIEW_MATRIX[3].xyz, org);
		float gone = smoothstep(reach * 0.7, reach, dist + fract(org.x * 3.7 + org.z * 5.3) * reach * 0.12);
		VERTEX.y -= sink * gone;
		if (gone >= 1.0) {
			VERTEX = vec3(0.0 / 0.0);
		}
	}
	v_low = VERTEX.y;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 at = UV / tile;
	vec3 c = texture(albedo_tex, at).rgb * tint * COLOR.rgb * COLOR.rgb;
	float open = texture(ao_tex, at).r * COLOR.a;
	vec3 n = texture(normal_tex, at).xyz;
	float wet = clamp(g_wetness, 0.0, 1.0);
	float day_k = mud_day_k(g_time_of_day);
	float patches = noise3(v_world * 3.1) * 0.6 + noise3(v_world * 11.0) * 0.4;
	float fine = noise3(v_world * 70.0);
	float grown = smoothstep(0.52, 0.72, v_up.y * 0.42 + patches * 0.62 + 0.14 * (1.0 - smoothstep(0.0, moss_low, v_low)) - 0.30 * (1.0 - moss) + (fine - 0.5) * 0.12) * step(0.001, moss);
	c = mix(c * value, moss_color * (0.55 + 1.0 * fine) * (0.7 + 0.6 * patches), grown);
	ALBEDO = c * mix(1.0, mix(wet_value, 0.75, grown), wet) * mix(night_value, 1.0, day_k) * mix(0.5, 1.0, COLOR.a);
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = relief * mix(1.0, 0.35, grown);
	AO = open;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = mix(max(texture(roughness_tex, at).r, 0.7), mix(0.42, 0.85, grown), wet);
	SPECULAR = mix(0.3, 0.45, wet * (1.0 - grown));
}
