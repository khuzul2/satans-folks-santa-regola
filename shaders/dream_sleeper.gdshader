// A sleeper of the drowned village (DreamSleeper): the villager's own textures, with the eyes shut. The forge puts the
// eyeballs in one disc of every atlas (tools/forge/people/strips.py, EYE); painted over with the skin beside them,
// their bulge is the closed lid. A little paler and colder than by day, hair cut out by alpha.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec4 cloth_a : source_color = vec4(1.0);
uniform vec4 cloth_b : source_color = vec4(1.0);
uniform vec3 lid_color : source_color = vec3(0.45, 0.3, 0.24);
uniform float saturation = 0.75;

const vec2 EYE_UV = vec2(0.935, 0.055);
const float EYE_R = 0.047;
const float EYE_ANGLE = 1.6;     // radians of the ball at the disc's rim

void fragment() {
	vec4 texel = texture(albedo_tex, UV);
	ALPHA = clamp(texel.a * (1.0 + 0.3 * max(textureQueryLod(albedo_tex, UV).x, 0.0)), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 albedo = texel.rgb * mix(vec3(1.0), cloth_a.rgb, COLOR.r) * mix(vec3(1.0), cloth_b.rgb, COLOR.g);
	float rough = texture(roughness_tex, UV).r;
	vec2 e = (UV - EYE_UV) / EYE_R * EYE_ANGLE;
	float eye = 1.0 - step(EYE_ANGLE * 1.02, length(e));
	if (eye > 0.5) {
		float up = -e.y;
		float seam = -0.16 + 0.22 * e.x * e.x;
		// the upper lid catches the light above the seam, the lashes lie dark along it
		albedo = lid_color * (0.86 + 0.14 * smoothstep(seam, seam + 0.5, up));
		albedo *= 1.0 - 0.75 * (1.0 - smoothstep(0.03, 0.11, abs(up - seam))) * (1.0 - smoothstep(0.55, 0.8, abs(e.x)));
		albedo *= 1.0 - 0.3 * smoothstep(0.55, 1.1, length(e));      // the socket round it
		rough = 0.65;
	}
	ALBEDO = mix(vec3(dot(albedo, vec3(0.2126, 0.7152, 0.0722))), albedo, saturation);
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	NORMAL_MAP = eye > 0.5 ? vec3(0.5, 0.5, 1.0) : texture(normal_tex, UV).rgb;
	AO = texture(ao_tex, UV).r;
	AO_LIGHT_AFFECT = 0.5;
}
