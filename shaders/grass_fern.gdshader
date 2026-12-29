shader_type spatial;
render_mode cull_disabled;
// Ferns of the vegetation field (PM1-R3-F): the clumps of tools/forge/fern_source.py, fronds cut out of their picture (alpha scissor)
// that gives light and dark only, dark muted green, a gentle sway from g_wind, light through the frond from behind and from the lantern.
// Applied by GrassField to the fern MultiMeshes, so the vegetation recipe is untouched.

global uniform vec3 g_wind;
global uniform float g_wetness;
#include "res://shaders/inc/leaf_green.gdshaderinc"
uniform float green_amount : hint_range(0.0, 1.0) = 1.0;

uniform vec3 col_base : source_color = vec3(0.070, 0.110, 0.045);
uniform vec3 col_tip : source_color = vec3(0.190, 0.250, 0.085);
uniform vec3 col_dry : source_color = vec3(0.330, 0.270, 0.120);
uniform float translucency : hint_range(0.0, 3.0) = 0.9;
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float mesh_height = 0.5;

varying float v_tone;
varying float v_dry;
varying float v_out;
varying float v_sky;

#include "res://shaders/inc/autumn.gdshaderinc"
#include "res://shaders/inc/sky_share.gdshaderinc"

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ws = length(g_wind.xz);
	vec2 wdir = ws > 0.001 ? g_wind.xz / ws : vec2(1.0, 0.0);
	float k = clamp(VERTEX.y / max(mesh_height, 0.01), 0.0, 1.0);
	k *= k;
	vec2 org = MODEL_MATRIX[3].xz;
	float travel = dot(org, wdir);
	float gust = 0.5 + 0.5 * sin(travel * 0.16 - TIME * (0.9 + 1.4 * ws));
	float flutter = sin(TIME * (3.0 + 3.0 * ws) + dot(org, vec2(1.7, 2.3)) + COLOR.g * 9.0);
	w.xz += wdir * (gust * 0.8 + 0.2 * flutter) * (0.012 + 0.07 * clamp(ws, 0.0, 1.4)) * k;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	v_tone = COLOR.r;
	v_out = COLOR.b;
	v_sky = sky_share(w, vec3(0.0, 1.0, 0.0));
	v_dry = step(0.93, fract(COLOR.g * 7.3 + dot(org, vec2(0.37, 0.19))));
	// LORE-5: a stubble field was mown: no plant stands in it
	if (au_field(MODEL_MATRIX[3].xz).x > 0.4) {
		VERTEX *= 0.0;
	}
}

void fragment() {
	vec4 t = texture(leaf_tex, UV);
	ALPHA = clamp(t.a * (1.0 + max(textureQueryLod(leaf_tex, UV).y, 0.0) * 0.12), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	float grey = dot(t.rgb, vec3(0.299, 0.587, 0.114));
	vec3 c = mix(col_base, col_tip, clamp(grey * 3.0, 0.0, 1.0)) * mix(0.55, 1.25, clamp(grey * 2.7, 0.0, 1.0));
	c = leaf_green(c, green_amount);
	c = mix(c, col_dry * (0.4 + 2.0 * grey), v_dry * 0.8);
	c *= mix(0.3, 1.0, smoothstep(0.45, 0.95, t.a)); // the gaps between leaflets close in the smaller mips: they stay as dark lines
	c *= 0.75 + 0.45 * v_tone;
	c *= mix(1.0, 0.6, clamp(g_wetness, 0.0, 1.0));
	ALBEDO = c;
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
	vec2 sky_ao = sky_share_ao(v_sky, mix(0.45, 1.0, smoothstep(0.0, 0.5, v_out)), 0.0);
	AO = sky_ao.x;
	AO_LIGHT_AFFECT = sky_ao.y;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float diff = max(ndl, 0.0) * 0.6 + 0.4 * abs(ndl);
	float through = pow(clamp(dot(LIGHT, -VIEW), 0.0, 1.0), 2.0) * translucency;
	DIFFUSE_LIGHT += (diff + through) * ATTENUATION * LIGHT_COLOR / PI;
}
