shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
// MOOD-12: the faint shaft of a window's light in dusty air (DayWindow). Faint at both ends and along both edges.
uniform vec4 tint : source_color = vec4(0.84, 0.88, 0.95, 0.035);
// A plane seen edge on draws a sharp bright line: from this cosine (between its normal and the view) down to 0 it fades
// out, and the crossed plane carries the beam. 0: no fade.
uniform float edge_fade : hint_range(0.0, 1.0) = 0.0;
// Where the plane runs into a thing or the floor it fades out over this way (m) instead of drawing its cut on it.
uniform float soft_m : hint_range(0.0, 2.0) = 0.6;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

void fragment() {
	float across = sin(UV.x * PI);
	float along = sin(clamp(UV.y * 0.9 + 0.05, 0.0, 1.0) * PI);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * across * across * along * smoothstep(0.6, 2.4, -VERTEX.z);    // no veil before the eye
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_tex, SCREEN_UV, 0.0).r, 1.0);
	ALPHA *= smoothstep(0.0, soft_m, VERTEX.z - behind.z / behind.w);
	if (edge_fade > 0.0) {
		vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		ALPHA *= smoothstep(0.0, edge_fade, abs(dot(flat_n, normalize(VIEW))));
	}
}
