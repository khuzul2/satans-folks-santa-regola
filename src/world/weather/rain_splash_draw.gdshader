shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
#define NZ_LATTICE
#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/puddle.gdshaderinc"
// A thin expanding ring on standing water (PM1-R4-R). Physical: it shows only where the ground shader
// (master_world) has water (puddle.gdshaderinc: water_at), scaled by wetness, so dry or merely damp ground and clear weather show
// none. Soft and dark-ish (a dimple in the reflection), never a white sprite. COLOR.a fades it out.
global uniform float g_wetness;
uniform vec4 tint : source_color = vec4(0.8, 0.86, 0.92, 0.5);
uniform float ring_reach = 12.0;     // beyond this from the eye a ring is not drawn at all (m)
uniform float ring_gain = 0.1;       // a ring stays near the tone of the sky it reflects
uniform vec2 ring_fade_px = vec2(2.5, 6.0); // a ring this many pixels across is gone, then full: smaller ones flashed as dashes
uniform float ring_saturation : hint_range(0.0, 1.0) = 0.3; // share of the air colour's hue a ring keeps: dusk rings were orange

// The ring's centre. Only vertex() sees the particle's own transform in MODEL_MATRIX: in fragment() it is the emitter's.
varying flat float v_water;

void vertex() {
	vec2 xz = MODEL_MATRIX[3].xz;
	float thr = puddle_level(g_wetness);
	if (distance(MODEL_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz) > ring_reach) {
		VERTEX = vec3(0.0);       // no pixels, and no noise to pay for
		v_water = 0.0;
	} else {
		v_water = water_at(xz, g_wetness, smoothstep(thr + 0.01, thr + 0.04, puddle_noise(xz)));
	}
}

void fragment() {
	float mask = smoothstep(0.5, 0.9, v_water) * smoothstep(0.35, 0.9, g_wetness);
	float d = length(UV - vec2(0.5)) * 2.0;
	float ring = smoothstep(0.5, 0.78, d) * (1.0 - smoothstep(0.8, 1.0, d));
	ALBEDO = mix(vec3(dot(tint.rgb, vec3(0.299, 0.587, 0.114))), tint.rgb, ring_saturation) * ring_gain;
	// the narrower of the ring's two screen sizes: at a shallow view it is the foreshortened one
	float px = 1.0 / max(max(fwidth(UV.x), fwidth(UV.y)), 0.00001);
	ALPHA = ring * tint.a * COLOR.a * mask * smoothstep(ring_fade_px.x, ring_fade_px.y, px);
}
