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

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	float fres = 0.32 + 0.68 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.5);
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
	vec2 l = p - origin.xz;
	float c = nz_value(p * 0.35 + t * 0.03);
	float path = exp(-pow(l.x / 5.0, 2.0)) * smoothstep(-48.0, -20.0, l.y);
	vec3 col = deep_color + under_glow * (0.3 + 0.9 * c) * (0.35 + 0.65 * path) * (1.0 - fres);
	col += refl * fres;
	// the shadow: long, soft and ragged, only a darkness
	vec2 q = p - shadow_pos;
	float along = dot(q, shadow_dir);
	float across = dot(q, vec2(-shadow_dir.y, shadow_dir.x)) + sin(along * 0.45 - t * 0.7) * 0.8;
	float body = exp(-(along * along / 26.0 + across * across / 6.0)) * (0.75 + 0.5 * nz_value(p * 0.8 - t * 0.1));
	col *= 1.0 - clamp(body, 0.0, 1.0) * shadow_amount * smoothstep(shadow_near_m, shadow_full_m, d);
	col = mix(col, haze_color, smoothstep(fade_near, fade_far, dist));
	ALBEDO = col;
}
