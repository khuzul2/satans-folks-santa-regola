shader_type spatial;
render_mode cull_disabled;
// Ferns of the vegetation field (PM1-R3-F): arching fronds from GrassMeshBuilder.build_fern, the leaflets cut procedurally
// (alpha scissor), dark muted green, a gentle sway from g_wind, light through the frond from behind and from the lantern.
// Applied by GrassField to the fern MultiMeshes, so the vegetation recipe is untouched.

global uniform vec3 g_wind;
global uniform float g_wetness;
#include "res://shaders/inc/leaf_green.gdshaderinc"
uniform float green_amount : hint_range(0.0, 1.0) = 1.0;

uniform vec3 col_base : source_color = vec3(0.070, 0.110, 0.045);
uniform vec3 col_tip : source_color = vec3(0.190, 0.250, 0.085);
uniform vec3 col_dry : source_color = vec3(0.330, 0.270, 0.120);
uniform float translucency : hint_range(0.0, 3.0) = 0.9;
uniform float leaflets = 17.0;
uniform float mesh_height = 0.5;

varying float v_tone;
varying float v_dry;

#include "res://shaders/inc/autumn.gdshaderinc"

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
	v_dry = step(0.93, fract(COLOR.g * 7.3 + dot(org, vec2(0.37, 0.19))));
	// LORE-5: a stubble field was mown: no plant stands in it
	if (au_field(MODEL_MATRIX[3].xz).x > 0.4) {
		VERTEX *= 0.0;
	}
}

void fragment() {
	float along = clamp(UV.y, 0.0, 1.0);
	float x = abs(UV.x);
	float env = 1.0 - pow(along, 1.8);
	// leaflets sweep forward along the rachis; between them the frond is open
	float bandf = fract(along * leaflets - x * 2.2);
	float leaf = step(bandf, 0.55 * (1.0 - 0.7 * x / max(env, 0.01))) * step(x, env);
	float rachis = step(x, 0.05 * (1.0 - 0.6 * along) + 0.015);
	float a = max(leaf * step(0.12, along + 0.1 * (1.0 - x)), rachis);
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec3 c = mix(col_base, col_tip, smoothstep(0.0, 1.0, along) * (0.6 + 0.4 * v_tone));
	c = leaf_green(c, green_amount);
	c = mix(c, col_dry, v_dry * smoothstep(0.3, 0.9, along) * 0.8);
	c *= 0.75 + 0.45 * v_tone;
	c = mix(c, leaf_green(col_base * 0.8, green_amount), rachis * 0.7);
	c *= mix(1.0, 0.6, clamp(g_wetness, 0.0, 1.0));
	ALBEDO = c;
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
	AO = mix(0.4, 1.0, smoothstep(0.0, 0.5, along));
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float diff = max(ndl, 0.0) * 0.6 + 0.4 * abs(ndl);
	float through = pow(clamp(dot(LIGHT, -VIEW), 0.0, 1.0), 2.0) * translucency;
	DIFFUSE_LIGHT += (diff + through) * ATTENUATION * LIGHT_COLOR / PI;
}
