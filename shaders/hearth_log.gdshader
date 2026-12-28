// hearth_log: the split logs on the inn's fire and the beam over it (tools/forge/hearth/build.py). COLOR.r is the tone the forge painted:
// 0.5 bare wood, near 0 charred through. Where the wood is black it breaks into small blocks whose cracks glow, most on the side over the coals.
shader_type spatial;
render_mode cull_back;

#include "res://shaders/inc/noise.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.42, 0.38, 0.34);
uniform vec3 char_color : source_color = vec3(0.030, 0.026, 0.024);
uniform vec3 ash_color : source_color = vec3(0.34, 0.33, 0.32);
uniform vec3 hot_color : source_color = vec3(1.0, 0.33, 0.05);
uniform float glow : hint_range(0.0, 6.0) = 2.6;
uniform float pulse_speed : hint_range(0.0, 6.0) = 0.9;
uniform float tile_metres = 0.55;
uniform float charring : hint_range(0.0, 1.0) = 1.0;      // 0: only sooty, nothing burnt or alight (the beam)
instance uniform float ember_phase = 0.0;

varying vec3 v_pos;
varying vec3 v_nrm;

// Charcoal's blocks: x how far a place is from the nearest crack between two of them (0 in it), y the block's own number.
vec2 blocks(vec2 p) {
	vec2 cell = floor(p);
	float first = 9.0;
	float second = 9.0;
	float own = 0.0;
	for (int k = 0; k < 9; k++) {
		vec2 at = cell + vec2(float(k % 3), float(k / 3)) - 1.0;
		float a = nz_hash21(at);
		float d = distance(p, at + 0.5 + 0.38 * (vec2(a, nz_hash21(at + 37.0)) * 2.0 - 1.0));
		own = d < first ? a : own;
		second = min(max(d, first), second);
		first = min(d, first);
	}
	return vec2(second - first, own);
}

void vertex() {
	v_pos = VERTEX;
	v_nrm = NORMAL;
}

void fragment() {
	float flat_way = abs(v_nrm.y) * abs(v_nrm.y);
	vec2 side = v_pos.zy / tile_metres;
	vec2 top = v_pos.zx / tile_metres;
	vec3 wood = mix(texture(albedo_tex, side.yx).rgb, texture(albedo_tex, top.yx).rgb, flat_way) * tint;
	float tone = COLOR.r * 2.0;
	vec2 p = mix(v_pos.zy, v_pos.zx, step(0.5, flat_way));
	float burnt = smoothstep(0.62, 0.30, tone + (nz_fbm2(p * 26.0) - 0.5) * 0.30) * charring;
	// charcoal breaks into blocks: thin dark lines, some of them alight
	vec2 coal = burnt > 0.0 ? blocks(p * vec2(38.0, 54.0) + (nz_fbm2(p * 60.0) - 0.5) * 0.5) : vec2(1.0, 0.5);
	float crack = 1.0 - smoothstep(0.02, 0.16, coal.x);
	float under = smoothstep(0.35, -0.75, v_nrm.y);
	float bed = smoothstep(0.38, 0.70, nz_fbm2(p * 9.0 + 9.0) + 0.34 * under - 0.10);        // where the fire has got in
	float alight = burnt * bed * (crack * (0.35 + 0.65 * coal.y) + 0.10 * under);
	float pulse = 0.60 + 0.40 * sin(TIME * pulse_speed + ember_phase * 17.0 + nz_value(p * 14.0) * 12.0);
	float dusty = charring * smoothstep(0.62, 0.95, tone) * smoothstep(0.55, 0.9, v_nrm.y) * (1.0 - smoothstep(0.95, 1.02, tone));
	vec3 base = mix(wood * tone, char_color * (0.5 + 1.1 * coal.y) * (1.0 - 0.6 * crack), burnt);
	ALBEDO = mix(base, ash_color, dusty * 0.7);
	ROUGHNESS = mix(0.92, 0.70, burnt);
	SPECULAR = 0.3;
	EMISSION = hot_color * alight * pulse * glow * (0.35 + 0.65 * under);
}
