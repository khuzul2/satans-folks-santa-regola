// held_candle_wax: the tallow of the candle in the hand (DreamCandle), after dream_wax: lit like any surface, the light of its
// own flame coming through the upper wax. Drawn through the viewmodel projection like everything the arms carry.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
#include "res://shaders/inc/noise.gdshaderinc"

uniform vec3 wax_color : source_color = vec3(0.66, 0.62, 0.50);
uniform vec3 warmth : source_color = vec3(1.0, 0.46, 0.16);
uniform float warmth_energy = 0.42;
uniform float lit = 1.0;            // the flame above: 1 burning .. 0 out
uniform float top = 1.0;            // the height of the wick seat of this piece, mesh units
uniform float unit_m = 1.0;         // metres one mesh unit of height is
uniform float depth_m = 0.0;        // how far under the flame `top` lies
uniform float reach_m = 0.022;      // how far down the light comes through

varying float v_depth;
varying vec3 v_local;

void vertex() {
	v_depth = depth_m + max(top - VERTEX.y, 0.0) * unit_m;
	v_local = vec3(VERTEX.x, VERTEX.y * unit_m, VERTEX.z);
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}

void fragment() {
	float grain = nz_value(vec2(atan(v_local.x, v_local.z) * 6.0, v_local.y * 260.0));
	ALBEDO = wax_color * (0.86 + 0.2 * grain);
	ROUGHNESS = 0.42;
	SPECULAR = 0.35;
	float glow = exp(-v_depth / reach_m);
	EMISSION = warmth * warmth_energy * lit * (0.015 + glow * (0.85 + 0.3 * grain));
}
