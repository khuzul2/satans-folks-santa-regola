// LORE-5: the little halo round a grave candle's flame: a soft additive disc that always faces the camera. Glow only, no light.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 glow_color : source_color = vec3(1.0, 0.56, 0.22);
uniform float strength = 0.16;
uniform float far_m = 70.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float fall = max(1.0 - r, 0.0);
	float away = 1.0 - smoothstep(far_m * 0.6, far_m, length(VERTEX));
	ALBEDO = glow_color * strength * fall * fall * away;
}
