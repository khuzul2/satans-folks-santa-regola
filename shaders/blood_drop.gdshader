// blood_drop: one liquid droplet of a BloodFx particle burst. A quad that faces the camera and stretches along the particle's
// velocity axis (the process material aligns Y to the velocity): fast and young = a streak, slow and old = a round bead.
// A bead is a solid dark wine-red body (#5A0A0E) with a soft edge and a small specular highlight from real lights (lantern,
// torch, sun): lit, never emissive, so in the dark yard a droplet only shows where a light touches it. No inner outline.
// Sizes come from a hash of the particle index: many tiny, few medium, very few large.
// INSTANCE_CUSTOM.y is the particle's life phase 0..1.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

uniform vec3 body_color : source_color = vec3(0.26, 0.03, 0.042);
uniform float streak : hint_range(0.0, 12.0) = 3.0;       // extra length at birth, in widths
uniform float speed_decay : hint_range(0.1, 4.0) = 0.45;  // how fast the streak shortens as the droplet slows
uniform float size_skew : hint_range(1.0, 8.0) = 5.0;     // higher = more tiny ones
uniform float dark : hint_range(0.0, 1.0) = 0.0;          // reduced gore: darker, less glint
uniform float glint : hint_range(0.0, 1.0) = 0.35;
// exact cuts: dark red through and through. Against the pale sky the glint, the mirrored sky and the sky showing through a
// soft or fading drop made them white and grey, so these have no sheen, a hard edge, and shrink away instead of fading.
uniform bool matte = false;
uniform vec3 matte_color : source_color = vec3(0.21, 0.002, 0.016);

varying float v_phase;
varying vec3 v_side;
varying vec3 v_axis;
varying vec3 v_face;

void vertex() {
	v_phase = INSTANCE_CUSTOM.y;
	vec3 center = MODEL_MATRIX[3].xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	float h = fract(sin(float(INSTANCE_ID) * 12.9898 + 4.1414) * 43758.5453);
	sc *= mix(0.1, 1.0, pow(h, size_skew));
	if (matte) {
		sc *= 1.0 - smoothstep(0.72, 1.0, v_phase);
	}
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
	float tail = p.y < 0.0 ? 1.0 + p.y * 0.3 : 1.0;
	float d = length(vec2(p.x / max(tail, 0.3), p.y));
	float a = 1.0 - smoothstep(0.7, 1.0, d);
	if (!matte) {
		a *= 1.0 - smoothstep(0.72, 1.0, v_phase);
	}
	// thinner at the edge of the bead, deeper in the body: a droplet, not an eye
	ALBEDO = body_color * mix(1.0, 0.7, smoothstep(0.4, 1.0, d)) * mix(1.0, 0.55, dark);
	ALPHA = clamp(a * 0.92, 0.0, 1.0);
	if (matte) {
		ALBEDO = matte_color * mix(1.0, 0.55, dark);
		ALPHA = smoothstep(0.35, 0.55, a);
	}
	ROUGHNESS = matte ? 1.0 : 0.1;
	METALLIC = 0.0;
	SPECULAR = matte ? 0.0 : glint * mix(1.0, 0.35, dark);
	float nz = sqrt(max(1.0 - min(d * d, 0.95) * 0.8, 0.05));
	NORMAL = normalize(v_side * p.x * 0.8 + v_axis * p.y * 0.8 + v_face * nz);
}
