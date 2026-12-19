shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
#include "res://shaders/inc/noise.gdshaderinc"
// A thin expanding ring on standing water (PM1-R4-R). Physical: it shows only where the ground shader
// (master_world) has a puddle, scaled by wetness, so dry or merely damp ground and clear weather show
// none. Soft and dark-ish (a dimple in the reflection), never a white sprite. COLOR.a fades it out.
global uniform float g_wetness;
uniform vec4 tint : source_color = vec4(0.8, 0.86, 0.92, 0.5);
uniform float puddle_scale = 0.9;   // same as master_world
uniform float ring_gain = 0.6;

void fragment() {
	vec3 wp = MODEL_MATRIX[3].xyz;
	float wet_n = nz_fbm2(wp.xz * puddle_scale + 3.7);
	float lvl = smoothstep(0.35, 1.0, g_wetness);
	float thr = mix(1.05, 0.5, lvl);
	float mask = smoothstep(thr + 0.02, thr + 0.12, wet_n) * smoothstep(0.35, 0.9, g_wetness);
	float d = length(UV - vec2(0.5)) * 2.0;
	float ring = smoothstep(0.5, 0.78, d) * (1.0 - smoothstep(0.8, 1.0, d));
	ALBEDO = tint.rgb * ring_gain;
	ALPHA = ring * tint.a * 1.0 * COLOR.a * mask;
}
