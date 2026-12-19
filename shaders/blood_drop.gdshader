// blood_drop: one liquid droplet of a BloodFx particle burst. A quad that faces the camera and stretches along the particle's
// velocity axis (the process material aligns Y to the velocity): fast and young = a streak, slow and old = a round bead.
// Soft round alpha falloff, a darker maroon core inside a redder rim, and a wet specular glint from real lights (lantern,
// torch, sun): lit, never emissive, so in the dark yard a droplet only shows where a light touches it.
// INSTANCE_CUSTOM.y is the particle's life phase 0..1.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

uniform vec3 core_color : source_color = vec3(0.13, 0.0, 0.006);
uniform vec3 rim_color : source_color = vec3(0.36, 0.01, 0.016);
uniform float streak : hint_range(0.0, 8.0) = 3.0;       // extra length at birth, in widths
uniform float speed_decay : hint_range(0.1, 4.0) = 0.45;  // how fast the streak shortens as the droplet slows
uniform float dark : hint_range(0.0, 1.0) = 0.0;         // reduced gore: darker, less glint
uniform float glint : hint_range(0.0, 1.0) = 0.6;

varying float v_phase;
varying vec3 v_side;
varying vec3 v_axis;
varying vec3 v_face;

void vertex() {
	v_phase = INSTANCE_CUSTOM.y;
	vec3 center = MODEL_MATRIX[3].xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - center);
	vec3 side = cross(axis, to_cam);
	if (dot(side, side) < 0.0001) {
		side = cross(axis, vec3(1.0, 0.0, 0.0));
	}
	side = normalize(side);
	vec3 face = cross(side, axis);
	float len = 1.0 + streak * exp(-v_phase * speed_decay * 3.0);
	mat4 m = mat4(vec4(side * sc, 0.0), vec4(axis * sc * len, 0.0), vec4(face * sc, 0.0), vec4(center, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_side = (VIEW_MATRIX * vec4(side, 0.0)).xyz;
	v_axis = (VIEW_MATRIX * vec4(axis, 0.0)).xyz;
	v_face = (VIEW_MATRIX * vec4(face, 0.0)).xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// a teardrop: the head (front, +y) is round, the tail thins out
	float tail = p.y < 0.0 ? 1.0 + p.y * 0.35 : 1.0;
	float d = length(vec2(p.x / max(tail, 0.3), p.y));
	float a = 1.0 - smoothstep(0.35, 1.0, d);
	a *= 1.0 - smoothstep(0.72, 1.0, v_phase);
	float core = 1.0 - smoothstep(0.0, 0.85, d);
	vec3 col = mix(rim_color, core_color, core);
	ALBEDO = col * mix(1.0, 0.55, dark);
	ALPHA = clamp(a * 0.95, 0.0, 1.0);
	ROUGHNESS = 0.07;
	METALLIC = 0.0;
	SPECULAR = glint * mix(1.0, 0.35, dark);
	// a rounded surface: the normal leans out from the middle, so the light finds a small bright glint on one side
	float nz = sqrt(max(1.0 - min(d * d, 0.95) * 0.8, 0.05));
	vec3 n = v_side * p.x * 0.8 + v_axis * p.y * 0.8 + v_face * nz;
	NORMAL = normalize(n);
}
