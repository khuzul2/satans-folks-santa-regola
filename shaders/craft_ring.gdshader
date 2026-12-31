// craft_ring: the circle of the first rite scratched into the mud of the crossroads (scenes/props/craft/rite_circle.tscn). A box laid over the ground: the
// shader finds the ground in the depth buffer and cuts the furrow into it; the crossing is flat to a few millimetres. `drawn` 0..1: the stick goes round from +Z
// (0 to 0.70), then the mark of the root (at -X, 0.85), then the mark of the candle (at +X, 1).
shader_type spatial;
render_mode blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/inc/noise.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
global uniform float g_wetness;

uniform float drawn : hint_range(0.0, 1.0) = 1.0;
uniform float ring_r = 1.5;
uniform float seat_x = 0.8;
uniform float furrow_w = 0.024;                               // half the furrow, metres
uniform float furrow_d = 0.026;                               // how deep it is cut
uniform vec3 mud_color : source_color = vec3(0.205, 0.180, 0.150);
uniform vec3 deep_color : source_color = vec3(0.085, 0.074, 0.062);
uniform float reach_y = 0.022;                                // what stands higher than this over the ring's foot (hands, root, candle) is not the ground

const float TURN = 6.2831853;

varying mat4 v_to_local;

void vertex() {
	v_to_local = inverse(MODEL_MATRIX);
}

// A stroke from a to b, begun at `from` and ended at `to` of the whole: how far p is from what is drawn of it.
float stroke(vec2 p, vec2 a, vec2 b, float from, float to) {
	float have = clamp((drawn - from) / (to - from), 0.0, 1.0);
	if (have <= 0.0) {
		return 9.0;
	}
	vec2 d = (b - a) * have;
	return length(p - a - d * clamp(dot(p - a, d) / max(dot(d, d), 0.0000001), 0.0, 1.0));
}

// A round of radius r about c from the angle `begin` (0 at +Z, towards +X), `turns` long: x the distance, y the way along it.
float arc(vec2 p, vec2 c, float r, float begin, float turns, float from, float to) {
	float have = clamp((drawn - from) / (to - from), 0.0, 1.0);
	if (have <= 0.0) {
		return 9.0;
	}
	vec2 q = p - c;
	float a = fract((atan(q.x, q.y) - begin) / TURN);
	float best = 9.0;
	for (int k = 0; k < 2; k++) {
		float s = (a + float(k)) / turns;
		if (s <= have) {
			best = min(best, abs(length(q) - r * (1.0 + 0.030 * sin(a * 9.0 + 1.0) + 0.018 * sin(a * 23.0) + 0.045 * float(k) - 0.05 * (1.0 - smoothstep(0.0, 0.05, s)))));
		}
	}
	float at = begin + min(have, 1.0) * turns * TURN;
	return min(best, length(q - r * vec2(sin(at), cos(at))) + 0.004);
}

float nearest(vec2 p) {
	p += 0.020 * (vec2(nz_value(p * 5.0), nz_value(p * 5.0 + 19.0)) - 0.5) + 0.007 * (vec2(nz_value(p * 23.0), nz_value(p * 23.0 + 7.0)) - 0.5);     // the hand that drew it shook
	float d = arc(p, vec2(0.0), ring_r, 0.12, 1.035, 0.0, 0.70);
	vec2 m = vec2(-seat_x, 0.0);                                  // the root's: a round with a crooked man's four limbs outside it
	d = min(d, arc(p, m, 0.215, 2.4, 1.05, 0.70, 0.77));
	d = min(d, stroke(p, m + vec2(-0.15, -0.16), m + vec2(-0.27, -0.33), 0.77, 0.79));
	d = min(d, stroke(p, m + vec2(0.15, -0.16), m + vec2(0.28, -0.29), 0.79, 0.81));
	d = min(d, stroke(p, m + vec2(-0.15, 0.16), m + vec2(-0.25, 0.35), 0.81, 0.83));
	d = min(d, stroke(p, m + vec2(0.15, 0.16), m + vec2(0.30, 0.31), 0.83, 0.85));
	vec2 c = vec2(seat_x, 0.0);                                   // the candle's: three strokes that cross at their ends
	d = min(d, stroke(p, c + vec2(-0.29, -0.13), c + vec2(0.27, -0.16), 0.85, 0.90));
	d = min(d, stroke(p, c + vec2(0.21, -0.25), c + vec2(-0.05, 0.30), 0.90, 0.95));
	d = min(d, stroke(p, c + vec2(0.05, 0.31), c + vec2(-0.22, -0.24), 0.95, 1.0));
	return d;
}

// The ground's height where the stick went: the furrow and what it threw out on both sides.
float cut(vec2 p, out float in_it, out float beside) {
	float d = nearest(p);
	float rough_ = nz_fbm2(p * 60.0);
	float w = furrow_w * (0.72 + 0.62 * nz_value(p * 7.0 + 3.0));
	in_it = exp(-pow(d / w, 3.0));
	float clods = smoothstep(0.30, 0.75, nz_fbm2(p * 46.0 + 11.0));
	beside = exp(-pow((d - 1.75 * w) / (0.75 * w), 2.0)) * (0.35 + 0.95 * clods);
	return -furrow_d * in_it * (0.75 + 0.5 * rough_) + 0.42 * furrow_d * beside + 0.10 * furrow_d * (nz_fbm2(p * 190.0) - 0.5) * (in_it + beside);
}

void fragment() {
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 at = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	at.xyz /= at.w;
	vec3 p = (v_to_local * INV_VIEW_MATRIX * vec4(at.xyz, 1.0)).xyz;
	if (abs(p.x) > ring_r + 0.25 || abs(p.z) > ring_r + 0.25 || abs(p.y) > reach_y) {
		discard;
	}
	float in_it;
	float beside;
	float h = cut(p.xz, in_it, beside);
	float much = clamp(in_it * 1.25 + beside * 0.85, 0.0, 1.0);
	if (much < 0.01) {
		discard;
	}
	float near = clamp(-at.z * 0.0016, 0.0015, 0.02);              // far away the slope is taken over a wider step, or it glitters
	float a1;
	float a2;
	float hx = cut(p.xz + vec2(near, 0.0), a1, a2);
	float hz = cut(p.xz + vec2(0.0, near), a1, a2);
	vec3 n = normalize(vec3((h - hx) / near, 1.0, (h - hz) / near));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	LIGHT_VERTEX = at.xyz;
	float grain = nz_fbm2(p.xz * 110.0);
	vec3 c = mix(mud_color, deep_color, clamp(in_it * 1.1, 0.0, 1.0)) * (0.62 + 0.75 * grain);
	c *= mix(1.0, 0.72, g_wetness);
	ALBEDO = c;
	ALPHA = much * 0.95 * (1.0 - smoothstep(reach_y * 0.5, reach_y, abs(p.y)));
	ROUGHNESS = mix(0.92, 0.55, in_it * (0.35 + 0.65 * g_wetness));                 // water stands in the cut
	SPECULAR = 0.25;
	AO = mix(1.0, 0.45, in_it);
	AO_LIGHT_AFFECT = 0.5;
}
