// The smoke over the village's roofs (src/world/dressing/hearth_smoke.gd): one soft, broken puff per instance, facing the camera.
// Every instance stands at its mouth; from there it rises, leans with the wind, widens and thins, and starts again. It is lit,
// not unshaded: it shows grey against the day sky and by the moon.
// INSTANCE_CUSTOM: seed (0..1), phase through its life (0..1), kind (0 chimney, 1 thatch), strength (0..1).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

global uniform vec3 g_wind;
global uniform float g_time_of_day;
#include "res://shaders/inc/day_k.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec3 smoke_color : source_color = vec3(0.60, 0.61, 0.62);
uniform vec3 thatch_color : source_color = vec3(0.59, 0.56, 0.52);
uniform float life_s = 14.0;
uniform float life_thatch_s = 11.0;
uniform float rise_m = 11.0;
uniform float rise_thatch_m = 4.5;
uniform float radius_from_m = 0.28;
uniform float radius_to_m = 2.3;
uniform float thatch_radius_from_m = 0.5;
uniform float thatch_radius_to_m = 1.7;
uniform float wind_carry = 14.0;
uniform float meander_m = 0.7;
uniform float opacity = 0.5;
uniform float thatch_opacity = 0.26;
uniform float light_base = 0.45;
uniform float light_through = 0.8;
uniform float noise_cells = 2.2;
uniform float noise_drift = 0.12;
uniform float soft_depth_m = 0.6;
uniform float near_m = 2.0;
uniform float shade_under = 0.5;       // a puff's underside takes this much of the light its top takes
uniform float before_sky = 0.5;        // by day, seen high up against the bright sky, smoke is a shadow: this much of its tone is left
uniform float puffs_differ = 0.25;

varying flat vec4 puff;          // seed of this life, age (0..1), thatch, opacity
varying flat float seconds;      // since this life began
varying flat float tone;
varying float top;               // -1 under the puff, 1 on top

float cell(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cell(i), cell(i + vec2(1.0, 0.0)), f.x), mix(cell(i + vec2(0.0, 1.0)), cell(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	float thatch = step(0.5, INSTANCE_CUSTOM.z);
	float strength = INSTANCE_CUSTOM.w;
	float life = mix(life_s, life_thatch_s, thatch);
	float turns = TIME / life + INSTANCE_CUSTOM.y;
	float age = fract(turns);
	float seed = cell(vec2(INSTANCE_CUSTOM.x * 289.0, mod(floor(turns), 251.0)));      // a new one every life
	float other = fract(seed * 17.31 + 0.37);

	float left = 1.0 - age;
	vec3 at = MODEL_MATRIX[3].xyz;
	at.y += mix(rise_m, rise_thatch_m, thatch) * (1.0 - left * left) * mix(0.85, 1.15, other);     // fast first, then slowing
	at.xz += g_wind.xz * wind_carry * mix(age, age * age, 0.6);
	vec2 stray = vec2(
			sin(age * 5.3 + seed * TAU) + 0.5 * sin(age * 11.0 + other * TAU),
			sin(age * 4.1 + other * TAU) + 0.5 * sin(age * 9.0 + seed * 17.0));
	at.xz += stray * meander_m * age;

	float radius = mix(mix(radius_from_m, thatch_radius_from_m, thatch), mix(radius_to_m, thatch_radius_to_m, thatch), sqrt(age) * 0.6 + age * 0.4);
	radius *= mix(0.85, 1.15, seed);
	float envelope = smoothstep(0.0, 0.06, age) * (1.0 - smoothstep(0.06, 1.0, age) * 0.55) * (1.0 - smoothstep(0.55, 1.0, age));
	puff = vec4(seed, age, thatch, envelope * strength * mix(opacity, thatch_opacity, thatch));
	seconds = age * life;

	float turn = seed * TAU + (other - 0.5) * 2.5 * age;
	mat2 spin = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	VERTEX.xy = spin * VERTEX.xy;
	top = VERTEX.y;
	tone = mix(1.0 - puffs_differ, 1.0 + puffs_differ, fract(other * 7.7));
	vec3 to = normalize(at - INV_VIEW_MATRIX[3].xyz);
	tone *= mix(1.0, before_sky, smoothstep(0.34, 0.52, to.y) * mud_day_k(g_time_of_day));
	VERTEX *= strength > 0.01 ? radius : 0.0;      // a cold hearth: no area, no cost
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(at, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	float age = puff.y;
	vec2 p = at * noise_cells + vec2(puff.x * 71.3, puff.x * 29.7) + vec2(0.3, 1.0) * seconds * noise_drift;
	float n = value_noise(p) * 0.55 + value_noise(p * 2.1 + vec2(11.7, 5.1) + vec2(seconds * noise_drift, 0.0)) * 0.30
			+ value_noise(p * 4.3 + vec2(3.1, 17.9)) * 0.15;
	// round, with its rim pushed in and out by the noise; torn further as it ages
	float round_off = clamp(1.0 - dot(at, at) * mix(0.8, 1.4, 1.0 - n), 0.0, 1.0) * clamp(1.0 - dot(at, at), 0.0, 1.0);
	float broken = smoothstep(mix(0.18, 0.40, age), mix(0.66, 0.76, age), n);
	float alpha = round_off * broken * puff.w;

	// soft against what stands behind it (reversed z: the depth buffer's value goes straight into the inverse projection)
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	alpha *= clamp(gap / soft_depth_m, 0.0, 1.0);
	alpha *= smoothstep(near_m * 0.25, near_m, length(VERTEX));

	// dark and dense at the mouth, paler as it thins
	ALBEDO = mix(smoke_color, thatch_color, puff.z) * mix(0.68, 1.12, sqrt(age)) * tone
			* mix(shade_under, 1.25, smoothstep(-0.7, 0.8, top + (n - 0.5) * 1.6));
	ALPHA = clamp(alpha, 0.0, 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * (light_base + light_through * pow(max(dot(-LIGHT, VIEW), 0.0), 3.0));
}
