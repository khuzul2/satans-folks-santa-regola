shader_type spatial;
render_mode cull_disabled;
// Scrub bushes of the vegetation field (PM1-R5-F): FoliageMeshBuilder.build_bush, a dome of crossing cards whose leaves are cut
// procedurally here: many small leaves (a 3 x 3 neighbourhood of jittered, rotated pointed ovals per texel), each with its own
// muted tone from dark green through olive to the odd brown-red one, a lighter midrib, and darker towards the inside of the
// bush and the ground. Leaves thin out towards the card border, so no card has a straight edge. Wind sway, and light through
// the leaves (from behind and from the lantern). Applied by GrassField, so the vegetation recipe is untouched.

global uniform vec3 g_wind;
global uniform float g_wetness;
#include "res://shaders/inc/leaf_green.gdshaderinc"
uniform float green_amount : hint_range(0.0, 1.0) = 1.0;

uniform vec3 col_dark : source_color = vec3(0.075, 0.095, 0.042);
uniform vec3 col_mid : source_color = vec3(0.125, 0.145, 0.058);
uniform vec3 col_light : source_color = vec3(0.215, 0.225, 0.085);
uniform vec3 col_brown : source_color = vec3(0.230, 0.140, 0.075);
uniform vec3 col_stem : source_color = vec3(0.060, 0.045, 0.035);
uniform vec3 col_blossom : source_color = vec3(0.31, 0.31, 0.31);
uniform float cells = 5.0;
uniform float blossom : hint_range(0.0, 1.0) = 0.0;
uniform float translucency : hint_range(0.0, 3.0) = 1.1;
uniform float mesh_height = 1.4;

varying float v_ao;
varying float v_seed;
varying float v_leaf;

vec2 hash22(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

#include "res://shaders/inc/autumn.gdshaderinc"

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ws = length(g_wind.xz);
	vec2 wdir = ws > 0.001 ? g_wind.xz / ws : vec2(1.0, 0.0);
	float k = clamp(VERTEX.y / max(mesh_height, 0.01), 0.0, 1.0);
	k *= k;
	vec2 org = MODEL_MATRIX[3].xz;
	float travel = dot(org, wdir);
	float gust = 0.5 + 0.5 * sin(travel * 0.16 - TIME * (0.9 + 1.4 * ws));
	float flutter = sin(TIME * (2.5 + 3.0 * ws) + dot(org, vec2(1.7, 2.3)) + COLOR.g * 12.0);
	w.xz += wdir * (gust * 0.8 + 0.2 * flutter) * (0.01 + 0.05 * clamp(ws, 0.0, 1.4)) * k;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	v_ao = COLOR.r;
	v_seed = COLOR.g;
	v_leaf = COLOR.a;
	// LORE-5: a stubble field was mown: no bush stands in it
	if (au_field(MODEL_MATRIX[3].xz).x > 0.4) {
		VERTEX *= 0.0;
	}
}

void fragment() {
	bool stem = v_leaf < 0.5;
	vec2 p = UV * cells;
	vec2 ip = floor(p);
	float best = -1.0;
	vec3 col = col_mid;
	float rib = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			if (stem) {
				continue;
			}
			vec2 c = ip + vec2(float(i), float(j));
			vec2 h = hash22(c + v_seed * 31.7);
			vec2 h2 = hash22(c * 1.73 + 7.1 + v_seed * 11.3);
			vec2 ctr = c + 0.5 + (h - 0.5) * 0.55;
			// leaves thin out towards the card border: soft cluster, no straight edge
			float edge = length((ctr / cells - 0.5) * 2.0);
			if (h2.x < smoothstep(0.45, 0.95, edge)) {
				continue;
			}
			float a = h.x * 6.2831853;
			vec2 d = p - ctr;
			vec2 q = vec2(cos(a) * d.x + sin(a) * d.y, -sin(a) * d.x + cos(a) * d.y);
			float len = 0.62 + 0.2 * h.y;
			float wid = 0.50 + 0.12 * h2.y;
			float t = q.x / len;
			if (abs(t) >= 1.0) {
				continue;
			}
			// pointed oval: widest a little behind the middle, tip sharper than the base
			float hw = wid * sqrt(1.0 - t * t) * (1.0 - 0.35 * max(t, 0.0));
			if (abs(q.y) > hw) {
				continue;
			}
			float layer = h2.y + 0.15 * h.y;
			if (layer > best) {
				best = layer;
				float tone = fract(h.x * 7.3 + h2.y * 3.1 + v_seed * 5.0);
				vec3 cc = mix(col_dark, col_mid, smoothstep(0.0, 0.5, tone));
				cc = mix(cc, col_light, smoothstep(0.55, 1.0, tone) * (0.4 + 0.6 * v_ao));
				// the odd brown-red leaf, scrub in the cold end of the year
				cc = mix(cc, col_brown, step(0.9, fract(h2.x * 13.7 + v_seed * 3.0)) * 0.9);
				cc = leaf_green(cc, green_amount);
				if (blossom > 0.5 && fract(h.y * 19.0 + v_seed) > 0.92) {
					cc = col_blossom;
				}
				// lit side of the leaf, shaded side, edge ink
				float side = clamp(q.y / max(hw, 0.01), -1.0, 1.0);
				cc *= 0.82 + 0.28 * side * sign(sin(a * 3.0 + h2.x * 6.0));
				cc *= 1.0 - 0.35 * smoothstep(0.6, 1.0, abs(side));
				col = cc;
				rib = smoothstep(0.07, 0.0, abs(q.y)) * step(-0.8, t) * 0.5;
			}
		}
	}
	if (stem) {
		best = 1.0;
		col = col_stem;
		rib = 0.0;
	}
	if (best < 0.0) {
		discard;
	}
	col += rib * 0.02;
	col *= mix(0.4, 1.0, v_ao);
	col *= mix(1.0, 0.65, clamp(g_wetness, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
	AO = mix(0.45, 1.0, v_ao);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float diff = max(ndl, 0.0) * 0.65 + 0.35 * abs(ndl);
	float through = pow(clamp(dot(LIGHT, -VIEW), 0.0, 1.0), 2.0) * translucency;
	DIFFUSE_LIGHT += (diff + through) * ATTENUATION * LIGHT_COLOR / PI;
}
