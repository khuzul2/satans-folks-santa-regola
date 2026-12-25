shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
// MOOD-12: the faint shaft of a window's light in dusty air (DayWindow). Faint at both ends and along both edges.
uniform vec4 tint : source_color = vec4(0.84, 0.88, 0.95, 0.035);

void fragment() {
	float across = sin(UV.x * PI);
	float along = sin(clamp(UV.y * 0.9 + 0.05, 0.0, 1.0) * PI);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * across * across * along * smoothstep(0.6, 2.4, -VERTEX.z);    // no veil before the eye
}
