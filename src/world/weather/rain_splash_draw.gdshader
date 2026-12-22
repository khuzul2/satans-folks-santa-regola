shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/puddle.gdshaderinc"
// A thin expanding ring on standing water (PM1-R4-R). Physical: it shows only where the ground shader
// (master_world) has a puddle, scaled by wetness, so dry or merely damp ground and clear weather show
// none. Soft and dark-ish (a dimple in the reflection), never a white sprite. COLOR.a fades it out.
global uniform float g_wetness;
uniform vec4 tint : source_color = vec4(0.8, 0.86, 0.92, 0.5);
uniform float ring_gain = 0.6;
uniform float ring_saturation : hint_range(0.0, 1.0) = 0.3; // share of the air colour's hue a ring keeps: dusk rings were orange

// The ring's centre. Only vertex() sees the particle's own transform in MODEL_MATRIX: in fragment() it is the emitter's.
varying flat vec2 v_centre;

void vertex() {
	v_centre = MODEL_MATRIX[3].xz;
}

void fragment() {
	float thr = puddle_level(g_wetness);
	float mask = smoothstep(thr + 0.01, thr + 0.04, puddle_noise(v_centre)) * smoothstep(0.35, 0.9, g_wetness);
	float d = length(UV - vec2(0.5)) * 2.0;
	float ring = smoothstep(0.5, 0.78, d) * (1.0 - smoothstep(0.8, 1.0, d));
	ALBEDO = mix(vec3(dot(tint.rgb, vec3(0.299, 0.587, 0.114))), tint.rgb, ring_saturation) * ring_gain;
	ALPHA = ring * tint.a * 1.0 * COLOR.a * mask;
}
