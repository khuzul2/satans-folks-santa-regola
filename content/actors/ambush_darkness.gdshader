shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, blend_mix, skip_vertex_transform;
// The deeper darkness of Red Eyes in the Night (P3-B): a full-screen veil that blackens everything farther from the camera than
// `inner_m` .. `outer_m`, the sky included. Bright pixels (the eyes, the flame of a lamp) are spared: they are the points in the dark.

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;
uniform float inner_m = 70.0;
uniform float outer_m = 130.0;
uniform float max_alpha = 0.985;
uniform float glow_lo = 1.2;
uniform float glow_hi = 2.6;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	v.xyz /= v.w;
	float dist = length(v.xyz);
	float dark = smoothstep(inner_m, outer_m, dist);
	vec3 col = texture(screen_tex, SCREEN_UV).rgb;
	float lum = max(col.r, max(col.g, col.b));
	dark *= 1.0 - smoothstep(glow_lo, glow_hi, lum);
	ALBEDO = vec3(0.0);
	ALPHA = dark * max_alpha;
}
