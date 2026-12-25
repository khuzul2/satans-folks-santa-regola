// flame: amber flame card with noise flicker (art-direction.md 10). Additive, unlit, upright billboard (turns around Y).
// Put it on a QuadMesh (about 0.3 x 0.5 m for a torch, bigger for a brazier). Pair it with a light of the same colour.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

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
uniform float tear : hint_range(0.0, 1.0) = 0.0;  // MOOD-17: how far tongues split and tear off above the fire's body
uniform float card_height = 0.5;                   // the quad's height in metres, for flame_stretch
group_uniforms;
instance uniform float flame_phase = 0.0;          // set a random value per flame so neighbours do not pulse together
instance uniform float flame_time = -1.0;          // MOOD-17: held still for captures when 0 or more
instance uniform vec2 flame_lean = vec2(0.0);      // FlameMotion: the tip's sideways lean (x, z), share of the height
instance uniform float flame_stretch = 1.0;        // FlameMotion: factor on the height

void vertex() {
	VERTEX.y += (1.0 - UV.y) * (flame_stretch - 1.0) * card_height;
	VERTEX.x += dot(vec3(flame_lean.x, 0.0, flame_lean.y), INV_VIEW_MATRIX[0].xyz) * card_height * (1.0 - UV.y) * (1.0 - UV.y)
			/ max(length(MODEL_MATRIX[0].xyz), 0.001);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], MODEL_MATRIX[1],
			vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, MODEL_MATRIX[1].xyz)), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	float t = (flame_time >= 0.0 ? flame_time : TIME) * flicker_speed + flame_phase * 17.0;
	float x = UV.x * 2.0 - 1.0;
	float y = 1.0 - UV.y;                       // 0 at the bottom, 1 at the tip
	// rising noise bends and tears the flame
	float n1 = nz_fbm2(vec2(x * 1.7 + flame_phase, y * 2.4 - t * 1.6));
	float n2 = nz_fbm2(vec2(x * 3.1 - flame_phase, y * 4.6 - t * 2.7) + 9.0);
	x += (n1 - 0.5) * turbulence * (0.3 + y);
	float width = pow(max(1.0 - y, 0.0), taper) * 0.85 * (0.75 + 0.5 * n2);
	float d = abs(x) / max(width, 0.001);
	float body = 1.0 - smoothstep(0.35, 1.0, d);
	float tip = 1.0 - smoothstep(0.55, 1.0, y + (n2 - 0.5) * 0.4);
	float bottom = smoothstep(0.0, 0.08, y);
	float shape = body * tip * bottom;
	if (tear > 0.0) {
		// dark gaps rise through the upper flame and cut tongues off it
		float n3 = nz_fbm2(vec2(x * 2.3 + flame_phase * 3.0, y * 3.4 - t * 2.1) + 21.0);
		shape *= 1.0 - tear * smoothstep(0.3, 0.8, y) * smoothstep(0.5, 0.68, n3);
	}
	float heat = clamp((1.0 - d) * (1.0 - y * 0.8) * 1.3, 0.0, 1.0);
	vec3 col = mix(edge_color, amber_color, smoothstep(0.0, 0.5, heat));
	col = mix(col, core_color, smoothstep(0.55, 1.0, heat));
	float pulse = 1.0 - flicker_amount + flicker_amount * 2.0 * nz_value(vec2(t * 1.3, flame_phase * 5.0));
	ALBEDO = col * intensity * pulse;
	ALPHA = clamp(shape, 0.0, 1.0);
}
