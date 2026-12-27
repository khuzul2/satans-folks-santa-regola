// dream_flame: shaders/flame.gdshader with fog_disabled (an additive card must not add the volumetric fog colour over its whole quad). Dream only.
// Put it on a QuadMesh (about 0.3 x 0.5 m for a torch, bigger for a brazier). Pair it with a light of the same colour.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/inc/noise.gdshaderinc"

group_uniforms flame;
uniform vec3 core_color : source_color = vec3(1.0, 0.62, 0.22);
uniform vec3 amber_color : source_color = vec3(0.693, 0.254, 0.042);   // tallow amber #D98A3A
uniform vec3 edge_color : source_color = vec3(0.30, 0.055, 0.012);
uniform float intensity : hint_range(0.0, 8.0) = 2.2;
uniform float flicker_speed : hint_range(0.0, 8.0) = 2.4;
uniform float flicker_amount : hint_range(0.0, 1.0) = 0.35;
uniform float turbulence : hint_range(0.0, 1.5) = 0.55;
uniform float taper : hint_range(0.3, 2.0) = 0.9; // how fast the flame narrows towards the tip
group_uniforms;
instance uniform float flame_phase = 0.0;          // set a random value per flame so neighbours do not pulse together
uniform vec3 player_pos = vec3(0.0, -10000.0, 0.0); // world; flames lean a little toward the player when close
uniform float lean = 0.0;                           // tilt at full strength (0 = upright)
// In a MultiMesh (DreamCandles) the instance's custom data carry x = phase and y = 1 burning .. 0 out. A flame on
// its own (no custom data) reads them as zero, so y is inverted below only when `from_multimesh` is set.
uniform bool from_multimesh = false;
varying float v_lit;
varying float v_phase;

void vertex() {
	v_lit = from_multimesh ? INSTANCE_CUSTOM.y : 1.0;
	v_phase = from_multimesh ? INSTANCE_CUSTOM.x : flame_phase;
	// the flame stands on its wick (the model origin); leaning turns it about that point, so it never leaves it
	vec3 to_player = vec3(player_pos.x - MODEL_MATRIX[3].x, 0.0, player_pos.z - MODEL_MATRIX[3].z);
	float near = 1.0 - smoothstep(0.7, 2.6, length(to_player));
	vec3 axis = normalize(normalize(MODEL_MATRIX[1].xyz) + to_player / max(length(to_player), 0.001) * lean * near)
			* length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], vec4(axis, 0.0),
			vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, axis)), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	float t = TIME * flicker_speed + v_phase * 17.0;
	float x = UV.x * 2.0 - 1.0;
	float y = 1.0 - UV.y;                       // 0 at the bottom, 1 at the tip
	// rising noise bends and tears the flame
	float n1 = nz_fbm2(vec2(x * 1.7 + v_phase, y * 2.4 - t * 1.6));
	float n2 = nz_fbm2(vec2(x * 3.1 - v_phase, y * 4.6 - t * 2.7) + 9.0);
	x += (n1 - 0.5) * turbulence * (0.3 + y);
	float width = pow(max(1.0 - y, 0.0), taper) * 0.85 * (0.75 + 0.5 * n2);
	float d = abs(x) / max(width, 0.001);
	float body = 1.0 - smoothstep(0.35, 1.0, d);
	float tip = 1.0 - smoothstep(0.55, 1.0, y + (n2 - 0.5) * 0.4);
	float bottom = smoothstep(0.0, 0.08, y);
	float shape = body * tip * bottom;
	float heat = clamp((1.0 - d) * (1.0 - y * 0.8) * 1.3, 0.0, 1.0);
	vec3 col = mix(edge_color, amber_color, smoothstep(0.0, 0.5, heat));
	col = mix(col, core_color, smoothstep(0.55, 1.0, heat));
	float pulse = 1.0 - flicker_amount + flicker_amount * 2.0 * nz_value(vec2(t * 1.3, v_phase * 5.0));
	ALBEDO = col * intensity * pulse;
	ALPHA = clamp(shape, 0.0, 1.0) * v_lit;
}
