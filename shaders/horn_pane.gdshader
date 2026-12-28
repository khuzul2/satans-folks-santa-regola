// horn_pane: the horn sheets of a lantern (tools/forge/lantern). Horn scatters: the flame behind it is a soft bright spot that wanders over the sheet as the
// eye moves, round it the even glow of the inside, darker where the horn is thick, brown or sooted. Below the flame stands the candle, a dim shape.
// The flame does not light the sheet as a surface (it is 7 cm from it); by day and when the light is out it is a dull brown sheet like any other.
shader_type spatial;
render_mode cull_back;

#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D light_tex : hint_default_white, filter_linear_mipmap_anisotropic;   // r: light let through, g: roughness, b: 1 where the cap is cut open
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 emission_color : source_color = vec3(1.0, 0.55, 0.16);
uniform float emission_energy : hint_range(0.0, 16.0) = 1.0;
uniform vec3 thick_color : source_color = vec3(1.0, 0.36, 0.07);      // what little comes through thick or dirty horn
uniform vec3 flame_at = vec3(0.0, -0.1244, 0.0);                      // model metres; the game leans it with the swing of the lantern
uniform float flame_half = 0.013;                                     // half the height of the flame
uniform float spot = 1.9;                                             // the flame's own spot beside the glow of the inside
uniform float even = 0.62;

varying vec3 v_at;
varying vec3 v_eye;

void vertex() {
	v_at = VERTEX;
	float back = 0.0;                                                  // held things are drawn by a camera set back from the eye: the flame is seen from there
	if (vm_params.x > 0.0) {
		back = vm_params.y * max(1.0 / (max(abs(PROJECTION_MATRIX[1][1]), 0.0001) * tan(radians(clamp(vm_params.x, 10.0, 120.0) * 0.5))) - 1.0, 0.0);
	}
	v_eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, back, 1.0)).xyz;
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}

void fragment() {
	vec3 lets = texture(light_tex, UV).rgb;
	ALBEDO = texture(albedo_tex, UV).rgb * tint.rgb;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = lets.g;
	SPECULAR = 0.3;
	vec3 way = normalize(v_at - v_eye);
	vec3 to = flame_at - v_at;
	vec3 miss = way * max(dot(to, way), 0.0) - to;                     // from the flame to where the sight line passes it
	float side2 = dot(miss.xz, miss.xz);
	float up = max(abs(miss.y) - flame_half, 0.0);
	float blur = mix(0.030, 0.013, lets.r);
	float core = exp(-(side2 + up * up) / (blur * blur));
	float far2 = dot(to, to);
	float inside = 0.0045 / (far2 + 0.0002);                           // the light that falls on the sheet: 1 beside the flame
	float candle = smoothstep(0.026, 0.012, sqrt(side2)) * smoothstep(-0.018, -0.032, miss.y);
	float light = lets.r * (even * inside * (1.0 - 0.45 * candle) + spot * core);
	light = mix(light, 0.85, step(0.5, lets.b));
	EMISSION = mix(thick_color, emission_color, clamp(light * 1.25, 0.0, 1.0)) * light * emission_energy;
}
