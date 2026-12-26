// Dream halo: the soft warm air round a candle's flame, an additive billboard. MultiMesh custom data (DreamCandles):
// x = phase, y = 1 burning .. 0 out. It also gives the mirror its candle trails. Dream only.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.5, 0.2);
uniform float intensity = 0.22;

varying float v_phase;
varying float v_lit;

void vertex() {
	v_phase = INSTANCE_CUSTOM.x;
	v_lit = INSTANCE_CUSTOM.y;
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	// bright heart, quick fall, a wide faint skirt
	float glow = r < 0.15 ? mix(1.0, 0.45, r / 0.15) : (r < 0.45 ? mix(0.45, 0.1, (r - 0.15) / 0.3) : mix(0.1, 0.0, clamp((r - 0.45) / 0.55, 0.0, 1.0)));
	float flick = 0.88 + 0.12 * sin(TIME * (2.0 + v_phase * 2.5) + v_phase * 40.0) * sin(TIME * 0.9 + v_phase * 7.0);
	ALBEDO = color * glow * intensity * flick * v_lit;
}
