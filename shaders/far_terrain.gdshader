shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// The stand-in ground of terrain chunks the streamer has not loaded (src/world/dressing/far_terrain.gd), always far
// from the camera. It gives the colour and value of master_world's terrain without its detail textures: only the
// splat and control maps, the mean colour of each ground texture and the slow tonal drifts, then the far fog. The
// uniforms that share a name with master_world are copied from terrain_master.tres. Keep both in step.

#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/mud_tone.gdshaderinc"
#include "res://shaders/inc/road_map.gdshaderinc"
#include "res://shaders/inc/woodcut.gdshaderinc"
#include "res://shaders/far_fog.gdshaderinc"
#include "res://shaders/inc/far_canopy.gdshaderinc"

global uniform float g_wetness;
global uniform float g_time_of_day;
global uniform float g_shadow_level;

uniform sampler2D splat_map : filter_linear_mipmap, repeat_disable; // R mud, G forest floor, B rock, A cobble
uniform vec2 splat_origin = vec2(-512.0, -512.0);
uniform float splat_size = 1024.0;
uniform vec4 layer_gain = vec4(1.0);
uniform vec3 road_color : source_color = vec3(0.19, 0.118, 0.062);
uniform vec3 grass_color : source_color = vec3(0.150, 0.175, 0.062);
uniform vec3 scree_color : source_color = vec3(0.230, 0.205, 0.160);
uniform vec3 forest_color : source_color = vec3(0.050, 0.062, 0.038);
uniform float saturation : hint_range(0.0, 1.5) = 0.55;
uniform float value_gain : hint_range(0.0, 3.0) = 1.0;
uniform float ground_macro : hint_range(0.0, 1.0) = 0.6;
uniform float porosity : hint_range(0.0, 1.0) = 1.0;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform vec2 far_hill_dist = vec2(80.0, 170.0);
uniform vec2 far_hill_radius = vec2(90.0, 130.0);
uniform vec2 far_hill_slope = vec2(0.04, 0.14);
uniform float far_hill_floor = 1.3;
uniform vec3 far_hill_rock = vec3(0.34, 0.36, 0.32);
uniform vec4 far_edge_a = vec4(-128.0, -128.0, 256.0, 320.0);
uniform vec4 far_edge_b = vec4(-64.0, 260.0, 64.0, 512.0);
uniform vec2 far_edge_m = vec2(25.0, 70.0);
uniform vec2 far_edge_dist = vec2(40.0, 90.0);
uniform vec2 far_fog_radius = vec2(70.0, 90.0);
// Mean linear colour of the ground textures (tex_mud, tex_forest_floor, tex_rock) and their mean occlusion.
uniform vec3 mud_mean = vec3(0.155, 0.108, 0.064);
uniform vec3 forest_mean = vec3(0.265, 0.235, 0.125);
uniform vec3 rock_mean = vec3(0.068, 0.066, 0.030);
uniform vec3 litter_mean = vec3(0.115, 0.066, 0.030);
uniform vec3 ao_mean = vec3(0.59, 0.48, 0.96);       // mud, forest floor, rock
uniform float road_gain = 0.8;
uniform float road_roughness = 0.3;                  // the wet ruts catch the sky
uniform float grunge_gain = 0.94;                    // the damp stains' share
uniform float match_gain = 1.03;                     // trims the value to the real chunks'

varying vec3 v_world_pos;
varying vec3 v_world_n;
varying float v_gloss;   // share of a light's mirror this pixel keeps: none where it is drawn as the backdrop

// How near a point is to the edge of the terrain, 1 at it and 0 well inside.
float far_edge_k(vec2 xz) {
	vec2 in_a = min(xz - far_edge_a.xy, far_edge_a.zw - xz);
	vec2 in_b = min(xz - far_edge_b.xy, far_edge_b.zw - xz);
	return 1.0 - smoothstep(far_edge_m.x, far_edge_m.y, max(min(in_a.x, in_a.y), min(in_b.x, in_b.y)));
}

// How far off a point counts as, 0 near and 1 far. Sooner at the terrain's edge: a corner of it 130 m away stood out as a
// pale slab against the backdrop, which is far land at any distance.
float far_hill_near(float dist, float edge_k) {
	vec2 band = mix(far_hill_dist, far_edge_dist, edge_k);
	return smoothstep(band.x, band.y, dist);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float dist = length(VERTEX);
	vec2 xz = v_world_pos.xz;
	vec3 Ng = normalize(v_world_n);
	vec2 uv = (xz - splat_origin) / splat_size;
	vec4 sw = texture(splat_map, uv);
	sw /= max(sw.r + sw.g + sw.b + sw.a, 0.0001);
	float day_k = mud_day_k(g_time_of_day);
	vec4 ctl = road_texel(uv, day_k);
	float road_k = (1.0 - smoothstep(-0.45, 0.55, ctl.r * 8.0 - 3.0)) * step(0.01, ctl.g);
	// VIS-16: the road maps break up along stretches of the road (and a track 1 m wide falls between far pixels), so the
	// stand-in also takes the splat's own track, whole and unbroken, where the control map knows a road nearby
	road_k = max(road_k, smoothstep(0.35, 0.75, sw.r) * (1.0 - smoothstep(2.0, 3.5, ctl.r * 8.0 - 3.0)));
	float meadow = clamp(ctl.b + (nz_fbm2(xz * 0.045) - 0.5) * 0.5, 0.0, 1.0);
	sw = mix(sw, vec4(1.0, 0.0, 0.0, 0.0), road_k);
	float steep = 1.0 - smoothstep(0.62, 0.82, Ng.y);
	float rock_w = clamp(sw.b + steep * (1.0 - sw.b), 0.0, 1.0);
	sw.rga *= (1.0 - rock_w) / max(1.0 - sw.b, 0.0001);
	sw.b = rock_w;

	vec3 ground = mix(mix(scree_color, grass_color, meadow), forest_color, ctl.a);
	float edge_k = far_edge_k(xz);
	float hill_near = far_hill_near(dist, edge_k);
	float hill_k = hill_near * smoothstep(far_hill_radius.x, far_hill_radius.y, length(xz))
			* max(smoothstep(far_hill_slope.x, far_hill_slope.y, 1.0 - Ng.y), edge_k) * (1.0 - road_k);
	ground = mix(ground, forest_color * far_hill_floor, hill_k);

	// the packed earth of a track is paler than the floor around it
	vec3 mud = mix(mud_mean * layer_gain.x, road_color, 0.85) * (1.0 + road_gain * road_k);
	vec3 floor_c = mix(forest_mean * layer_gain.y, ground, 0.88);
	floor_c = mix(floor_c, litter_mean, 0.1);
	vec3 rock = rock_mean * layer_gain.z * mix(vec3(1.0), far_hill_rock, hill_k);
	// (the cobble layer is the village's, and the village never unloads)
	vec3 albedo = mud * sw.r + floor_c * (sw.g + sw.a) + rock * sw.b;
	float m1 = nz_fbm2(xz * 0.021 + 5.3) - 0.5;
	float m2 = nz_fbm2(xz * 0.0057 + 9.1) - 0.5;
	albedo *= (1.0 + ground_macro * (m1 * 0.9 + m2 * 0.8) * (1.0 - 0.5 * road_k)) * grunge_gain * match_gain;
	float sat = saturation * (1.0 - 0.1 * clamp(g_shadow_level - 3.0, 0.0, 3.0));
	albedo = mix(vec3(dot(albedo, vec3(0.2126, 0.7152, 0.0722))), albedo, sat) * value_gain;
	float wet = clamp(g_wetness * porosity, 0.0, 1.0);

	// the tracks are churned mud (master_world, MOOD-6): one even dark tone by day; by night they are as before
	float mire = road_k;
	albedo = mix(albedo, vec3(mire_tone * (1.0 + mire_tone_rain * smoothstep(0.72, 1.0, g_wetness))), mire_even * mire * day_k);
	albedo = max(albedo, vec3(mire_floor * mire * day_k));
	albedo *= mix(1.0, mix(0.5, mix(0.75, 1.0, mire), day_k), wet);   // as master_world: wet ground darker, not black
	albedo *= mix(1.0, mire_day_tone, day_k * mire);

	float far_w = hill_near * smoothstep(far_fog_radius.x, far_fog_radius.y, length(xz));
	float far_wood = far_w * edge_k * (1.0 - road_k);    // the terrain's edge is drawn as the backdrop beyond it
	albedo = mix(albedo, far_canopy(v_world_pos), far_wood);
	vec3 far_albedo = albedo;
	vec3 far_em = far_fog(dist, (INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).y, v_world_pos, far_mist_ground_share(Ng.y), far_albedo);
	ALBEDO = mix(albedo, far_albedo, far_w);
	EMISSION = far_em * far_w;
	ROUGHNESS = mix(mix(mix(0.9, road_roughness, road_k), mire_roughness, road_k * 0.8 * day_k) * (1.0 - 0.35 * wet), 1.0, far_wood);
	SPECULAR = mix(specular * (1.0 - mix(0.5, 0.9, day_k) * wet), 0.5, far_wood);
	v_gloss = (1.0 - far_wood);
	AO = mix(dot(sw.rgb + vec3(0.0, sw.a, 0.0), ao_mean), 1.0, far_wood);
	AO_LIGHT_AFFECT = 0.6;
	v_hatch = vec4(0.0);
}

void light() {
	vec3 mirrored = vec3(0.0);
	woodcut_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION, ALBEDO, ROUGHNESS, METALLIC, SPECULAR_AMOUNT,
			LIGHT_IS_DIRECTIONAL, v_hatch, DIFFUSE_LIGHT, mirrored);
	SPECULAR_LIGHT += mirrored * v_gloss;
}
