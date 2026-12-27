// The Dream's water: a calm black mirror under haze. `reflection_tex` is a planar reflection of the Dream
// (DreamReflection), smeared up and down as still water does it, so every candle draws a trail. Rings spread round
// the player, stronger while they walk; standing still for a while (`stillness`) calms it to a mirror. Now and then
// something dark passes under the surface, never near the player's feet. Unshaded, under the same fog and mist as the sky behind it (without them the horizon shows as a dark line): at the far edge it
// becomes `haze_color`, the colour of the sky. DreamWater sets the uniforms.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

#include "res://shaders/inc/noise.gdshaderinc"

uniform sampler2D reflection_tex : source_color, filter_linear, repeat_disable;
uniform vec3 deep_color : source_color = vec3(0.03, 0.04, 0.045);
uniform vec3 under_glow = vec3(0.010, 0.020, 0.024);        // faint cold light from below
uniform vec3 haze_color : source_color = vec3(0.33, 0.37, 0.41);
uniform float fade_near = 45.0;
uniform float fade_far = 210.0;
uniform float mirror_floor = 0.32;                          // how much it mirrors looked at from straight above
uniform float warm_hold : hint_range(0.0, 1.0) = 0.0;        // 1: a lit window's mirror image, which the mirror clips, stays orange
uniform vec3 origin = vec3(0.0);                            // world position of the Dream
uniform vec3 player_pos = vec3(0.0, 0.0, 4.0);              // world
uniform float wake : hint_range(0.0, 1.0) = 0.0;            // 0 standing, 1 walking
uniform float stillness : hint_range(0.0, 1.0) = 0.0;       // 1: stood so long that the water is a mirror
uniform float time_scale = 1.0;                             // less than 1 with reduced motion
uniform vec2 shadow_pos = vec2(0.0);                        // world x, z of the thing under the water
uniform vec2 shadow_dir = vec2(0.0, 1.0);                   // the way it is going (unit)
uniform float shadow_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shadow_near_m = 5.0;                          // never darker than nothing this near the player
uniform float shadow_full_m = 10.0;

// windows lit under the surface (DreamTown): xyz the pane's middle in the world, w the way it faces (radians about y)
const int GLOWS_MAX = 24;
uniform int glow_count = 0;
uniform vec4 glow_at[GLOWS_MAX];
uniform vec3 glow_color : source_color = vec3(1.0, 0.55, 0.18);
uniform float glow_energy = 1.1;
uniform int glow_loud = 0;                                   // the first so many are the loud house's
uniform float glow_loud_boost = 2.6;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// What of the drowned windows shows along the eye's ray from `at` on the surface, bent by the waves.
float drowned_glow(vec3 at, vec3 ray, vec2 bend) {
	float sum = 0.0;
	for (int i = 0; i < glow_count; i++) {
		vec3 pane = glow_at[i].xyz;
		float away = dot(pane.xz - at.xz, pane.xz - at.xz);
		if (away > 110.0) {
			continue;
		}
		vec3 n = vec3(sin(glow_at[i].w), 0.0, cos(glow_at[i].w));
		float along = dot(ray, n);
		along = abs(along) < 0.08 ? (along < 0.0 ? -0.08 : 0.08) : along;
		vec3 from = at + vec3(bend.x, 0.0, bend.y);
		float t = dot(pane - from, n) / along;
		float deep = origin.y - pane.y;
		float sharp = 0.06 + 0.05 * max(deep, 0.0);
		float got = 0.0;
		if (t > 0.0) {
			vec3 q = from + ray * t - pane;
			float u = dot(q, vec3(n.z, 0.0, -n.x));
			got = (1.0 - smoothstep(0.26 - sharp, 0.26 + sharp, abs(u))) * (1.0 - smoothstep(0.34 - sharp, 0.34 + sharp, abs(q.y)));
			got *= smoothstep(0.015, 0.05 + sharp * 0.3, abs(u)) * 0.6 + 0.4;      // the mullion
		}
		// and the dim warm water round it
		vec2 under = at.xz + ray.xz * deep / max(-ray.y, 0.12) + bend - pane.xz;
		bool loud = i < glow_loud;
		got += (loud ? 0.22 : 0.12) * exp(-dot(under, under) * (loud ? 0.5 : 1.6));
		// boosted, the edge of the reach would show as a line: fade to it
		float boost = loud ? glow_loud_boost * (1.0 - smoothstep(35.0, 110.0, away)) : 1.0;
		sum += got * exp(-max(deep, 0.0) * 0.16) * boost;
	}
	return sum;
}

float height(vec2 p, float t) {
	return nz_value(p * 0.55 + vec2(t * 0.05, 0.0)) * 0.6 + nz_value(p * 1.7 - vec2(0.0, t * 0.09)) * 0.28
			+ nz_value(p * 5.1 + t * 0.12) * 0.07;
}

void fragment() {
	float dist = length(VERTEX);
	float t = TIME * time_scale;
	vec2 p = wp.xz;
	float e = 0.05;
	vec2 g = vec2(height(p + vec2(e, 0.0), t) - height(p - vec2(e, 0.0), t),
			height(p + vec2(0.0, e), t) - height(p - vec2(0.0, e), t)) / (2.0 * e);
	vec2 from_player = p - player_pos.xz;
	float d = max(length(from_player), 0.001);
	g += from_player / d * cos(d * 5.5 - t * 2.4) * (0.07 + 0.07 * wake) * exp(-d * 0.5);
	g *= mix(1.0, 0.04, stillness);
	vec3 nw = normalize(vec3(-g.x * 0.024, 1.0, -g.y * 0.024));
	vec3 n = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	vec3 v = normalize(VIEW);
	float fres = mirror_floor + (1.0 - mirror_floor) * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.5);
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec2 off = n.xy - up.xy;
	vec3 refl = vec3(0.0);
	float wsum = 0.0;
	float smear = 0.006 * mix(1.0, 0.25, stillness);
	for (int i = -2; i <= 2; i++) {
		float w = exp(-float(i * i) * 0.35);
		vec2 ruv = vec2(SCREEN_UV.x + off.x * 0.7, 1.0 - SCREEN_UV.y - off.y * 1.4 + float(i) * smear);
		refl += texture(reflection_tex, clamp(ruv, vec2(0.001), vec2(0.999))).rgb * w;
		wsum += w;
	}
	refl /= wsum;
	refl.g = mix(refl.g, min(refl.g, max(refl.r * 0.34, refl.b)), warm_hold * smoothstep(0.3, 0.75, refl.r));    // bright warm only
	vec2 l = p - origin.xz;
	float c = nz_value(p * 0.35 + t * 0.03);
	float path = exp(-pow(l.x / 5.0, 2.0)) * smoothstep(-48.0, -20.0, l.y);
	vec3 col = deep_color + under_glow * (0.3 + 0.9 * c) * (0.35 + 0.65 * path) * (1.0 - fres);
	col += refl * fres;
	if (glow_count > 0) {
		vec3 ray = normalize(wp - CAMERA_POSITION_WORLD);
		col += glow_color * glow_energy * drowned_glow(wp, ray, g * 0.09) * (1.0 - 0.45 * fres);
	}
	// the shadow: long, soft and ragged, only a darkness
	vec2 q = p - shadow_pos;
	float along = dot(q, shadow_dir);
	float across = dot(q, vec2(-shadow_dir.y, shadow_dir.x)) + sin(along * 0.45 - t * 0.7) * 0.8;
	float body = exp(-(along * along / 26.0 + across * across / 6.0)) * (0.75 + 0.5 * nz_value(p * 0.8 - t * 0.1));
	col *= 1.0 - clamp(body, 0.0, 1.0) * shadow_amount * smoothstep(shadow_near_m, shadow_full_m, d);
	col = mix(col, haze_color, smoothstep(fade_near, fade_far, dist));
	ALBEDO = col;
}
