// held_candle_smoke: the thread of smoke off a wick that has just gone out: one upright card, a thin wavering line.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"

uniform vec3 smoke_color : source_color = vec3(0.52, 0.53, 0.56);
uniform float age = 0.0;            // seconds since the flame went out

void vertex() {
	vec3 centre = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 at = centre + vec3(VERTEX.x * length(MODEL_MATRIX[0].xyz), (VERTEX.y + 0.5) * length(MODEL_MATRIX[1].xyz), 0.0);
	mat4 modelview = mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(at, 1.0));
	MODELVIEW_MATRIX = modelview;
	VERTEX = vec3(0.0);
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, modelview, VERTEX, vm_params);
	}
}

void fragment() {
	float y = 1.0 - UV.y;
	float x = UV.x * 2.0 - 1.0;
	float curl = (nz_fbm2(vec2(y * 3.0 - age * 1.1, 2.0)) - 0.5) * 1.8 * y + sin(y * 14.0 - age * 3.2) * 0.22 * y;
	float line = 1.0 - smoothstep(0.0, 0.09 + 0.3 * y, abs(x - curl));
	float reach = 1.0 - smoothstep(age * 0.6 - 0.15, age * 0.6 + 0.05, y);    // it climbs
	ALBEDO = smoke_color;
	ALPHA = line * reach * (1.0 - smoothstep(0.45, 1.0, y)) * smoothstep(0.0, 0.03, y) * (1.0 - smoothstep(1.6, 2.8, age)) * 0.7;
}
