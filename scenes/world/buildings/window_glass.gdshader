shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://shaders/inc/noise.gdshaderinc"

// GLASS-1: the panes of houses, inn, smithy and church. Near by one looks through them into the room: old blown glass, a little
// grey-green, dirty in the corners and mirroring the sky at a flat view. Farther off (`clear_m`) they turn into what they were
// before, dark glass by day and a warm pane at night, so the village from afar keeps its look, and the room behind (the house's
// "Room" mesh) need not be drawn. NightLights feeds the instance uniforms; slots and names as in glow.gdshader.
instance uniform float night_level : hint_range(0.0, 1.0), instance_index(5) = 0.0;
instance uniform float dawn_level : hint_range(0.0, 1.0), instance_index(6) = 0.0;
global uniform float g_sky_water;          // the sky seen now beside an overcast noon's (0..1)

uniform float lit : hint_range(0.0, 1.0) = 1.0;                  // 0: a window that stays dark from afar
uniform vec3 glow_color : source_color = vec3(1.0, 0.46, 0.14);
uniform float glow_energy = 3.6;
uniform float dawn_boost = 3.0;
uniform vec3 dawn_color : source_color = vec3(1.0, 0.64, 0.1);
uniform float flicker = 0.1;
uniform float hold_time = -1.0;            // the flame's time held still for captures when 0 or more

uniform vec2 clear_m = vec2(8.0, 18.0);   // clear up to the first distance, closed from the second (HouseRoom draws the room as far)
uniform float film : hint_range(0.0, 1.0) = 0.07;                // what even clean old glass takes
uniform float dirt : hint_range(0.0, 1.0) = 0.42;                // in the corners and along the foot
uniform vec3 dirt_color : source_color = vec3(0.17, 0.175, 0.155);
uniform float dirt_glow = 0.035;            // how much of the room's light the dirt catches at night
uniform vec3 sky_mirror = vec3(0.17, 0.185, 0.195);              // linear: an overcast noon in the pane
uniform float mirror_max : hint_range(0.0, 1.0) = 0.75;
uniform float wave = 0.05;                 // unevenness of the blown glass, seen in the mirrored sky

varying float flame_seat;                  // from the world position, so that no two windows move in step
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	flame_seat = dot(at, vec3(0.73, 0.37, 0.61));
}

void fragment() {
	float shut = FRONT_FACING ? smoothstep(clear_m.x, clear_m.y, length(VERTEX)) : 0.0;      // from inside a long room a pane stays glass
	float on = night_level * lit;
	float now = hold_time >= 0.0 ? hold_time : TIME;
	float wob = 1.0 + flicker * (nz_value(vec2(now * 1.6 + flame_seat * 1.7, UV.x * 1.5)) + nz_value(vec2(now * 0.7 + 31.0 + flame_seat, UV.y * 1.5)) - 1.0);
	float rim = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	vec3 glow = mix(glow_color, dawn_color, dawn_level) * glow_energy * on * wob * mix(0.55, 1.0, smoothstep(0.0, 0.18, rim)) * (1.0 + dawn_boost * dawn_level);

	// near: dirt, and the sky at a flat view
	vec2 seat = vec2(at.x + at.z, at.y);
	float patches = nz_fbm2(seat * 5.0 + 3.0);
	float corners = 1.0 - smoothstep(0.0, 0.34, rim + (patches - 0.5) * 0.30);
	float dust = clamp(film + dirt * corners * corners + 0.12 * smoothstep(0.55, 0.85, nz_fbm2(seat * vec2(17.0, 3.0))), 0.0, 1.0);
	vec2 uneven = vec2(nz_value(seat * 7.0), nz_value(seat * 7.0 + 40.0)) - 0.5;
	float flat_view = 1.0 - clamp(abs(dot(normalize(NORMAL + vec3(uneven * wave, 0.0)), VIEW)) , 0.0, 1.0);
	float mirror = FRONT_FACING ? mirror_max * (0.05 + 0.95 * pow(flat_view, 4.0)) : 0.0;
	float near_alpha = 1.0 - (1.0 - dust) * (1.0 - mirror);
	float mirror_share = mirror / max(mirror + dust, 0.001);

	ALPHA = mix(near_alpha, 1.0, shut);
	ALBEDO = mix(dirt_color * (1.0 - mirror_share), mix(vec3(0.025, 0.035, 0.045), glow_color * 0.25, on), shut);
	ROUGHNESS = mix(0.45, mix(0.08, 0.8, on), shut);
	SPECULAR = mix(0.3, 0.5, shut);
	EMISSION = mix(sky_mirror * g_sky_water * mirror_share * (0.85 + 0.6 * uneven.x) + (FRONT_FACING ? glow * dirt_glow : vec3(0.0)), glow, shut);
}
