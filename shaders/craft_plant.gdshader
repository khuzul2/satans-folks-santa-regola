// craft_plant: the herbs that can be cut and the mandrake (tools/forge/craft/herbs.py): leaves, dry umbels and stems from one drawn sheet with its relief.
// It sits beside weed.gdshader's plants: the same leaf green by day, the same wind and light through the leaf, but its own colours stay where it is dry,
// and a wet leaf shines. Vertex colour: r tone, g its own number, b how open to the sky it stands, a how far the wind moves it.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
#include "res://shaders/inc/leaf_green.gdshaderinc"
#include "res://shaders/inc/sky_share.gdshaderinc"

global uniform vec3 g_wind;
global uniform float g_wetness;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float value : hint_range(0.0, 3.0) = 0.62;            // the sheet's light and dark in the world's light
uniform float saturation : hint_range(0.0, 1.5) = 0.72;
uniform float green_amount : hint_range(0.0, 1.0) = 0.75;      // how much a green leaf takes the day's leaf green
uniform float translucency : hint_range(0.0, 3.0) = 0.8;
uniform float wet : hint_range(0.0, 1.0) = 0.15;               // its own dew, beside the weather's
uniform float normal_depth : hint_range(0.0, 2.0) = 1.0;
uniform float cut_at : hint_range(0.0, 1.0) = 0.42;

varying vec4 v_leaf;
varying float v_sky;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ws = length(g_wind.xz);
	vec2 wdir = ws > 0.001 ? g_wind.xz / ws : vec2(1.0, 0.0);
	vec2 org = MODEL_MATRIX[3].xz;
	float gust = 0.5 + 0.5 * sin(dot(org, wdir) * 0.16 - TIME * (0.9 + 1.4 * ws));
	float flutter = sin(TIME * (3.0 + 3.0 * ws) + dot(org, vec2(1.7, 2.3)) + COLOR.g * 9.0);
	if (vm_params.x <= 0.0) {
		w.xz += wdir * (gust * 0.8 + 0.2 * flutter) * (0.012 + 0.08 * clamp(ws, 0.0, 1.4)) * COLOR.a;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	}
	v_leaf = COLOR;
	v_sky = sky_share(w, vec3(0.0, 1.0, 0.0));
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}

void fragment() {
	vec4 t = texture(leaf_tex, UV);
	ALPHA = clamp(t.a * (1.0 + max(textureQueryLod(leaf_tex, UV).y, 0.0) * 0.22), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = cut_at;
	float dry = smoothstep(0.95, 1.30, t.r / max(t.g, 0.001));
	vec3 c = mix(vec3(dot(t.rgb, vec3(0.299, 0.587, 0.114))), t.rgb, saturation) * value;
	c = leaf_green(c, green_amount * (1.0 - dry));
	c *= 0.45 + 1.1 * v_leaf.r;
	c *= mix(0.40, 1.0, v_leaf.b);
	float water = clamp(max(wet, g_wetness), 0.0, 1.0);
	c *= mix(1.0, 0.66, water);
	ALBEDO = c;
	NORMAL_MAP = texture(normal_tex, UV).xyz;
	NORMAL_MAP_DEPTH = normal_depth;
	ROUGHNESS = mix(0.82, 0.42, water);
	SPECULAR = mix(0.18, 0.42, water);
	AO = v_sky * mix(0.55, 1.0, v_leaf.b);
	AO_LIGHT_AFFECT = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float diff = max(ndl, 0.0) * 0.6 + 0.4 * abs(ndl);
	float through = pow(clamp(dot(LIGHT, -VIEW), 0.0, 1.0), 2.0) * translucency;
	DIFFUSE_LIGHT += (diff + through) * ATTENUATION * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float a = max(ROUGHNESS * ROUGHNESS, 0.02);
	float nh = max(dot(NORMAL, h), 0.0);
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float f = 0.04 + 0.96 * pow(1.0 - max(dot(LIGHT, h), 0.0), 5.0);
	SPECULAR_LIGHT += min(a * a / (PI * d * d), 8.0) * f * max(ndl, 0.0) * ATTENUATION * LIGHT_COLOR;
}
