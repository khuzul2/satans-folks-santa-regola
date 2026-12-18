// Dream glow card: a soft amber smudge on a billboard, additive, for candles seen far off in the smoke.
// Per instance: custom.x = phase, custom.y = brightness, custom.z = size jitter (MultiMesh custom data).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.55, 0.2);
uniform float intensity = 2.0;

varying float v_phase;
varying float v_bright;

void vertex() {
	v_phase = INSTANCE_CUSTOM.x;
	v_bright = INSTANCE_CUSTOM.y;
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r2 = dot(c, c);
	float core = exp(-r2 * 14.0);
	float halo = exp(-r2 * 3.2) * 0.35;
	float flick = 0.78 + 0.22 * sin(TIME * (2.0 + v_phase * 2.5) + v_phase * 40.0) * sin(TIME * 0.9 + v_phase * 7.0);
	ALBEDO = color * (core + halo) * intensity * v_bright * flick * (1.0 - smoothstep(0.55, 1.0, r2));
}
