shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
#define NZ_LATTICE
#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/puddle.gdshaderinc"
// A thin expanding ring on standing water (PM1-R4-R). Physical: it shows only where the ground shader
// (master_world) has water (puddle.gdshaderinc: water_at), scaled by wetness, so dry or merely damp ground and clear weather show
// none. Soft and dark-ish (a dimple in the reflection), never a white sprite. COLOR.a fades it out.
global uniform float g_wetness;
global uniform float g_time_of_day;
uniform vec4 tint : source_color = vec4(0.8, 0.86, 0.92, 0.5);
uniform float ring_reach = 12.0;     // beyond this from the eye a ring is not drawn at all (m)
uniform float ring_gain = 0.1;       // a ring stays near the tone of the sky it reflects
uniform vec2 ring_fade_px = vec2(2.5, 6.0); // a ring this many pixels across is gone, then full: smaller ones flashed as dashes
uniform float ring_saturation : hint_range(0.0, 1.0) = 0.3; // share of the air colour's hue a ring keeps: dusk rings were orange

// 0 in the night, 1 by day (weather_system.day_share): at night a ring is the approved one, whole, everywhere and full size.
uniform float day_share : hint_range(0.0, 1.0) = 1.0;

// The ring's centre. Only vertex() sees the particle's own transform in MODEL_MATRIX: in fragment() it is the emitter's.
varying flat float v_water;
varying flat float v_seed;
uniform float ring_near = 4.0;       // nearer than this a ring is drawn smaller, so none is a large hoop underfoot (m)

void vertex() {
	vec2 xz = MODEL_MATRIX[3].xz;
	float thr = puddle_level(g_wetness);
	v_seed = fract(dot(xz, vec2(7.31, 3.77)));
	VERTEX *= mix(1.0, clamp(distance(MODEL_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz) / ring_near, 0.4, 1.0), day_share);
	if (day_share >= 1.0 && distance(MODEL_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz) > ring_reach) {
		VERTEX = vec3(0.0);       // no pixels, and no noise to pay for
		v_water = 0.0;
	} else {
		v_water = water_at(xz, g_wetness, smoothstep(thr + 0.01, thr + 0.04, puddle_noise(xz)), mud_day_k(g_time_of_day));
	}
}

void fragment() {
	float mask = smoothstep(0.5, 0.9, v_water) * smoothstep(0.35, 0.9, g_wetness);
	float d = length(UV - vec2(0.5)) * 2.0;
	float ring = mix(smoothstep(0.5, 0.78, d) * (1.0 - smoothstep(0.8, 1.0, d)),
			smoothstep(0.68, 0.8, d) * (1.0 - smoothstep(0.82, 0.93, d)), day_share);
	// broken: parts of the circle are missing, others faint
	float around = atan(UV.y - 0.5, UV.x - 0.5);
	ring *= mix(1.0, smoothstep(0.35, 0.65, nz_value(vec2(around * 2.2 + v_seed * 37.0, v_seed * 11.0))), day_share);
	ALBEDO = mix(vec3(dot(tint.rgb, vec3(0.299, 0.587, 0.114))), tint.rgb, ring_saturation) * ring_gain;
	// the narrower of the ring's two screen sizes: at a shallow view it is the foreshortened one
	float px = 1.0 / max(max(fwidth(UV.x), fwidth(UV.y)), 0.00001);
	ALPHA = ring * tint.a * COLOR.a * mix(1.0, COLOR.a, day_share) * mask * smoothstep(ring_fade_px.x, ring_fade_px.y, px);
}
