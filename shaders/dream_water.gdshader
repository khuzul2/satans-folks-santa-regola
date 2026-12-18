// The Dream's water: a black mirror. `reflection_tex` is a planar reflection of the Dream (DreamReflection renders
// it from a camera mirrored in the water plane), so the inverted church, the lantern, the candle flames and the
// sky are all doubled in it. Rings spread from the player's steps and bend the reflection; a very faint
// everywhere-ripple keeps it alive. Unshaded: fog and sky light are not wanted on it. At the far edge it
// dissolves into `horizon_color`, so the water has no edge.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_back, depth_draw_opaque;

#include "res://shaders/inc/noise.gdshaderinc"

uniform sampler2D reflection_tex : source_color, filter_linear, repeat_disable;
uniform float use_reflection : hint_range(0.0, 1.0) = 1.0;
uniform float reflect_strength = 0.9;
uniform float body_reflect = 0.30;                         // reflectance when looking straight down
uniform vec3 deep_color : source_color = vec3(0.004, 0.003, 0.003);
uniform vec3 horizon_color : source_color = vec3(0.020, 0.013, 0.011);
uniform float fade_near = 70.0;
uniform float fade_far = 320.0;
uniform float distort = 0.05;
uniform float murk = 0.0;                                  // 0 clear mirror .. 1 smoke-dark, blurred
uniform vec3 lantern_pos = vec3(0.0, 3.4, -16.0);          // world space
uniform vec3 player_pos = vec3(0.0, 0.0, 4.0);             // world space
uniform float wake : hint_range(0.0, 1.0) = 0.0;           // 0 = standing, 1 = walking
uniform vec3 glint_color : source_color = vec3(1.0, 0.62, 0.26);
uniform float glint_amount = 0.5;
uniform float ring_k = 5.5;                                // rings per metre * 2 pi
uniform float ring_speed = 2.4;
uniform float ring_slope = 0.075;                          // normal tilt of a ring at full strength
uniform float ambient_ripple = 0.012;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 d2 = v_world_pos.xz - player_pos.xz;
	float d = max(length(d2), 0.001);
	vec2 dir = d2 / d;
	float fall = exp(-d * 0.42) * smoothstep(0.2, 0.9, d);
	float strength = ring_slope * (0.3 + 0.7 * wake) * fall;
	float slope = cos(d * ring_k - TIME * ring_speed) * strength;
	// a second, slower ring train that keeps travelling after a step, and a faint all-over ripple
	float slope2 = cos(d * ring_k * 0.55 - TIME * ring_speed * 0.6 + 1.7) * strength * 0.6 * smoothstep(1.0, 3.0, d);
	vec2 q = v_world_pos.xz * 0.9;
	vec2 micro = vec2(nz_value(q + TIME * 0.05) - 0.5, nz_value(q.yx * 1.3 - TIME * 0.04) - 0.5) * ambient_ripple;
	vec3 n_world = normalize(vec3(-dir.x * (slope + slope2) + micro.x, 1.0, -dir.y * (slope + slope2) + micro.y));
	vec3 n = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	vec3 v = normalize(VIEW);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float fres = body_reflect + (1.0 - body_reflect) * pow(1.0 - ndv, 4.0);

	vec2 uv = SCREEN_UV;
	vec2 off = n.xy * distort * 2.0;
	vec2 ruv = vec2(uv.x + off.x, 1.0 - uv.y - off.y);
	vec3 refl = textureLod(reflection_tex, ruv, murk * 3.0).rgb;
	vec3 col = deep_color + refl * fres * reflect_strength * use_reflection * mix(1.0, 0.45, murk);

	vec3 r = reflect(-v, n);
	vec3 to_lantern = normalize((VIEW_MATRIX * vec4(lantern_pos, 1.0)).xyz - VERTEX);
	float align = max(dot(r, to_lantern), 0.0);
	col += glint_color * (pow(align, 700.0) * glint_amount + pow(align, 120.0) * glint_amount * 0.05);

	float dist = length(VERTEX);
	col = mix(col, horizon_color, smoothstep(fade_near, fade_far, dist));
	ALBEDO = col;
}
