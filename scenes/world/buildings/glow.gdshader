shader_type spatial;
render_mode cull_back, shadows_disabled;

#include "res://shaders/inc/noise.gdshaderinc"

// Lit windows and the forge mouth (M1-10). A pane is dark glass by day and glows after dusk. The hour is not read
// here: NightLights (src/world/night_lights.gd, curve content/world/night_lights.tres) sets `night_level` on the
// place's Glow mesh, so each building lights up at its own moment. always_on = 1 keeps it burning (forge fire).

// The baked "Glow" mesh also carries master_world surfaces (lantern iron, VIS-10), and instance uniforms of all the
// shaders on one instance share numbered slots: master_world takes 0 to 4 (blood_amount is 0), so night_level says 5.
// Left at 0 it read the iron as blood. tests/unit/render/test_instance_slots.gd checks every scene.
instance uniform float night_level : hint_range(0.0, 1.0), instance_index(5) = 0.0;

uniform vec3 glow_color : source_color = vec3(1.0, 0.6, 0.24);
uniform float glow_energy = 2.6;
uniform float always_on = 0.0;
uniform float flicker = 0.12;
// VIS-24: the forge mouth is a bed of coals, not an even pane: glowing lumps with dark gaps, hottest low down.
uniform float coals = 0.0;
uniform vec2 coals_size = vec2(0.9, 0.5);    // the bed of coals in metres, so that the lumps stay round
uniform float soot_width = 0.07;             // the pane is this much larger all round: soot on the stones, ragged
uniform float hold_time = -1.0;              // MOOD-17: the flame's time held still for captures when 0 or more
varying float flame_seat;                    // from the world position, so that no two windows move in step
// Through the pale dawn fog a half-lit pane washed out to a dull mauve: at dawn the panes burn brighter (MOOD-1).
// How much of dawn it is comes from NightLights too (`dawn_level`, slot 6).
instance uniform float dawn_level : hint_range(0.0, 1.0), instance_index(6) = 0.0;
uniform float dawn_boost = 3.0;
uniform vec3 dawn_color : source_color = vec3(1.0, 0.64, 0.1);   // the fog greys and reddens a half-lit pane: ask for a deeper yellow

// The bell storey of the church tower: a sheet behind the open arches, lit from the lamp under the bell and dying away round it.
// By day it is not there and one looks through the arches.
uniform float open_air = 0.0;

void vertex() {
	flame_seat = dot((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, vec3(0.73, 0.37, 0.61));
}

void fragment() {
	float on = max(night_level, always_on);
	float now = hold_time >= 0.0 ? hold_time : TIME;
	// calm behind the pane (MOOD-17): slow uneven noise, no beat
	float wob = 1.0 + flicker * (nz_value(vec2(now * 1.6 + flame_seat * 1.7, UV.x * 1.5)) + nz_value(vec2(now * 0.7 + 31.0 + flame_seat, UV.y * 1.5)) - 1.0);
	float edge = smoothstep(0.0, 0.18, min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y)));
	vec3 dark = vec3(0.025, 0.035, 0.045);
	ALBEDO = mix(dark, glow_color * 0.25, on);
	ROUGHNESS = mix(0.08, 0.8, on);
	EMISSION = mix(glow_color, dawn_color, dawn_level) * glow_energy * on * wob * mix(0.55, 1.0, edge) * (1.0 + dawn_boost * dawn_level);
	if (open_air > 0.5) {
		if (on < 0.02) {
			discard;
		}
		ALBEDO = vec3(0.0);    // the lamp before it would burn it out to grey
		SPECULAR = 0.0;
		EMISSION *= mix(1.0, 0.6, smoothstep(0.1, 0.7, length((UV - vec2(0.5, 0.56)) * vec2(1.0, 1.15))));
		EMISSION *= mix(0.72, 1.08, nz_fbm2(UV * vec2(5.0, 6.0) + 11.0));    // uneven like a limewashed wall
	}
	if (coals > 0.5) {
		vec2 p = (UV - 0.5) * (coals_size + 2.0 * soot_width);
		vec2 bed = p / coals_size + 0.5;    // 0-1 over the bed; bed.y runs down it
		float out_m = length(max(abs(p) - 0.5 * coals_size, vec2(0.0)));
		if (out_m > soot_width * smoothstep(0.2, 0.75, nz_fbm2(p * 16.0 + 3.0))) {
			discard;    // the stones show
		}
		float heat = smoothstep(0.1, 0.8, bed.y + (nz_fbm2(p * 7.0) - 0.5) * 0.7);
		float lump = smoothstep(0.44, 0.66, nz_fbm2(p * 24.0 + 7.0));
		float pulse = 0.55 + 0.45 * nz_value(p * 9.0 + vec2(now * 0.5, now * 0.31)) + 0.25 * (nz_value(vec2(now * 0.8, 3.0)) - 0.5);   // coals breathe
		float inside = smoothstep(0.0, 0.18, min(min(bed.x, 1.0 - bed.x), min(bed.y, 1.0 - bed.y)));
		float e = lump * heat * pulse * inside;
		vec3 hot = mix(glow_color, vec3(1.0, 0.44, 0.09), smoothstep(0.55, 0.9, e));    // never white: the grade greys past orange
		ALBEDO = vec3(0.0015);    // soot: the lamp in front of the mouth finds nothing to light
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		EMISSION = hot * glow_energy * on * wob * (e * e + 0.04 * heat * inside);
	}
}
