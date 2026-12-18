// water: dark, reflective, slightly rippled (art-direction.md 2, architecture.md 11). Opaque.
// pool_black = 1 gives the Dream's black pool: no ripples, mirror-flat, pure black body.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "res://shaders/inc/noise.gdshaderinc"

group_uniforms body;
uniform vec3 deep_color : source_color = vec3(0.0030, 0.0037, 0.0046);   // near black with a cold lean
uniform vec3 shallow_tint : source_color = vec3(0.0220, 0.0260, 0.0290); // seen at grazing angles
uniform float pool_black : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sheen_color : source_color = vec3(0.16, 0.19, 0.22); // stand-in for the sky seen at grazing angles (fog blue)
uniform float sheen_amount : hint_range(0.0, 1.0) = 0.22;
uniform float roughness_base : hint_range(0.0, 0.5) = 0.07;
group_uniforms;
group_uniforms ripples;
uniform float ripple_strength : hint_range(0.0, 2.0) = 0.45;
uniform float ripple_scale = 1.6;      // ripples per metre
uniform vec2 flow = vec2(0.05, 0.02);  // metres per second, drift direction
uniform float ripple_speed = 0.35;
group_uniforms;

varying vec3 v_world_pos;
varying vec3 v_world_n;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

float ripple_h(vec2 p) {
	float t = TIME * ripple_speed;
	float a = nz_fbm2(p * ripple_scale + flow * TIME + vec2(t, 0.0));
	float b = nz_fbm2(p * ripple_scale * 1.9 - flow * TIME * 1.3 + vec2(0.0, -t * 1.2) + 17.0);
	return a + b * 0.6;
}

void fragment() {
	vec2 p = v_world_pos.xz;
	float e = 0.06;
	float h0 = ripple_h(p);
	float hx = ripple_h(p + vec2(e, 0.0));
	float hz = ripple_h(p + vec2(0.0, e));
	float k = ripple_strength * (1.0 - pool_black) * 0.9;
	vec3 n_world = normalize(vec3(-(hx - h0) / e * k, 1.0, -(hz - h0) / e * k));
	n_world = normalize(mix(n_world, vec3(0.0, 1.0, 0.0), 0.0) + (v_world_n - vec3(0.0, 1.0, 0.0)));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	float ndv = clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	float graze = pow(1.0 - ndv, 3.0);
	vec3 body = mix(deep_color, shallow_tint, graze * 0.8);
	ALBEDO = mix(body, vec3(0.0), pool_black);
	ROUGHNESS = mix(roughness_base, 0.01, pool_black);
	SPECULAR = 1.0;
	METALLIC = 0.0;
	AO = 1.0;
	// a faint sheen at grazing angles, broken up by the ripples, so the surface reads even without a reflection probe
	float rip = clamp(0.35 + (h0 - 0.8) * 1.6, 0.0, 1.4);
	EMISSION = sheen_color * sheen_amount * (1.0 - pool_black * 0.85) * pow(1.0 - ndv, 2.0) * rip;
}
