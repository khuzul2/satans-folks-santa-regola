// The Dream's water (art-direction.md 7): a black, still, glossy pool. Unshaded on purpose: the world's sky,
// fog and ambient light are not wanted on it, so the "reflection" is faked: the amber lantern as a glint and
// a soft streak, and a faint amber sheen at grazing angles. Only near the player does it move: rings spread
// from where they stand, stronger while they walk.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_back, depth_draw_opaque;

uniform vec3 lantern_pos = vec3(0.0, 3.4, -16.0);          // world space
uniform vec3 player_pos = vec3(0.0, 0.0, 4.0);             // world space
uniform float wake : hint_range(0.0, 1.0) = 0.0;           // 0 = standing, 1 = walking
uniform vec3 glint_color : source_color = vec3(1.0, 0.62, 0.26);
uniform float glint_amount = 1.6;
uniform float streak_amount = 0.10;
uniform float sheen_amount = 0.015;
uniform float ring_k = 5.5;                                // rings per metre * 2 pi
uniform float ring_speed = 2.4;
uniform float ring_slope = 0.075;                          // normal tilt of a ring at full strength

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
	vec3 n_world = normalize(vec3(-dir.x * slope, 1.0, -dir.y * slope));
	vec3 n = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	vec3 v = normalize(VIEW);
	vec3 r = reflect(-v, n);
	vec3 to_lantern = normalize((VIEW_MATRIX * vec4(lantern_pos, 1.0)).xyz - VERTEX);
	float align = max(dot(r, to_lantern), 0.0);
	float glint = pow(align, 600.0) * glint_amount + pow(align, 110.0) * streak_amount;
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float sheen = pow(1.0 - ndv, 6.0) * sheen_amount;
	ALBEDO = glint_color * (glint + sheen);
}
