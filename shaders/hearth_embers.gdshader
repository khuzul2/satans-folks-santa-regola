// hearth_embers: a bed of dark ash and broken embers (art-direction.md 10). Put it on a subdivided BoxMesh laid flat.
// Mostly grey-black charcoal; small irregular glowing cracks and spots pulse, hottest under the logs (centre line of the
// bed) and fading to cold grey at the edges. Nothing is a uniform bright area.
shader_type spatial;
render_mode cull_back, shadows_disabled;

#include "res://shaders/inc/noise.gdshaderinc"

group_uniforms embers;
uniform vec2 half_extent = vec2(0.21, 0.5);               // bed half size (x across, z along), metres
uniform vec3 ash_color : source_color = vec3(0.075, 0.07, 0.065);
uniform vec3 char_color : source_color = vec3(0.022, 0.018, 0.016);
uniform vec3 hot_color : source_color = vec3(1.0, 0.30, 0.06);
uniform vec3 core_color : source_color = vec3(1.0, 0.62, 0.22);
uniform float glow : hint_range(0.0, 6.0) = 3.2;
uniform float pulse_speed : hint_range(0.0, 6.0) = 1.3;
uniform float grain : hint_range(0.0, 1.0) = 0.0;         // how uneven the ash is: crumbs, pale flakes, dark hollows
group_uniforms;
instance uniform float ember_phase = 0.0;

varying vec3 v_pos;

void vertex() {
	v_pos = VERTEX;
	// Heap the coals: a lumpy surface, so the lantern light catches facets rather than a plane.
	float lump = nz_fbm2(VERTEX.xz * 22.0) - 0.5;
	VERTEX.y += lump * 0.05 * step(0.0, VERTEX.y);
}

void fragment() {
	vec2 p = v_pos.xz;
	vec2 q = p / half_extent;                            // -1..1 over the bed
	// Edge falloff is irregular (noise warps the rim), so no straight bright edge exists.
	float warp = (nz_fbm2(p * 14.0 + 3.0) - 0.5) * 0.5;
	float across = clamp(1.0 - pow(abs(q.x) + warp, 2.2), 0.0, 1.0);
	float along = clamp(1.0 - pow(abs(q.y) + warp * 0.8, 3.0), 0.0, 1.0);
	float heat = across * along;                         // hottest under the logs
	// Cracks: thin bands where a low-frequency noise crosses a level, broken up by a second one.
	float n1 = nz_fbm2(p * 38.0);
	float crack = 1.0 - smoothstep(0.0, 0.1, abs(n1 - 0.5));
	float spots = smoothstep(0.76, 0.9, nz_fbm2(p * 55.0 + 11.0));
	float broken = smoothstep(0.35, 0.65, nz_fbm2(p * 17.0 + 5.0));
	float cell = clamp(crack * broken + spots, 0.0, 1.0);
	float ph = ember_phase * 17.0;
	float pulse = 0.55 + 0.45 * sin(TIME * pulse_speed + ph + nz_value(p * 30.0) * 12.0);
	float e = cell * heat * heat * pulse;
	float hot = smoothstep(0.55, 1.0, e);
	vec3 emit = mix(hot_color, core_color, hot) * e * glow;
	float ashy = smoothstep(0.0, 0.7, heat);
	vec3 base = mix(ash_color, char_color, ashy * (0.5 + 0.5 * n1));
	float crumbs = nz_fbm2(p * 150.0 + 23.0) * 0.6 + nz_fbm2(p * 46.0 + 31.0) * 0.4;
	base *= mix(1.0, 0.25 + 2.6 * crumbs * crumbs + 0.9 * smoothstep(0.80, 0.92, nz_value(p * 210.0)), grain);
	ALBEDO = base;
	ROUGHNESS = 0.95;
	EMISSION = emit;
}
