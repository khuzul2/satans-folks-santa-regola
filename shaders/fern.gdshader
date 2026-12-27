shader_type spatial;
render_mode cull_disabled;
// Ferns of the vegetation field (PM1-L5): the kit's own albedo, desaturated and darkened to sit with the grass, a
// gentle sway from g_wind, light through the leaf from behind and from the lantern. Applied by GrassField to the
// fern MultiMeshes, so the vegetation recipe is untouched.

global uniform vec3 g_wind;
global uniform float g_wetness;
#include "res://shaders/inc/leaf_green.gdshaderinc"
uniform float green_amount : hint_range(0.0, 1.0) = 1.0;

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float saturation : hint_range(0.0, 1.0) = 0.55;
uniform float value_gain : hint_range(0.0, 1.5) = 0.78;
uniform float translucency : hint_range(0.0, 3.0) = 1.0;
uniform float mesh_height = 1.0;

#include "res://shaders/inc/autumn.gdshaderinc"

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ws = length(g_wind.xz);
	vec2 wdir = ws > 0.001 ? g_wind.xz / ws : vec2(1.0, 0.0);
	float k = clamp(VERTEX.y / max(mesh_height, 0.01), 0.0, 1.0);
	k *= k;
	float travel = dot(MODEL_MATRIX[3].xz, wdir);
	float gust = 0.5 + 0.5 * sin(travel * 0.16 - TIME * (0.9 + 1.4 * ws));
	float flutter = sin(TIME * (3.0 + 3.0 * ws) + dot(MODEL_MATRIX[3].xz, vec2(1.7, 2.3)) + VERTEX.x * 3.0);
	w.xz += wdir * (gust * 0.8 + 0.2 * flutter) * (0.02 + 0.16 * clamp(ws, 0.0, 1.4)) * k;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	// LORE-5: a stubble field was mown: no plant stands in it
	if (au_field(MODEL_MATRIX[3].xz).x > 0.4) {
		VERTEX *= 0.0;
	}
}

void fragment() {
	vec4 t = texture(albedo_tex, UV) * tint;
	float l = dot(t.rgb, vec3(0.299, 0.587, 0.114));
	vec3 c = mix(vec3(l), t.rgb, saturation) * value_gain;
	// leaves only: the pink, white and violet petals of the kit's flowers are not green-led
	float leafy = smoothstep(0.0, 0.08, (t.g - max(t.r * 0.9, t.b)) / max(t.g, 0.001));
	c = leaf_green(c, green_amount * leafy);
	c *= mix(1.0, 0.65, clamp(g_wetness, 0.0, 1.0));
	ALBEDO = c;
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float diff = max(ndl, 0.0) * 0.6 + 0.4 * abs(ndl);
	float through = pow(clamp(dot(LIGHT, -VIEW), 0.0, 1.0), 2.0) * translucency;
	DIFFUSE_LIGHT += (diff + through) * ATTENUATION * LIGHT_COLOR / PI;
}
