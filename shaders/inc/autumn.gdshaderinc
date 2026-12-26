// LORE-5 (game-design.md 2): the autumn ground, shared by the ground (master_world), the tufts (grass) and the turf
// (grass_cover): stubble fields, fallen leaves and white frost. No texture of its own.

global uniform float g_frost;   // 0 to 1, WorldEnvironmentController (AutumnFrost)

const int AU_FIELDS = 12;
// Stubble fields: centre x, z and half sides across and along (m) ...
const vec4 AU_FIELD_BOX[AU_FIELDS] = {
		vec4(25.0, 40.0, 7.0, 10.0),
		vec4(-21.0, 35.0, 7.0, 10.0),
		vec4(38.0, -24.0, 7.0, 10.0),
		vec4(56.0, -28.0, 6.0, 8.0),
		vec4(52.0, 56.0, 6.0, 8.0),
		vec4(32.0, 60.0, 5.0, 6.0),
		vec4(-50.0, 48.0, 5.0, 6.0),
		vec4(-94.0, 15.5, 5.0, 7.0),
		vec4(94.0, 9.0, 6.0, 9.0),
		vec4(18.0, 150.0, 5.0, 7.0),
		vec4(-69.6, -65.5, 5.0, 4.0),
		vec4(79.3, 58.6, 5.0, 4.0)
};
// ... and cos, sin of their yaw. test_autumn_ground.gd holds the villagers' field places to them.
const vec2 AU_FIELD_ROT[AU_FIELDS] = {
		vec2(0.5000, -0.8660),
		vec2(0.5000, -0.8660),
		vec2(0.5000, -0.8660),
		vec2(0.0000, 1.0000),
		vec2(0.2588, 0.9659),
		vec2(0.9659, -0.2588),
		vec2(0.7071, -0.7071),
		vec2(0.5000, -0.8660),
		vec2(0.5000, -0.8660),
		vec2(1.0000, 0.0000),
		vec2(0.5736, 0.8192),
		vec2(-0.7660, -0.6428)
};
const float AU_ROW_M = 0.46;   // from one row of stubble to the next

// The field at world xz `p`: x how much (0 to 1, with a ragged edge), y metres across the rows, zw the world direction across.
vec4 au_field(vec2 p) {
	vec2 q = p + 1.1 * vec2(sin(p.y * 0.83 + 2.0 * sin(p.x * 0.37)), sin(p.x * 0.71 + 2.0 * sin(p.y * 0.53)))
			+ 0.35 * vec2(sin(p.y * 3.9 + p.x * 1.7), sin(p.x * 3.3 - p.y * 2.3));
	for (int i = 0; i < AU_FIELDS; i++) {
		vec4 box = AU_FIELD_BOX[i];
		vec2 d = q - box.xy;
		vec2 straight = p - box.xy;
		if (dot(d, d) > dot(box.zw, box.zw) + 6.0) {
			continue;
		}
		vec2 r = AU_FIELD_ROT[i];
		vec2 local = vec2(d.x * r.x - d.y * r.y, d.x * r.y + d.y * r.x);
		vec2 inside = box.zw - abs(local);
		float k = smoothstep(-0.5, 0.7, min(inside.x, inside.y));
		if (k > 0.0) {
			// rows run along the longer side
			bool along = box.z <= box.w;
			vec2 row = vec2(straight.x * r.x - straight.y * r.y, straight.x * r.y + straight.y * r.x);
			float bend = 0.06 * sin((along ? row.y : row.x) * 0.9);
			return vec4(k, (along ? row.x : row.y) + bend, along ? vec2(r.x, -r.y) : vec2(r.y, r.x));
		}
	}
	return vec4(0.0);
}

// The frost on ground with frost weight `weight` (GrassField's mask, A) where the slow noise is `patch_n`: it comes first
// where the weight is high and leaves those places last, so it melts in patches.
float au_frost(float weight, float patch_n) {
	float f = g_frost;
	float level = 1.0 - 0.7 * f;
	return smoothstep(level - 0.04, level + 0.16, weight * 0.6 + patch_n * 0.5) * smoothstep(0.0, 0.25, f);
}

// How much of the first light the rime catches at `hour`: before it, only a faint bloom (the nights stay as approved).
float au_first_light(float hour) {
	return smoothstep(4.3, 5.3, hour);
}

// `c` under `k` of rime: greyer and paler than itself, never a light of its own. `night` and `dawn` are how many times
// paler it gets before and at first light.
vec3 au_rime(vec3 c, float k, float hour, float night, float dawn) {
	float first = au_first_light(hour);
	// the grey the film grade makes of a colour (grey_weights of content/light/mood_tuning.tres): greying brown earth by any
	// other measure lifted the night
	const vec3 SEEN = vec3(0.04, 0.56, 0.40);
	float tone = dot(c, SEEN) * (1.0 + mix(night, dawn, first)) + 0.012 * first;
	return mix(c, vec3(0.93, 1.0, 1.05) * (tone / 1.0196), clamp(k, 0.0, 1.0) * mix(0.5, 1.0, first));
}

vec4 au_hash4(vec2 cell) {
	vec4 p4 = fract(cell.xyxy * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	p4 += dot(p4, p4.wzxy + 33.33);
	return fract((p4.xxyz + p4.yzzw) * p4.zywx);
}

// Flat fallen leaves at world xz `p`, `share` 0 to 1 of the places taken, `soft` the pixel's size in cells.
// x: how much of the pixel is leaf, y: that leaf's own tone 0 to 1.
vec2 au_leaves(vec2 p, float share, float soft) {
	vec2 best = vec2(0.0);
	for (int layer = 0; layer < 2; layer++) {
		vec2 g = p / 0.085 + float(layer) * vec2(0.47, 0.61);
		vec4 h = au_hash4(floor(g) + float(layer) * 37.0);
		if (h.x > share) {
			continue;
		}
		vec2 f = fract(g) - 0.5 - (h.yz - 0.5) * 0.3;
		float a = h.w * 6.2832;
		vec2 t = vec2(cos(a) * f.x - sin(a) * f.y, sin(a) * f.x + cos(a) * f.y);
		// an oval with a toothed rim and a short point
		float rim = length(t * vec2(1.0, 1.75)) - (0.36 + 0.07 * h.y) - 0.035 * sin(t.x * 31.0) * sign(t.y);
		float cover = 1.0 - smoothstep(-soft, soft + 0.02, rim);
		if (cover > best.x) {
			best = vec2(cover, fract(h.y * 7.31 + h.z));
		}
	}
	return best;
}
