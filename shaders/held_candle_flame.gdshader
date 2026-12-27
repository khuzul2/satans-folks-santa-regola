// held_candle_flame: the flame of the candle in the hand, after dream_flame: one card that stands on its wick and faces the
// eye, bent by the walk, drawn through the viewmodel projection with the candle. `halo` draws the soft glow round it.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"

uniform vec3 core_color : source_color = vec3(1.0, 0.80, 0.46);
uniform vec3 amber_color : source_color = vec3(0.86, 0.36, 0.06);
uniform vec3 edge_color : source_color = vec3(0.34, 0.07, 0.012);
uniform vec3 root_color : source_color = vec3(0.04, 0.07, 0.22);
uniform float intensity = 2.6;
uniform float strength = 1.0;       // 0 out .. 1 burning
uniform float flare = 0.0;          // 0 calm .. 1 guttering: torn and quick
uniform vec3 bend = vec3(0.0);      // where the tip is pushed, view space, shares of the flame's height
uniform bool halo = false;

void vertex() {
	vec3 centre = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float w = length(MODEL_MATRIX[0].xyz);
	float h = length(MODEL_MATRIX[1].xyz);
	vec3 p = VERTEX;
	vec3 at = centre;
	if (halo) {
		at += vec3(p.x * w, p.y * h, 0.0);
	} else {
		// the card turns about the wick; the tip goes where the air takes it, the foot stays
		float up = clamp(p.y / 0.5 + 1.0, 0.0, 2.0) * 0.5;
		float y = (p.y + 0.5) * h;
		float k = up * up * h;
		at += vec3(p.x * w * (1.0 + 0.25 * min(length(bend), 1.0)), y, 0.0) + bend * k;
		at.y -= min(length(bend.xz), 1.0) * 0.4 * k;
	}
	mat4 modelview = mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(at, 1.0));
	MODELVIEW_MATRIX = modelview;
	VERTEX = vec3(0.0);
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, modelview, VERTEX, vm_params);
	}
}

void fragment() {
	if (halo) {
		float r = length(UV * 2.0 - 1.0);
		float g = pow(max(1.0 - r, 0.0), 2.2);
		ALBEDO = amber_color * intensity;
		ALPHA = g * strength;
	} else {
		float t = TIME * (2.2 + 4.0 * flare);
		float x = UV.x * 2.0 - 1.0;
		float y = 1.0 - UV.y;
		float n1 = nz_fbm2(vec2(x * 1.6, y * 2.2 - t * 1.6));
		float n2 = nz_fbm2(vec2(x * 3.0, y * 4.4 - t * 2.6) + 9.0);
		x += (n1 - 0.5) * (0.28 + 1.0 * flare) * y * 1.6;
		// a teardrop: round at the foot, drawn out to a point
		float width = 0.82 * smoothstep(0.0, 0.30, y + 0.04) * pow(max(1.0 - y, 0.0), 0.62) * (0.9 + 0.2 * n2);
		float d = abs(x) / max(width, 0.001);
		float body = 1.0 - smoothstep(0.45, 1.0, d);
		float tip = 1.0 - smoothstep(0.72 - 0.25 * flare, 1.0, y + (n2 - 0.5) * (0.25 + 0.5 * flare));
		float heat = clamp((1.0 - d) * (1.15 - y) * 1.5, 0.0, 1.0);
		vec3 col = mix(edge_color, amber_color, smoothstep(0.0, 0.45, heat));
		col = mix(col, core_color, smoothstep(0.55, 1.0, heat));
		col = mix(root_color, col, smoothstep(0.02, 0.2, y));
		float dark = 1.0 - 0.45 * (1.0 - smoothstep(0.05, 0.5, d)) * (1.0 - smoothstep(0.12, 0.36, y)) * smoothstep(0.04, 0.12, y);
		ALBEDO = col * intensity * dark;
		ALPHA = clamp(body * tip * smoothstep(0.0, 0.06, y), 0.0, 1.0) * strength;
	}
}
