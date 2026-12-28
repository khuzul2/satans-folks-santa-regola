// The breath seen in the cold air (src/render/cold_breath.gd): one soft, broken puff per instance, facing the camera. It is lit,
// not unshaded: it shows because lamps, fires and the moon shine through it.
// INSTANCE_CUSTOM: seed (0..1), age in seconds, opacity by age, strength.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec3 breath_color : source_color = vec3(0.72, 0.75, 0.78);
uniform float light_base = 0.35;
uniform float light_through = 1.2;
uniform float noise_cells = 3.0;
uniform float noise_drift = 0.6;
uniform float soft_depth_m = 0.12;
uniform float near_from_m = 0.08;
uniform float near_full_m = 0.25;

varying flat vec4 puff;

void vertex() {
	puff = INSTANCE_CUSTOM;
	float radius = length(MODEL_MATRIX[0].xyz);     // the instance's scale: the quad is 2 by 2
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	VERTEX *= radius;
}

float cell(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cell(i), cell(i + vec2(1.0, 0.0)), f.x), mix(cell(i + vec2(0.0, 1.0)), cell(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	float round_off = clamp(1.0 - dot(at, at), 0.0, 1.0);
	vec2 p = at * noise_cells + vec2(puff.x * 71.3, puff.x * 29.7) + vec2(0.3, 1.0) * puff.y * noise_drift;
	float n = value_noise(p) * 0.65 + value_noise(p * 2.3 + vec2(11.7, 5.1)) * 0.35;
	float broken = smoothstep(0.22, 0.78, n);
	float alpha = round_off * round_off * broken * puff.z * puff.w;

	// soft against what stands behind it (reversed z: the depth buffer's value goes straight into the inverse projection)
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	alpha *= clamp(gap / soft_depth_m, 0.0, 1.0);
	alpha *= smoothstep(near_from_m, near_full_m, length(VERTEX));

	ALBEDO = breath_color;
	ALPHA = clamp(alpha, 0.0, 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * (light_base + light_through * pow(max(dot(-LIGHT, VIEW), 0.0), 3.0));
}
