// craft_earth: earth heaved up round the mandrake of the crossroads, or thrown out when he was dug for (tools/forge/craft/root.py, mound). The mud of the
// valley's ground at two sizes, read from the three sides so that no steep clod drags it; its edge crumbles away to nothing over the ground under it.
// Vertex colour: r how open the place is, g how far in from the edge (0 at it), b how fresh the earth is (dug up: dark and damp).
shader_type spatial;
render_mode cull_back;

#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/sky_share.gdshaderinc"

global uniform float g_wetness;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief_tex : filter_linear_mipmap_anisotropic, repeat_enable;          // r occlusion, g height, b roughness
uniform vec3 tint : source_color = vec3(0.80, 0.75, 0.70);
uniform float value : hint_range(0.0, 2.0) = 0.85;
uniform float tile_m = 0.80;
uniform float fine_m = 0.21;
uniform float relief : hint_range(0.0, 3.0) = 1.3;

varying vec3 v_at;
varying vec3 v_up;
varying vec3 v_own;

void vertex() {
	v_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_own = COLOR.rgb;
}

vec3 leaning(vec3 n, vec3 w, vec2 zy, vec2 xz, vec2 xy, float much) {
	vec2 a = texture(normal_tex, zy).xy * 2.0 - 1.0;
	vec2 b = texture(normal_tex, xz).xy * 2.0 - 1.0;
	vec2 c = texture(normal_tex, xy).xy * 2.0 - 1.0;
	return vec3(0.0, -a.y, a.x) * w.x * much + vec3(b.x, 0.0, b.y) * w.y * much + vec3(c.x, -c.y, 0.0) * w.z * much;
}

void fragment() {
	vec3 n = normalize(v_up);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 p = v_at / tile_m;
	vec3 q = v_at / fine_m + 0.37;
	vec3 big = texture(albedo_tex, p.zy).rgb * w.x + texture(albedo_tex, p.xz).rgb * w.y + texture(albedo_tex, p.xy).rgb * w.z;
	vec3 small = texture(albedo_tex, q.zy).rgb * w.x + texture(albedo_tex, q.xz).rgb * w.y + texture(albedo_tex, q.xy).rgb * w.z;
	vec3 lie = texture(relief_tex, q.zy).rgb * w.x + texture(relief_tex, q.xz).rgb * w.y + texture(relief_tex, q.xy).rgb * w.z;
	ALPHA = clamp(v_own.g * 1.9 + (lie.g - 0.5) * 0.9 + (nz_fbm2(v_at.xz * 70.0) - 0.5) * 0.9, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	float damp = clamp(max(g_wetness, 0.55 * v_own.b), 0.0, 1.0);
	vec3 c = big * tint * value * (0.45 + 1.1 * dot(small, vec3(0.333)) / 0.12 * 0.35);
	c *= mix(0.30, 1.0, v_own.r) * mix(0.45, 1.1, lie.g) * mix(1.0, 0.62, damp);
	ALBEDO = c;
	n = normalize(n + leaning(n, w, q.zy, q.xz, q.xy, 0.75 * relief) + leaning(n, w, p.zy, p.xz, p.xy, 0.5 * relief));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(0.96, 0.62, damp * (0.4 + 0.6 * lie.g));
	SPECULAR = mix(0.12, 0.30, damp);
	AO = sky_share(v_at, vec3(0.0, 1.0, 0.0)) * mix(0.35, 1.0, v_own.r) * mix(0.6, 1.0, lie.r);
	AO_LIGHT_AFFECT = 0.25;
}
