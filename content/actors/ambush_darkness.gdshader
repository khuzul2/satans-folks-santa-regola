shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, blend_mix, skip_vertex_transform;
// The deeper darkness of Red Eyes in the Night (P3-B): a full-screen veil that blackens everything farther from the camera than
// `inner_m` .. `outer_m`, the sky included. Bright pixels (the eyes, the flame of a lamp) are spared: they are the points in the dark.

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;
uniform float inner_m = 70.0;
uniform float outer_m = 130.0;
uniform float max_alpha = 0.985;
uniform float sky_horizon_m = 1500.0;   // the sky counts as this far at the horizon...
uniform float sky_zenith_m = 500.0;      // ...and this far overhead: the dark takes the horizon first and climbs
uniform float mist_lift = 0.0;           // 0..1: the ambush mist closing in thins the veil, so the mist shows through it
uniform float glow_lo = 1.2;
uniform float glow_hi = 2.6;
// LOOK-8: the reveal's shaft of light shows through the veil: view rays passing near the line reveal_top..reveal_bottom (world) are spared.
uniform vec3 reveal_top = vec3(0.0);
uniform vec3 reveal_bottom = vec3(0.0);
uniform float reveal_r0 = 1.0;
uniform float reveal_r1 = 3.0;
uniform float reveal_k = 0.0;
uniform float reveal_back_k = 1.0;    // how much of the hole is left on surfaces well behind the figure (walls, sky): the dark stays dark there

// Closest distance between the segments p0..p1 and q0..q1.
float segment_distance(vec3 p0, vec3 p1, vec3 q0, vec3 q1) {
	vec3 u = p1 - p0;
	vec3 v = q1 - q0;
	vec3 w = p0 - q0;
	float a = dot(u, u);
	float b = dot(u, v);
	float c = dot(v, v);
	float d = dot(u, w);
	float e = dot(v, w);
	float den = a * c - b * b;
	float s = den > 0.00001 ? clamp((b * e - c * d) / den, 0.0, 1.0) : 0.0;
	float t = clamp((b * s + e) / max(c, 0.00001), 0.0, 1.0);
	s = clamp((b * t - d) / max(a, 0.00001), 0.0, 1.0);
	return length(w + u * s - v * t);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	v.xyz /= v.w;
	float dist = length(v.xyz);
	if (d < 0.000001) {
		vec3 world_dir = normalize((INV_VIEW_MATRIX * vec4(normalize(v.xyz), 0.0)).xyz);
		dist = mix(sky_horizon_m, sky_zenith_m, clamp(world_dir.y * 2.0, 0.0, 1.0));
	}
	float ray_m = d < 0.000001 ? 200.0 : length(v.xyz);
	float dark = smoothstep(inner_m, outer_m, dist);
	if (reveal_k > 0.0) {
		vec3 eye = INV_VIEW_MATRIX[3].xyz;
		vec3 ray = normalize((INV_VIEW_MATRIX * vec4(normalize(v.xyz), 0.0)).xyz);
		float near_m = segment_distance(eye, eye + ray * ray_m, reveal_top, reveal_bottom);
		float stand_m = length(reveal_bottom - eye);
		float back = mix(1.0, reveal_back_k, smoothstep(stand_m + 1.0, stand_m + 5.0, ray_m));
		dark *= 1.0 - reveal_k * back * (1.0 - smoothstep(reveal_r0, reveal_r1, near_m));
	}
	vec3 col = texture(screen_tex, SCREEN_UV).rgb;
	float lum = max(col.r, max(col.g, col.b));
	dark *= 1.0 - smoothstep(glow_lo, glow_hi, lum);
	ALBEDO = vec3(0.0);
	ALPHA = dark * max_alpha * (1.0 - mist_lift);
}
