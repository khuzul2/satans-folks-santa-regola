shader_type spatial;
render_mode cull_disabled;
// Washing on a line (tools/forge/props/garden.py): coarse linen that moves in the wind and lets some light through. Vertex colour: r how clean it is,
// g a number of its own, b how far below the line, 0..1.

global uniform vec3 g_wind;
global uniform float g_wetness;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.80, 0.76, 0.68);
uniform float saturation : hint_range(0.0, 1.0) = 0.35;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.8;
uniform float translucency : hint_range(0.0, 2.0) = 0.55;
uniform float swing_m : hint_range(0.0, 0.5) = 0.13;          // how far the lower hem goes in a full wind

varying float v_sky;
#include "res://shaders/inc/sky_share.gdshaderinc"

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 across = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	float blow = clamp(length(g_wind.xz), 0.0, 1.4);
	float push = dot(g_wind.xz, across.xz);                    // the wind that meets its face
	float low = COLOR.b * COLOR.b * 0.6 + COLOR.b * 0.4;
	float t = TIME * (1.1 + 0.9 * blow) + COLOR.g * 40.0;
	float ripple = sin(t * 2.1 - COLOR.b * 5.0 + dot(w.xz, vec2(5.1, 4.3))) * 0.35 + sin(t * 3.7 - COLOR.b * 8.0 + dot(w.xz, vec2(9.0, 11.0))) * 0.13;
	float lift = push * 0.75 + (0.10 + 0.35 * blow) * (sin(t) * 0.45 + 0.25 * sin(t * 0.43 + 1.7) + ripple);
	w += across * lift * swing_m * low;
	w.y += abs(lift) * swing_m * 0.25 * low;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	v_sky = sky_share(w, vec3(0.0, 1.0, 0.0));
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	c = mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, saturation) * tint * 2.0 * COLOR.r;
	c *= mix(1.0, 0.62, clamp(g_wetness, 0.0, 1.0));
	ALBEDO = c;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	ROUGHNESS = 0.95;
	SPECULAR = 0.12;
	BACKLIGHT = c * translucency;
	AO = v_sky;
	AO_LIGHT_AFFECT = 0.0;
}
