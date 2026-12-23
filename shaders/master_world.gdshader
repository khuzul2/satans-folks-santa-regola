// master_world: the one opaque world surface shader (art-direction.md 3). See shaders/README.md for the uniforms.
// Modes: UV or triplanar texturing (world or object space) and a four-layer splat mode for terrain.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/puddle.gdshaderinc"
#include "res://shaders/inc/woodcut.gdshaderinc"
#include "res://shaders/inc/blood.gdshaderinc"
#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/far_fog.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
// Held weapons: x = object-space y of the tip, y = length of the piece along y (0 = no zone: the whole surface may take blood).
// Blood starts at the tip and creeps down the piece, never past ~50% of it (BloodFx sets this from the mesh bounds).
instance uniform vec2 blood_zone = vec2(0.0);

global uniform float g_wetness;
global uniform float g_time_of_day;
global uniform float g_shadow_level;

// ---- Base ------------------------------------------------------------------------------------------------
group_uniforms base;
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metallic_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float saturation : hint_range(0.0, 1.5) = 0.55;
uniform float value_gain : hint_range(0.0, 3.0) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;   // multiplies roughness_tex
uniform float metallic : hint_range(0.0, 1.0) = 0.0;    // multiplies metallic_tex
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform float vm_env_gain : hint_range(0.0, 1.0) = 1.0;     // P3-I: share of the viewmodel's studio reflection a metal takes (dark worn steel and forged iron take little)
uniform float roughness_min : hint_range(0.0, 1.0) = 0.0;  // floor of the final roughness: roofs and stone must not glitter
uniform float wet_albedo_day : hint_range(0.0, 1.0) = 0.75;  // albedo of a soaked surface by day (night: 0.5): at 0.5 wet mud was crushed to black (MOOD-5)
uniform float wet_spec_cut : hint_range(0.0, 1.0) = 0.9;  // share of its gloss wet ground loses by day: it mirrored the pale sky white (MOOD-5); night keeps half, puddles their own mirror
uniform vec3 emission_color : source_color = vec3(0.0);    // embers, lit wax: warm and reserved (AD 2.1)
uniform float emission_energy : hint_range(0.0, 16.0) = 1.0;
uniform float normal_scale : hint_range(0.0, 2.0) = 1.0;
uniform float ao_strength : hint_range(0.0, 1.0) = 1.0;
uniform vec3 uv_scale = vec3(1.0, 1.0, 1.0);
uniform vec3 uv_offset = vec3(0.0);
uniform float macro_variation : hint_range(0.0, 1.0) = 0.2; // slow brightness drift that hides tiling
group_uniforms;

// ---- Triplanar -------------------------------------------------------------------------------------------
group_uniforms triplanar;
uniform bool use_triplanar = false;
uniform bool triplanar_object_space = false; // true for anything that moves: doors, weapons, animals
uniform float tile_metres : hint_range(0.1, 32.0) = 2.0;
uniform float blend_sharpness : hint_range(1.0, 16.0) = 4.0;
group_uniforms;

// ---- Wetness and grime -----------------------------------------------------------------------------------
group_uniforms wetness;
uniform float porosity : hint_range(0.0, 1.0) = 1.0;
uniform float puddle_amount : hint_range(0.0, 1.0) = 1.0;
// Standing water reads by its crisp edge, its dark body and a mirrored sky that only shows at a shallow view (VIS-3).
// Where it stands: shaders/inc/puddle.gdshaderinc, shared with the rain rings.
uniform float puddle_edge : hint_range(0.005, 0.2) = 0.02;     // width of the water line, in noise units (never under one pixel)
uniform float puddle_body : hint_range(0.0, 1.0) = 0.16;       // share of the ground colour seen through the water by day
uniform float puddle_body_night : hint_range(0.0, 1.0) = 0.24; // the same by night
uniform float puddle_roughness : hint_range(0.0, 1.0) = 0.05;
uniform vec3 puddle_sky_day = vec3(0.020, 0.023, 0.027);       // linear: the overcast sky in the water by day
uniform float puddle_sky_cobble = 2.3;                          // the sky in puddles on terrain cobbles by day: the square's water vanished among the wet stones (the road stays)
uniform vec3 puddle_sky_low = vec3(0.0215, 0.020, 0.025);       // linear: the dim sky of dawn and dusk (their exposure multiplies it)
uniform float puddle_sky_underfoot : hint_range(0.0, 1.0) = 0.20; // share of the sky mirrored looking straight down
uniform float puddle_sky_power : hint_range(0.5, 4.0) = 1.7;   // how late the mirrored sky comes in toward a grazing view
uniform float puddle_treeline : hint_range(0.0, 1.0) = 0.5;    // sky lost in far puddles, which mirror the dark houses and hills instead
uniform float puddle_treeline_start : hint_range(0.3, 0.9) = 0.55; // grazing factor where that loss begins
// share of the day's mirrored sky left from 18 h: dusk's exposure (about 2.9) would otherwise turn the water pale
uniform float puddle_sky_evening : hint_range(0.0, 1.0) = 0.45;
uniform float puddle_line : hint_range(0.0, 1.0) = 0.35;       // lit water line inside the edge, as a share of the sky colour
uniform float puddle_line_width : hint_range(1.0, 8.0) = 3.0;  // its width, in edge widths
uniform float puddle_line_metres = 0.035;                       // and never wider than this on the ground, where the noise runs flat
uniform float puddle_line_probe = 0.12;                         // metres inward that must still be water for the line to show
uniform float puddle_ripple : hint_range(0.0, 1.0) = 0.35;     // how much the ripples break up the mirrored sky
uniform float puddle_ripple_scale = 1.7;                        // ripples per metre
uniform vec2 puddle_ripple_drift = vec2(0.05, 0.02);           // noise cycles per second, as water.gdshader drifts
group_uniforms;
group_uniforms grime;
uniform float mud_line_height = 0.0;   // metres above ground_y; 0 = off
uniform float mud_line_noise = 0.25;
uniform vec3 mud_color : source_color = vec3(0.0423, 0.0284, 0.0194); // wet mud #3A2F26 (linear)
uniform float soot_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 soot_color : source_color = vec3(0.0130, 0.0116, 0.0122);
group_uniforms;
instance uniform float ground_y = 0.0; // world height of the ground at this object (mud line)

// ---- Splat mode (terrain) --------------------------------------------------------------------------------
group_uniforms splat;
uniform bool splat_mode = false;
uniform sampler2D splat_map : filter_linear_mipmap, repeat_disable; // R mud, G forest floor, B rock, A cobble
uniform vec2 splat_origin = vec2(-512.0, -512.0);
uniform float splat_size = 1024.0;
uniform vec4 splat_tile = vec4(3.0, 3.5, 5.0, 2.2);   // metres per tile: mud, forest floor, rock, cobble
uniform vec4 layer_gain = vec4(1.0);   // brightness per layer: mud, forest floor, rock, cobble
uniform float splat_warp = 2.5;        // metres of noise warp on the splat lookup: ragged layer borders
uniform float splat_height_contrast : hint_range(0.01, 1.0) = 0.4;
// Ground control map (content_src/world/splat.py): R signed distance to the road edge (m + 3) / 8, G road half width / 4,
// B meadow share, A forest share. The tints below turn the texture sets into the valley's ground: wet rutted road,
// alpine meadow, bare scree and dark needle floor. Textures keep the detail, the tint carries hue and value.
uniform bool use_ctl = false;
uniform sampler2D ground_ctl : filter_linear, repeat_disable;
uniform vec3 road_color : source_color = vec3(0.19, 0.118, 0.062);      // packed earth track: clearly lighter than the needle floor (PM1-F4)
uniform vec3 grass_color : source_color = vec3(0.150, 0.175, 0.062);    // alpine meadow, desaturated
uniform vec3 scree_color : source_color = vec3(0.230, 0.205, 0.160);    // dry earth and gravel
uniform vec3 forest_color : source_color = vec3(0.050, 0.062, 0.038);   // pine black-green floor
uniform vec4 layer_ref = vec4(0.11, 0.24, 0.1, 0.25);                   // mean linear luma of each ground texture
// The far hillsides read as forest floor, like the backdrop beyond the terrain's edge (not as pale meadow).
uniform vec2 far_hill_dist = vec2(80.0, 170.0);        // camera distance: the blend starts, is complete
uniform vec2 far_hill_radius = vec2(90.0, 130.0);      // distance from the well: never inside the village
uniform vec2 far_fog_radius = vec2(70.0, 90.0);         // the far fog starts closer: the valley floor past the houses too
uniform vec2 far_hill_slope = vec2(0.04, 0.14);        // 1 - normal.y: flat ground (roads, floor) stays
uniform float far_hill_floor = 1.3;                    // forest_color times this
uniform vec3 far_hill_rock = vec3(0.34, 0.36, 0.32);   // the rock layer darkened under the trees
// The terrain's rectangles (x0, z0, x1, z1; they overlap): near their edge even flat ground turns to forest floor,
// so that no line shows where the backdrop takes over.
uniform vec4 far_edge_a = vec4(-128.0, -128.0, 256.0, 320.0);
uniform vec4 far_edge_b = vec4(-64.0, 260.0, 64.0, 512.0);
uniform vec2 far_edge_m = vec2(25.0, 70.0);            // metres inside the edge: full blend, none
uniform float sheen_energy : hint_range(0.0, 0.4) = 0.11;               // night moon sheen of the ruts and verge
uniform float rut_depth : hint_range(0.0, 1.0) = 0.55;
uniform float ground_macro : hint_range(0.0, 1.0) = 0.6;                // tonal drift over tens of metres: hides tiling
uniform sampler2D tex_mud_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_forest_floor_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_forest_floor_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_forest_floor_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_forest_floor_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cobble_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cobble_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cobble_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cobble_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
group_uniforms;

// ---- Worn: anti-tiling and "used and dirty" (PM1-L1) -----------------------------------------------------
group_uniforms worn;
uniform bool stochastic = true;                                  // hex-tiled albedo on ground layers and triplanar surfaces: no visible repeat
uniform float grime_amount : hint_range(0.0, 1.0) = 0.6;         // 0 = clean; stains, streaks, soot under ceilings, crevice dirt, scuffed floors
uniform float rough_floor : hint_range(0.0, 1.0) = 0.5;          // weakest roughness a grimy surface may keep: nothing indoors shines
uniform float ground_grunge : hint_range(0.0, 1.0) = 0.8;        // terrain: mud, litter and gravel patches, damp stains, dirt in the cobbles
uniform float cobble_grime : hint_range(0.0, 1.0) = 0.85;        // PM1-R2-G: the plaza is trodden, wet and fouled: dark stones, mud in the joints, worn paths, stalls' straw and dung
uniform vec2 plaza_center = vec2(0.0, 0.0);                      // world xz of the square: worn paths run through it, the well stands in it
uniform float plaza_well_radius = 4.5;                           // metres of trampled wet mud around the well
// MOOD-6: the square has gone to mud. Cobbles surface only in patches, carts have cut it up, and water stands in the
// hollows and ruts of the square and the lanes even on a dry day. A cobbled yard is left before the inn.
uniform float mud_cover : hint_range(0.0, 1.0) = 1.0;            // share of the cobbles under mud between the patches that show (below 1 every
                                                                  // muddy pixel pays for the stone layer too)
uniform float cobble_patch = 0.67;                                // noise level above which stones show (higher = fewer)
uniform float cobble_patch_scale = 0.32;                          // patches per metre
uniform vec4 inn_yard = vec4(12.2, 96.8, 4.5, 8.0);              // world x, z of the inn's cobbled yard, its core and outer radius (m)
uniform vec4 cart_track_0 = vec4(0.0, 25.0, -2.0, 6.0);          // cart tracks across the square: from x, z to x, z
uniform vec4 cart_track_1 = vec4(-2.0, 6.0, 7.0, -5.0);
uniform vec4 cart_track_2 = vec4(7.0, -5.0, 0.5, -24.0);
uniform vec4 cart_track_3 = vec4(-2.0, 6.0, -22.0, 9.0);
uniform vec4 cart_track_4 = vec4(3.0, 0.0, 23.0, 20.0);
uniform float cart_gauge = 0.75;                                  // half the track gauge (m)
uniform float cart_rut_width = 0.2;
uniform float cart_rut_night : hint_range(0.0, 1.0) = 0.35;       // share of the cart tracks' depth seen on a dry night: full, they lie as ruled black lines
uniform float mire_day_tone : hint_range(0.5, 2.0) = 1.28;          // damp mud by day, lifted so its clods, ruts and ridges read between the pools
uniform float mire_wet_albedo_day : hint_range(0.5, 1.2) = 1.0;   // churned mud is dark already: rain must not crush it between the pools
uniform float mire_night_gain : hint_range(0.5, 4.0) = 2.45;       // dry nights keep their approved brightness: the square's mud is as light as the cobbles it replaced
uniform float mire_night_grey : hint_range(0.0, 1.0) = 0.7;      // and as grey, so the lantern lays no broader amber on it than on stone
uniform float yard_stone_darken : hint_range(0.0, 1.0) = 0.4;     // the square's last stones are wet and fouled too, by day
uniform float mire_rain_sheen = 1.5;                              // extra sheen on the clods in rain
uniform float mire_pool_night : hint_range(0.0, 1.0) = 0.12;      // how much of a dry day's pools stays on a dry night
uniform float mire_roughness : hint_range(0.05, 1.0) = 0.5;
uniform float mire_relief = 0.09;                                 // clods and ruts, metres of apparent height
uniform float mire_pool_scale = 0.45;                             // hollows per metre
uniform float mire_pool_dry = 0.66;                               // noise level above which water stands on a dry day (higher = less) ...
uniform float mire_pool_wet = 0.68;                               // ... and in full rain
uniform float mire_rain_level = 0.1;                           // rain water stands less widely on churned ground than on stone
uniform float mire_rut_water : hint_range(0.0, 0.5) = 0.17;       // ruts fill first
uniform float mire_sheen : hint_range(0.0, 2.0) = 1.0;            // soft sky sheen on wet clods, as a share of the puddles' sky
// standing water in the mud: a level mirror with a hard shore. Its share of the sky rises with the view's flatness
// (Fresnel): dark at your feet, a pale patch further off, with dark shapes where a roof or a body would stand in it
uniform vec3 mire_water_sky = vec3(0.110, 0.122, 0.135);         // linear: the pale sky as the water gives it back
uniform float mire_water_f0 : hint_range(0.0, 0.5) = 0.04;        // share mirrored looking straight down
uniform float mire_water_power : hint_range(1.0, 8.0) = 3.0;
uniform float mire_water_body : hint_range(0.0, 1.0) = 0.35;      // share of the mud's colour seen through the water
uniform float mire_skyline = 0.13;                                // how high (sine of the view's height) the dark shapes reach into the water
uniform float mire_night_rain_gain : hint_range(0.5, 4.0) = 1.12;  // rainy nights stay as bright as before the mud
uniform float road_night_gain : hint_range(0.5, 1.5) = 0.96;      // the full width of a track on a dry night: no brighter than the approved nights
uniform float road_night_sheen : hint_range(0.0, 1.0) = 0.3;       // share of the moon sheen on dry ruts
uniform float mire_foot : hint_range(0.0, 1.0) = 0.28;            // depth of the footprints trodden into the mud
group_uniforms;

varying vec3 v_world_pos;
varying vec3 v_world_n;
varying vec3 v_obj_pos;
varying vec3 v_obj_n;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_obj_pos = VERTEX;
	v_obj_n = NORMAL;
	UV = UV * uv_scale.xy + uv_offset.xy;
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}

// Triplanar sample of a sampler. dx, dy are derivatives of p computed in uniform control flow by the caller.
vec4 tri(sampler2D t, vec3 p, vec3 dx, vec3 dy, vec3 w, float s) {
	vec4 c = vec4(0.0);
	if (w.x > 0.0) {
		c += w.x * textureGrad(t, p.zy * s, dx.zy * s, dy.zy * s);
	}
	if (w.y > 0.0) {
		c += w.y * textureGrad(t, p.xz * s, dx.xz * s, dy.xz * s);
	}
	if (w.z > 0.0) {
		c += w.z * textureGrad(t, p.xy * s, dx.xy * s, dy.xy * s);
	}
	return c;
}

// Planar sample along the world Y axis (ground).
vec4 flat_y(sampler2D t, vec3 p, vec3 dx, vec3 dy, float s) {
	return textureGrad(t, p.xz * s, dx.xz * s, dy.xz * s);
}

// Triplanar normal map, UDN blend with sign fix, result in the space of n (world or object). depth scales the tilt.
vec3 tri_normal(sampler2D t, vec3 p, vec3 dx, vec3 dy, vec3 w, float s, vec3 n, float depth) {
	vec3 sg = vec3(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0, n.z >= 0.0 ? 1.0 : -1.0);
	vec3 acc = n;
	if (w.x > 0.0) {
		vec2 tn = (textureGrad(t, p.zy * s, dx.zy * s, dy.zy * s).xy * 2.0 - 1.0) * depth;
		acc += w.x * vec3(0.0, tn.y, tn.x * sg.x);
	}
	if (w.y > 0.0) {
		vec2 tn = (textureGrad(t, p.xz * s, dx.xz * s, dy.xz * s).xy * 2.0 - 1.0) * depth;
		acc += w.y * vec3(tn.x * sg.y, 0.0, tn.y);
	}
	if (w.z > 0.0) {
		vec2 tn = (textureGrad(t, p.xy * s, dx.xy * s, dy.xy * s).xy * 2.0 - 1.0) * depth;
		acc += w.z * vec3(tn.x * -sg.z, tn.y, 0.0);
	}
	return normalize(acc);
}

vec3 flat_y_normal(sampler2D t, vec3 p, vec3 dx, vec3 dy, float s, vec3 n, float depth) {
	vec2 tn = (textureGrad(t, p.xz * s, dx.xz * s, dy.xz * s).xy * 2.0 - 1.0) * depth;
	return normalize(n + vec3(tn.x, 0.0, tn.y));
}

// Second, rotated and rescaled albedo sample for the far field: breaks the repeat of the tile.
vec3 flat_y_far(sampler2D t, vec3 p, vec3 dx, vec3 dy, float s) {
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float s2 = s * 0.29;
	return textureGrad(t, r * p.xz * s2 + vec2(0.37, 0.11), r * dx.xz * s2, r * dy.xz * s2).rgb;
}


// Hex-grid stochastic sampling (Mikkelsen, "Practical Real-Time Hex-Tiling"): each of three overlapping hex cells gets its own random
// UV offset, so the texture never visibly repeats. Albedo only; normals keep the plain tile (their repeat is not readable).
vec2 st_hash2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

vec4 stoch(sampler2D t, vec2 uv, vec2 dx, vec2 dy) {
	vec2 g = uv * 3.4641016;
	vec2 sk = vec2(g.x, -0.57735027 * g.x + 1.1547005 * g.y);
	vec2 base = floor(sk);
	vec2 f = fract(sk);
	float fz = 1.0 - f.x - f.y;
	vec3 w;
	vec2 v1, v2, v3;
	if (fz > 0.0) {
		w = vec3(fz, f.y, f.x);
		v1 = base; v2 = base + vec2(0.0, 1.0); v3 = base + vec2(1.0, 0.0);
	} else {
		w = vec3(-fz, 1.0 - f.y, 1.0 - f.x);
		v1 = base + vec2(1.0, 1.0); v2 = base + vec2(1.0, 0.0); v3 = base + vec2(0.0, 1.0);
	}
	w = w * w;
	w /= w.x + w.y + w.z;
	vec4 c = w.x * textureGrad(t, uv + st_hash2(v1), dx, dy);
	c += w.y * textureGrad(t, uv + st_hash2(v2), dx, dy);
	c += w.z * textureGrad(t, uv + st_hash2(v3), dx, dy);
	return c;
}

// Stochastic sampling fades out with distance (it costs three taps per plane and a far tile repeat is hidden by the macro noise).
float st_fade(float dist) {
	return stochastic ? 1.0 - smoothstep(22.0, 45.0, dist) : 0.0;
}

// tri() for albedo: the dominant planes use the stochastic sampler up close.
vec4 tri_s(sampler2D t, vec3 p, vec3 dx, vec3 dy, vec3 w, float s) {
	vec4 c = vec4(0.0);
	if (w.x > 0.0) {
		c += w.x * stoch(t, p.zy * s, dx.zy * s, dy.zy * s);
	}
	if (w.y > 0.0) {
		c += w.y * stoch(t, p.xz * s, dx.xz * s, dy.xz * s);
	}
	if (w.z > 0.0) {
		c += w.z * stoch(t, p.xy * s, dx.xy * s, dy.xy * s);
	}
	return c;
}

vec4 tri_a(sampler2D t, vec3 p, vec3 dx, vec3 dy, vec3 w, float s, float k) {
	if (k <= 0.0) {
		return tri(t, p, dx, dy, w, s);
	}
	vec4 a = tri_s(t, p, dx, dy, w, s);
	return k >= 1.0 ? a : mix(tri(t, p, dx, dy, w, s), a, k);
}

vec4 flat_a(sampler2D t, vec3 p, vec3 dx, vec3 dy, float s, float k) {
	if (k <= 0.0) {
		return flat_y(t, p, dx, dy, s);
	}
	vec4 a = stoch(t, p.xz * s, dx.xz * s, dy.xz * s);
	return k >= 1.0 ? a : mix(flat_y(t, p, dx, dy, s), a, k);
}

// Normal of a ground layer through the same hex offsets (xy averaged: slightly softer, never repeats).
vec3 flat_y_normal_s(sampler2D t, vec3 p, vec3 dx, vec3 dy, float s, vec3 n, float depth, float k) {
	if (k <= 0.0) {
		return flat_y_normal(t, p, dx, dy, s, n, depth);
	}
	vec2 tn = (stoch(t, p.xz * s, dx.xz * s, dy.xz * s).xy * 2.0 - 1.0) * depth;
	vec3 a = normalize(n + vec3(tn.x, 0.0, tn.y));
	return k >= 1.0 ? a : mix(flat_y_normal(t, p, dx, dy, s, n, depth), a, k);
}

// Metres from p to the segment s (from xy to zw).
float seg_dist(vec2 p, vec4 s) {
	vec2 d = s.zw - s.xy;
	return distance(p, s.xy + d * clamp(dot(p - s.xy, d) / max(dot(d, d), 0.0001), 0.0, 1.0));
}

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Pull a texture sample toward a target colour while keeping its light/dark detail.
vec3 retint(vec3 c, vec3 target, float ref_luma, float k) {
	float rel = clamp(luma(c) / max(ref_luma, 0.001), 0.35, 2.4);
	return mix(c, target * rel, k);
}

void fragment() {
	float dist = length(VERTEX);
	float fade = woodcut_fade(dist);
	bool obj_space = use_triplanar && triplanar_object_space && !splat_mode;
	vec3 P = obj_space ? v_obj_pos : v_world_pos;
	vec3 Ng = normalize(obj_space ? v_obj_n : v_world_n);
	vec3 dPx = dFdx(P);
	vec3 dPy = dFdy(P);
	vec3 w3 = woodcut_weights(Ng, blend_sharpness);

	vec3 albedo;
	float rough;
	float metal = 0.0;
	float ao_v;
	vec3 n_world = v_world_n;     // final normal in world space when we compute it ourselves
	bool own_normal = false;
	float flat_k = 0.0;           // 0..1: how much the wet surface flattens the normal map
	float wet = clamp(g_wetness * porosity, 0.0, 1.0);
	float spec_k = 1.0;           // grime dulls the specular
	float cob_mud = 0.0;          // PM1-R2-G: wet mud on the plaza (rougher, damper), worn stone (smoother), straw/dung (dull)
	float cob_worn = 0.0;
	float cob_straw = 0.0;
	float plaza_mud = 0.0;        // MOOD-6: share of this ground that was cobble and is mud
	float day_k = smoothstep(5.2, 7.5, g_time_of_day) * (1.0 - smoothstep(18.0, 20.0, g_time_of_day));
	float mire = 0.0;             // MOOD-6: 0..1 how much this ground is churned mud (the square, the lanes)
	float mire_rut = 0.0;
	float mire_h = 0.0;           // its clods and ruts as apparent height, for the normal
	float mire_clod = 0.0;
	float foot = 0.0;             // a footprint in it
	float lip = 0.0;              // mud pushed up beside prints and wheel tracks: it catches the sky
	float earth_mud = 0.0;        // MOOD-6: the mud layer's share: bare earth by the lanes is dark too
	float road_w = 0.0;           // PM1-R5-R: 0..1 how much this pixel is gravel track (wet gravel darkens and glosses a little, never glares)
	float cobble_w = 0.0;   // terrain: share of this ground that is cobble
	float sheen_k = 0.0;          // night: wet ruts catch the moon and the sky (PM1-R2)

	if (splat_mode) {
		vec2 warp = vec2(nz_fbm2(v_world_pos.xz * 0.15), nz_fbm2(v_world_pos.xz * 0.15 + 31.0)) - 0.5;
		vec2 suv = (v_world_pos.xz + warp * 2.0 * splat_warp - splat_origin) / splat_size;
		vec4 sw = texture(splat_map, suv);
		sw /= max(sw.r + sw.g + sw.b + sw.a, 0.0001);
		float road_k = 0.0;
		float rut = 0.0;
		float meadow = 0.5;
		float forest_k = 0.0;
		float road_c = 0.0;     // 0 at the centre line, 1 at the edge
		if (use_ctl) {
			vec2 cuv = (v_world_pos.xz - splat_origin) / splat_size;
			vec4 ctl = texture(ground_ctl, cuv);
			float edge_m = ctl.r * 8.0 - 3.0 + (nz_fbm2(v_world_pos.xz * 1.1) - 0.5) * 0.7 + (nz_fbm2(v_world_pos.xz * 0.23 + 8.0) - 0.5) * 2.4 * ground_grunge;
			float half_w = max(ctl.g * 4.0, 0.5);
			road_k = (1.0 - smoothstep(-0.45, 0.55, edge_m)) * step(0.01, ctl.g);
			float dc = abs(edge_m + half_w);
			road_c = clamp(dc / half_w, 0.0, 1.0);
			float rw = 0.11 + 0.05 * half_w;
			float rp = 0.38 * half_w;
			rut = exp(-pow((dc - rp) / rw, 2.0)) * road_k * (0.75 + 0.5 * nz_value(v_world_pos.xz * 0.6));
			meadow = clamp(ctl.b + (nz_fbm2(v_world_pos.xz * 0.045) - 0.5) * 0.5, 0.0, 1.0);
			forest_k = ctl.a;
			sw = mix(sw, vec4(1.0, 0.0, 0.0, 0.0), road_k);
		}
		float cart_rut = 0.0;    // cart tracks across the square: dark and water-filled, without the road's moon sheen
		if (use_ctl) {
			vec2 xz = v_world_pos.xz;
			if (sw.a > 0.004) {
				float stones = smoothstep(cobble_patch - 0.06, cobble_patch + 0.06, nz_fbm2(xz * cobble_patch_scale + 13.0));
				plaza_mud = sw.a * mud_cover * (1.0 - stones);
				sw.r += plaza_mud;
				sw.a -= plaza_mud;
			}
			float yard = distance(xz, inn_yard.xy);
			yard = yard < inn_yard.w + 2.0 ? 1.0 - smoothstep(inn_yard.z, inn_yard.w, yard + (nz_value(xz * 0.7) - 0.5) * 3.0) : 0.0;
			if (yard > 0.0) {
				sw = mix(sw, vec4(0.0, 0.0, 0.0, 1.0), yard);
				road_k *= 1.0 - yard;
				rut *= 1.0 - yard;
				plaza_mud *= 1.0 - yard;
			}
			if (plaza_mud > 0.05 && dist < 32.0) {
				vec2 p = xz + (nz_value(xz * 0.17) - 0.5) * vec2(1.8, -1.8);   // no cart drives a ruled line
				float d = min(min(seg_dist(p, cart_track_0), seg_dist(p, cart_track_1)),
						min(seg_dist(p, cart_track_2), min(seg_dist(p, cart_track_3), seg_dist(p, cart_track_4))));
				float groove = exp(-pow((d - cart_gauge) / cart_rut_width, 2.0));
				float ridge = exp(-pow((abs(d - cart_gauge) - cart_rut_width * 1.7) / (cart_rut_width * 0.6), 2.0));
				// worn unevenly: a track fades out and comes back
				cart_rut = min(groove * smoothstep(0.1, 0.6, plaza_mud) * smoothstep(0.2, 0.7, nz_value(xz * 0.45 + 31.0)), 1.0)
						* mix(cart_rut_night, 1.0, max(day_k, g_wetness)) * (1.0 - smoothstep(22.0, 32.0, dist));
				lip = max(lip, ridge * smoothstep(0.1, 0.6, plaza_mud) * day_k * (1.0 - smoothstep(22.0, 32.0, dist)));
			}
			mire = max(plaza_mud, road_k);
			mire_rut = min(max(rut, cart_rut), 1.0);
			if (mire > 0.0) {
				mire_clod = nz_value(xz * 2.3);
				float grit = dist < 14.0 ? nz_value(xz * 6.1) * (1.0 - smoothstep(9.0, 14.0, dist)) : 0.0;
				mire_h = mire * (mire_clod * 0.7 + grit * 0.3 - mire_rut) * mire_relief;
			}
		}
		road_w = use_ctl ? road_k : 0.0;
		if (mire > 0.3 && dist < 16.0) {
			// footprints: most cells of a half-metre grid hold one, turned its own way, with a pushed-up lip
			vec2 q = v_world_pos.xz * 2.1;
			vec2 cell = floor(q);
			float r1 = nz_hash21(cell);
			if (r1 < 0.45) {
				float r2 = nz_hash21(cell + 19.0);
				vec2 c = fract(q) - 0.5 - (vec2(r2, fract(r2 * 7.3)) - 0.5) * 0.3;
				float an = r1 * 14.0;
				vec2 rc = vec2(c.x * cos(an) - c.y * sin(an), c.x * sin(an) + c.y * cos(an));
				float er = length(rc / (vec2(0.12, 0.25) * (0.8 + 0.5 * r2)));
				float fade_f = mire * (1.0 - smoothstep(10.0, 16.0, dist));
				foot = (1.0 - smoothstep(0.75, 1.05, er)) * fade_f;
				lip = max(lip, smoothstep(0.95, 1.15, er) * (1.0 - smoothstep(1.15, 1.45, er)) * fade_f * 0.7);
				mire_h -= foot * mire_foot * mire_relief * 0.6;
			}
		}
		vec4 ts = 1.0 / splat_tile;
		vec3 wr = woodcut_weights(Ng, 3.0);
		// pass 1: albedo and AO of the layers that matter, for the height blend
		float far_k = smoothstep(7.0, 28.0, dist) * 0.55;
		float stk = st_fade(dist);
		float nk = stochastic ? 1.0 - smoothstep(12.0, 28.0, dist) : 0.0;
		vec4 c0 = vec4(0.0), c1 = vec4(0.0), c2 = vec4(0.0), c3 = vec4(0.0);
		vec4 h = vec4(-1.0);
		float a0 = 1.0, a1 = 1.0, a2 = 1.0, a3 = 1.0;
		if (sw.r > 0.004) {
			// the square's mud takes one tap: its darkness and pools hide the repeat of the tile
			float mstk = stk * (1.0 - smoothstep(0.3, 0.7, plaza_mud));
			c0 = flat_a(tex_mud_albedo, v_world_pos, dPx, dPy, ts.x, mstk);
			if (mstk < 1.0 && plaza_mud < 0.7) {
				c0.rgb = mix(c0.rgb, flat_y_far(tex_mud_albedo, v_world_pos, dPx, dPy, ts.x), far_k * (1.0 - stk) * (1.0 - smoothstep(0.3, 0.7, plaza_mud)));
			}
			c0.rgb *= layer_gain.x;
			a0 = flat_y(tex_mud_ao, v_world_pos, dPx, dPy, ts.x).r;
			h.r = a0 * 0.6 + luma(c0.rgb) * 0.4;
		}
		if (sw.g > 0.004) {
			c1 = flat_a(tex_forest_floor_albedo, v_world_pos, dPx, dPy, ts.y, stk);
			if (stk < 1.0) {
				c1.rgb = mix(c1.rgb, flat_y_far(tex_forest_floor_albedo, v_world_pos, dPx, dPy, ts.y), far_k * (1.0 - stk));
			}
			c1.rgb *= layer_gain.y;
			a1 = flat_y(tex_forest_floor_ao, v_world_pos, dPx, dPy, ts.y).r;
			h.g = a1 * 0.6 + luma(c1.rgb) * 0.4;
		}
		// Rock: triplanar, and it also takes over where the ground is steep, whatever the splat says.
		float steep = 1.0 - smoothstep(0.62, 0.82, Ng.y);
		vec4 swr = sw;
		swr.b = clamp(sw.b + steep * (1.0 - sw.b), 0.0, 1.0);
		float keep = (1.0 - swr.b) / max(1.0 - sw.b, 0.0001);
		swr.rga *= keep;
		sw = swr;
		if (sw.b > 0.004) {
			c2 = tri_a(tex_rock_albedo, v_world_pos, dPx, dPy, wr, ts.z, stk);
			c2.rgb *= layer_gain.z;
			a2 = tri(tex_rock_ao, v_world_pos, dPx, dPy, wr, ts.z).r;
			h.b = a2 * 0.6 + luma(c2.rgb) * 0.4;
		}
		if (sw.a > 0.004) {
			c3 = flat_y(tex_cobble_albedo, v_world_pos, dPx, dPy, ts.w);   // plain: hex blending smears the stones
			c3.rgb = mix(c3.rgb, flat_y_far(tex_cobble_albedo, v_world_pos, dPx, dPy, ts.w), far_k * 0.5) * layer_gain.w;
			a3 = flat_y(tex_cobble_ao, v_world_pos, dPx, dPy, ts.w).r;
			h.a = a3 * 0.6 + luma(c3.rgb) * 0.4;
		}
		// A little noise on the weights so layer borders are not ruler-straight.
		float edge_n = nz_value(v_world_pos.xz * 0.7) - 0.5;
		vec4 hb = h + sw + edge_n * 0.25 * vec4(1.0);
		hb = mix(vec4(-4.0), hb, step(0.004, sw));
		float top = max(max(hb.r, hb.g), max(hb.b, hb.a));
		vec4 bw = max(hb - (top - splat_height_contrast), 0.0) * step(0.004, sw);
		bw /= max(bw.r + bw.g + bw.b + bw.a, 0.0001);
		cobble_w = bw.a;
		earth_mud = bw.r;
		if (use_ctl) {
			c0.rgb = retint(c0.rgb, road_color, layer_ref.x, 0.85);
			vec3 ground = mix(scree_color, grass_color, meadow);
			ground = mix(ground, forest_color, forest_k);
			vec2 xz = v_world_pos.xz;
			vec2 in_a = min(xz - far_edge_a.xy, far_edge_a.zw - xz);
			vec2 in_b = min(xz - far_edge_b.xy, far_edge_b.zw - xz);
			float edge_k = 1.0 - smoothstep(far_edge_m.x, far_edge_m.y, max(min(in_a.x, in_a.y), min(in_b.x, in_b.y)));
			float hill_k = smoothstep(far_hill_dist.x, far_hill_dist.y, dist)
					* smoothstep(far_hill_radius.x, far_hill_radius.y, length(v_world_pos.xz))
					* max(smoothstep(far_hill_slope.x, far_hill_slope.y, 1.0 - Ng.y), edge_k) * (1.0 - road_k);
			ground = mix(ground, forest_color * far_hill_floor, hill_k);
			c2.rgb *= mix(vec3(1.0), far_hill_rock, hill_k);
			c1.rgb = retint(c1.rgb, ground, layer_ref.y, 0.88);
			c2.rgb = retint(c2.rgb, mix(c2.rgb, scree_color * 0.8, 0.3), layer_ref.z, 0.0);
		}
		albedo = (c0.rgb * bw.r + c1.rgb * bw.g + c2.rgb * bw.b + c3.rgb * bw.a);
		ao_v = a0 * bw.r + a1 * bw.g + a2 * bw.b + a3 * bw.a;
		if (use_ctl) {
			// wet ruts, a grassy hump between them, a darker trodden edge
			albedo *= 1.0 - rut_depth * max(rut, cart_rut);
			float hump = (1.0 - smoothstep(0.0, 0.28, road_c)) * road_k * smoothstep(0.35, 0.7, nz_fbm2(v_world_pos.xz * 0.8));
			albedo = mix(albedo, grass_color * (0.7 + 0.6 * nz_value(v_world_pos.xz * 3.0)), hump * 0.25);
			// packed pale earth along the track and between the ruts, so the road reads against the dark floor under the lantern
			albedo *= 1.0 + 0.45 * road_k * (1.0 - smoothstep(0.0, 0.8, road_c)) * (1.0 - rut);
			albedo *= 1.0 - 0.25 * smoothstep(0.75, 1.0, road_c) * road_k;
			ao_v *= 1.0 - 0.35 * max(rut, cart_rut);
			sheen_k = rut * (0.55 + 0.45 * nz_value(v_world_pos.xz * 0.9 + 4.0)) + 0.18 * road_k * smoothstep(0.55, 0.95, road_c);
			float m1 = nz_fbm2(v_world_pos.xz * 0.021 + 5.3) - 0.5;
			float m2 = nz_fbm2(v_world_pos.xz * 0.0057 + 9.1) - 0.5;
			albedo *= 1.0 + ground_macro * (m1 * 0.9 + m2 * 0.8) * (1.0 - 0.5 * road_k);
		}
		// ground grunge (PM1-L1): the valley floor is never one clean material. Leaf litter in the needle floor, gravel and churned mud
		// on the track, big damp stains on earth (not on the plaza). The cobbles keep their crisp stones and get small-scale dirt only:
		// dark joints, a value per stone, moss where the plaza meets the grass, a few soft damp patches under 1.5 m.
		{
			vec2 gp = v_world_pos.xz;
			float earth = 1.0 - bw.a;
			float damp = smoothstep(0.52, 0.74, nz_value(gp * 0.31 + 17.0)) * earth;
			float patch_a = smoothstep(0.55, 0.78, nz_value(gp * 0.9 + 41.0));
			float patch_b = smoothstep(0.58, 0.8, nz_value(gp * 0.55 + 63.0));
			float speck = bw.a > 0.01 || bw.g + bw.r > 0.01 ? nz_value(gp * 11.0) : 0.0;
			vec3 litter = vec3(0.115, 0.066, 0.030) * (0.6 + 0.9 * nz_value(gp * 7.0));
			vec3 mossc = vec3(0.040, 0.058, 0.024) * (0.7 + 0.8 * speck);
			float on_road = use_ctl ? road_k : 0.0;
			float gg = ground_grunge;
			albedo *= 1.0 - 0.38 * damp * gg;
			albedo = mix(albedo, litter, patch_a * (bw.g + 0.25 * bw.r) * 0.6 * gg);
			if (on_road > 0.0) {   // MOOD-6: the track's noise only on the track (the squares and fields pay for their own)
				vec3 gravel = scree_color * (0.34 + 0.4 * nz_value(gp * 4.3 + 9.0));   // soft, dark and not pale: a pale 9 cm speck read as frost or asphalt (PM1-R2-G)
				vec3 churn = mud_color * (0.8 + 0.6 * nz_value(gp * 4.0));
				albedo = mix(albedo, gravel, patch_a * on_road * 0.55 * gg);
				albedo = mix(albedo, churn, patch_b * on_road * 0.75 * gg);
				albedo = mix(albedo, mud_color * (0.7 + 0.5 * nz_value(gp * 1.7 + 29.0)), on_road * smoothstep(0.45, 0.7, nz_value(gp * 0.45 + 51.0)) * 0.45 * gg);   // trodden slurry
			}
			if (bw.a > 0.01) {
				float joints = 1.0 - smoothstep(0.35, 0.8, a3);
				float cg = gg * cobble_grime;
				vec2 pc = gp - plaza_center;
				// stones: darker and warmer, a value per stone (the blue-grey, even stone read as a clean museum floor)
				albedo = mix(vec3(luma(albedo)), albedo, mix(1.0, 0.45, cg));   // the blue-grey of the base stone out, brown in
				albedo *= mix(vec3(1.0), vec3(0.6, 0.5, 0.4), cg);
				// a film of trodden mud on the stone tops: smears at stone scale, patches at metre scale
				float film = smoothstep(0.38, 0.72, nz_fbm2(gp * 1.9 + 3.0)) * (0.55 + 0.45 * smoothstep(0.35, 0.65, nz_fbm2(gp * 0.5 + 44.0)));
				float stone = 0.8 + 0.4 * nz_value(gp * 4.7) + 0.1 * (speck - 0.5);
				albedo *= mix(1.0, stone, bw.a * gg);
				// mud and dark grime packed into the joints, wider in the damp
				float joint_w = 1.0 - smoothstep(0.5, 0.9, a3);
				albedo = mix(albedo, mud_color * (0.64 + 0.48 * nz_value(gp * 4.0)), clamp(joints * 0.7 + joint_w * 0.7, 0.0, 0.95) * bw.a * cg);
				// worn walking lines: bare, smoother, a little paler stone along the two main axes and the ring round the well
				float lane = exp(-pow(pc.x / 2.6, 2.0)) + exp(-pow(pc.y / 2.6, 2.0));
				float ring = exp(-pow((length(pc) - plaza_well_radius) / 1.6, 2.0));
				float worn = clamp((lane * 0.7 + ring * 0.5) * (0.6 + 0.8 * nz_value(gp * 0.7 + 5.0)), 0.0, 1.0);
				// wet trodden mud: slow basins and the verge of the plaza; less on the worn lines
				float basin = smoothstep(0.36, 0.6, nz_fbm2(gp * 0.28 + 71.0));
				float mudk = clamp(basin * (1.0 - 0.7 * worn) + 0.35 * (1.0 - smoothstep(0.0, 4.0, plaza_well_radius - length(pc) + 4.0)), 0.0, 1.0);
				mudk = max(mudk, 0.25 * smoothstep(0.5, 0.85, nz_value(gp * 1.3 + 12.0)));
				albedo = mix(albedo, mud_color * (0.9 + 0.7 * nz_value(gp * 3.0)), mudk * (0.5 + 0.5 * joints) * bw.a * cg);
				albedo = mix(albedo, mud_color * (1.4 + 0.8 * nz_value(gp * 6.0)), film * (1.0 - 0.75 * worn) * 0.5 * bw.a * cg);
				albedo *= 1.0 + 0.12 * worn * bw.a * cg;
				// straw and dung stains: brown-yellow litter and dark foul patches, the kind trodden out of every stall and trough
				float straw_n = smoothstep(0.64, 0.82, nz_value(gp * 0.62 + 91.0));
				float dung_n = smoothstep(0.66, 0.84, nz_value(gp * 0.85 + 37.0));
				vec3 straw = vec3(0.16, 0.11, 0.045) * (0.6 + 0.8 * nz_value(gp * 8.0 + 2.0));
				albedo = mix(albedo, straw, straw_n * (1.0 - 0.6 * worn) * 0.55 * bw.a * cg);
				albedo = mix(albedo, vec3(0.022, 0.016, 0.010), dung_n * 0.6 * bw.a * cg);
				float edge_k = (1.0 - smoothstep(0.55, 0.95, sw.a)) * bw.a;
				albedo = mix(albedo, mossc, clamp(edge_k * (0.45 + 0.9 * nz_value(gp * 2.3 + 3.0)), 0.0, 0.75) * gg);
				float soft = smoothstep(0.7, 0.86, nz_value(gp * 0.8 + 77.0));
				albedo *= 1.0 - 0.3 * soft * bw.a * gg;
				ao_v *= 1.0 - 0.2 * joints * bw.a * gg;
				cob_mud = mudk * bw.a;
				cob_worn = worn * bw.a;
				cob_straw = max(straw_n, dung_n) * bw.a;
			}
		}
		// pass 2: roughness and normal only of layers that contribute
		rough = 0.0;
		vec3 nsum = Ng;
		if (bw.r > 0.02) {
			rough += bw.r * flat_y(tex_mud_roughness, v_world_pos, dPx, dPy, ts.x).r;
			nsum += bw.r * (flat_y_normal_s(tex_mud_normal, v_world_pos, dPx, dPy, ts.x, Ng, normal_scale, nk * (1.0 - smoothstep(0.3, 0.7, plaza_mud))) - Ng);
		} else {
			rough += bw.r * 0.9;
		}
		if (bw.g > 0.02) {
			rough += bw.g * flat_y(tex_forest_floor_roughness, v_world_pos, dPx, dPy, ts.y).r;
			nsum += bw.g * (flat_y_normal_s(tex_forest_floor_normal, v_world_pos, dPx, dPy, ts.y, Ng, normal_scale, nk) - Ng);
		} else {
			rough += bw.g * 0.9;
		}
		if (bw.b > 0.02) {
			rough += bw.b * tri(tex_rock_roughness, v_world_pos, dPx, dPy, wr, ts.z).r;
			nsum += bw.b * (tri_normal(tex_rock_normal, v_world_pos, dPx, dPy, wr, ts.z, Ng, normal_scale) - Ng);
		} else {
			rough += bw.b * 0.9;
		}
		if (bw.a > 0.02) {
			rough += bw.a * flat_y(tex_cobble_roughness, v_world_pos, dPx, dPy, ts.w).r;
			nsum += bw.a * (flat_y_normal(tex_cobble_normal, v_world_pos, dPx, dPy, ts.w, Ng, normal_scale) - Ng);
		} else {
			rough += bw.a * 0.9;
		}
		n_world = normalize(nsum);
		own_normal = true;
		// clods and ruts as relief: the normal leans with the screen-space slope of mire_h (no geometry), fading with distance
		vec3 r1 = cross(dPy, n_world);
		vec3 r2 = cross(n_world, dPx);
		float det = dot(dPx, r1);
		float relief_k = 1.0 - smoothstep(12.0, 30.0, dist);
		if (abs(det) > 0.0000001) {
			n_world = normalize(abs(det) * n_world - sign(det) * relief_k * (dFdx(mire_h) * r1 + dFdy(mire_h) * r2));
		}
		if (use_ctl) {
			rough = mix(rough, 0.4, rut * 0.7);   // wet ruts, but not a glaze in dry daylight (the old 0.28 read as frost)
		}
		// plaza: damp mud darkens/dulls less than stone gloss; worn stone is smoother; straw and dung are matte
		rough = mix(rough, 0.55, cob_mud * 0.6 * cobble_grime);
		rough = mix(rough, rough * 0.8, cob_worn * 0.5 * cobble_grime);
		rough = mix(rough, 0.95, cob_straw * 0.6 * cobble_grime);
	} else if (use_triplanar) {
		float s = 1.0 / tile_metres;
		vec4 ca = tri_a(albedo_tex, P, dPx, dPy, w3, s, st_fade(dist));
		albedo = ca.rgb;
		rough = tri(roughness_tex, P, dPx, dPy, w3, s).r * roughness;
		ao_v = tri(ao_tex, P, dPx, dPy, w3, s).r;
		metal = metallic > 0.0 ? tri(metallic_tex, P, dPx, dPy, w3, s).r * metallic : 0.0;
		vec3 nn = tri_normal(normal_tex, P, dPx, dPy, w3, s, Ng, normal_scale);
		n_world = obj_space ? normalize(mat3(MODEL_MATRIX) * nn) : nn;
		own_normal = true;
	} else {
		vec2 uv = UV;
		albedo = texture(albedo_tex, uv).rgb;
		rough = texture(roughness_tex, uv).r * roughness;
		ao_v = texture(ao_tex, uv).r;
		metal = metallic > 0.0 ? texture(metallic_tex, uv).r * metallic : 0.0;
		NORMAL_MAP = texture(normal_tex, uv).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
	if (!splat_mode) {
		albedo *= tint.rgb;
	}

	// macro variation: low-frequency brightness drift, world space, hides tiling
	if (macro_variation > 0.0) {
		float mv = nz_fbm2(v_world_pos.xz * 0.11 + v_world_pos.y * 0.07) - 0.5;
		albedo *= 1.0 + mv * 2.0 * macro_variation;
	}

	// grade: palette saturation (and the Shadow level), value gain
	float sat = saturation * (1.0 - 0.1 * clamp(g_shadow_level - 3.0, 0.0, 3.0));
	albedo = mix(vec3(luma(albedo)), albedo, sat) * value_gain;

	// worn (PM1-L1): every building, prop and rock is old, lived in and dirty. World-space noise, so nothing repeats with the texture tile.
	if (grime_amount > 0.001 && !splat_mode) {
		float gk = grime_amount;
		vec3 wp = v_world_pos;
		vec3 nw = normalize(v_world_n);
		float inst = nz_hash21(floor(MODEL_MATRIX[3].xz * 0.37) + floor(MODEL_MATRIX[3].y * 0.5)); // per object: two identical houses differ
		float n1 = nz_value(wp.xz * 0.27 + wp.y * 0.8 + inst * 41.0);
		float n2 = nz_value(wp.xz * 1.7 + wp.y * 2.1 + 13.0);
		float n3 = nz_value(vec2(wp.x + wp.z, wp.y) * 9.0);
		albedo *= 1.0 + gk * ((n1 - 0.5) * 0.9 + (n2 - 0.5) * 0.55 + (inst - 0.5) * 0.3);
		albedo *= mix(vec3(0.94, 1.0, 1.04), vec3(1.1, 1.0, 0.84), clamp(n1 + (inst - 0.5) * 0.7, 0.0, 1.0) * gk + (1.0 - gk) * 0.5);
		float fine = nz_value(wp.xz * 7.0 + wp.y * 5.3);   // grain that no texture tile carries
		albedo *= 1.0 + gk * 0.7 * (fine - 0.5);
		float side = 1.0 - smoothstep(0.35, 0.75, abs(nw.y));
		float up = smoothstep(0.7, 0.95, nw.y);
		float down = smoothstep(0.35, 0.75, -nw.y);
		// water stains: long vertical streaks, strongest low-frequency bands
		float streak = nz_value(vec2((wp.x + wp.z) * 3.1, wp.y * 0.22) + inst * 17.0);
		float stain = smoothstep(0.5, 0.78, streak) * side;
		albedo *= mix(vec3(1.0), vec3(0.62, 0.55, 0.44), stain * 0.75 * gk);
		// soot: ceilings and the undersides of everything, thinning to the walls, fed by the same noise
		float soot_k = (down * (0.42 + 0.4 * n2) + side * 0.35 * smoothstep(0.55, 0.85, n1)) * gk;
		albedo = mix(albedo, soot_color * (0.8 + 0.5 * n3), clamp(soot_k, 0.0, 0.85));
		// floors and shelves: ground-in dirt, blotchy stains and darker paths worn by feet
		float blot = smoothstep(0.5, 0.72, nz_value(wp.xz * 1.1 + 5.0));
		float path = smoothstep(0.62, 0.7, n1) * up;   // worn path: reuse the low-frequency noise
		albedo *= 1.0 - up * gk * (0.42 * blot + 0.3 * path + 0.12 * n3);
		albedo = mix(albedo, mud_color * (0.9 + 0.4 * n3), up * gk * 0.2 * smoothstep(0.55, 0.8, n2));
		// crevice and corner dirt, from the ambient-occlusion map
		float crev = clamp((1.0 - ao_v) * 1.5, 0.0, 1.0);
		albedo = mix(albedo, mud_color * 0.8, crev * gk * 0.38);
		albedo *= 1.0 + 0.22 * gk;   // dirt is local contrast, not a blanket darkening: keep the mean where it was
		// nothing here shines: rough floor, less specular, dirt is dull
		rough = max(rough, rough_floor * gk) + 0.18 * gk * (blot * up + stain);
		rough = mix(rough, 1.0, 0.25 * gk);
		spec_k = 1.0 - 0.45 * gk;
	}

	// grime: mud line from the ground up, soot streaks
	if (mud_line_height > 0.001) {
		float hh = v_world_pos.y - ground_y;
		float edge = mud_line_height + (nz_fbm2(v_world_pos.xz * 1.9 + v_world_pos.y * 0.5) - 0.5) * mud_line_noise;
		float mud = 1.0 - smoothstep(edge * 0.55, edge, hh);
		albedo = mix(albedo, mud_color * (0.8 + 0.5 * nz_value(v_world_pos.xz * 5.0)), mud * 0.9);
		rough = mix(rough, 0.95, mud);
		metal *= 1.0 - mud;
	}
	if (soot_amount > 0.001) {
		float streak = nz_fbm2(vec2(v_world_pos.x + v_world_pos.z, v_world_pos.y * 0.35) * 1.3 + 11.0);
		float sm = smoothstep(0.38, 0.72, streak) * (1.4 - ao_v) * soot_amount;
		albedo = mix(albedo, soot_color, clamp(sm, 0.0, 0.92));
	}

	// crevice ink: AO map, up close only
	float ink = ink_crevice * (1.0 - smoothstep(0.2, 0.75, ao_v)) * fade;
	albedo = mix(albedo, ink_color, clamp(ink * 1.6, 0.0, 1.0));

	// wetness: darker, glossier, flatter; puddles on up-facing ground
	float wet_n = puddle_noise(v_world_pos.xz);
	float wet_gate = smoothstep(0.2, 0.35, g_wetness);   // puddles and their rims need real rain: dry or merely damp ground shows none
	float thr = puddle_level(g_wetness) + mire_rain_level * step(0.5, mire);   // churned ground has its own pools as well
	float up = smoothstep(0.9, 0.985, v_world_n.y);
	float wet_px = fwidth(wet_n);
	float edge = max(puddle_edge, wet_px);
	float puddle = smoothstep(thr, thr + edge, wet_n) * up * puddle_amount * wet_gate;
	float pool = 0.0;             // MOOD-6: water in the hollows and ruts of churned ground, dry day or wet
	if (mire > 0.01) {
		float hollow = nz_fbm2(v_world_pos.xz * mire_pool_scale + 11.0) + mire_rut * mire_rut_water;
		float level = mix(mire_pool_dry, mire_pool_wet, clamp(g_wetness, 0.0, 1.0));
		hollow += (mire_clod - 0.5) * 0.045;       // the clods make the shore ragged, not a smooth spill
		float shore = max(0.006, fwidth(hollow) * 0.7);
		float on = smoothstep(0.3, 0.7, mire) * up * puddle_amount * mix(mire_pool_night, 1.0, max(day_k, g_wetness));
		pool = smoothstep(level - shore, level + shore, hollow) * on;
		// the sodden shore: a dark wet band round the water
		albedo *= 1.0 - 0.15 * smoothstep(level - 0.05, level - shore, hollow) * (1.0 - pool) * on * day_k;
		puddle = max(puddle, pool);
	}
	albedo *= mix(1.0, mix(0.5, mix(wet_albedo_day, mire_wet_albedo_day, mire), day_k), wet);
	rough = rough * (1.0 - 0.35 * wet);
	albedo *= mix(1.0, 0.7, wet * road_w);   // wet gravel is darker than dry, never paler
	albedo *= mix(1.0, mire_day_tone, day_k * max(mire, 0.7 * earth_mud));
	albedo *= (1.0 - mire_foot * foot) * (1.0 + 0.55 * lip);
	albedo *= mix(1.0, mire_night_rain_gain, mire * (1.0 - day_k) * g_wetness);
	albedo *= mix(1.0, road_night_gain, road_w * (1.0 - day_k) * (1.0 - g_wetness));
	albedo = mix(albedo, vec3(luma(albedo)), mire_night_grey * plaza_mud * (1.0 - day_k));
	albedo *= mix(1.0, mire_night_gain, plaza_mud * (1.0 - day_k));
	albedo *= 1.0 - yard_stone_darken * day_k * cobble_w;
	rough = mix(rough, mire_roughness, mire * 0.8);
	flat_k = max(wet * 0.25 * (2.0 - mire), puddle);   // wet mud keeps its clods
	float rim = smoothstep(thr - 0.14, thr, wet_n) * (1.0 - puddle) * up * puddle_amount * wet_gate;
	// PM1-R5-R: by day a puddle is not a hole: a dark body, plus the mirrored sky added below
	albedo *= mix(1.0, mix(puddle_body_night, mix(puddle_body, mire_water_body, step(0.5, mire)), day_k), puddle) * mix(1.0, 0.72, rim);
	rough = mix(rough, rough * 0.6, rim);
	rough = mix(rough, puddle_roughness, puddle);     // smooth water; the sky it shows is added below by view angle, not by this gloss
	metal *= 1.0 - puddle;
	rough = mix(rough, max(rough, 0.4), road_w * (1.0 - puddle));   // gravel keeps a roughness floor: only puddles are mirrors

	if (own_normal) {
		vec3 nf = normalize(mix(n_world, v_world_n, flat_k));
		NORMAL = normalize((VIEW_MATRIX * vec4(nf, 0.0)).xyz);
	} else {
		NORMAL_MAP_DEPTH = normal_scale * (1.0 - flat_k);
	}

	// M2-11: blood on held weapons and other things that move (instance uniforms blood_amount, blood_dry)
	float blood_spec = 1.0;
	// only metal takes blood (blade, tines, spikes; grips, shafts and guards of wood never), from the tip down
	float blood_metal = smoothstep(0.03, 0.08, metallic);
	float blood_zk = blood_zone_k(v_obj_pos, blood_amount, blood_zone, nz_value(v_obj_pos.xz * 70.0 + v_obj_pos.y * 23.0));
	float blood_cov = blood_apply(v_obj_pos, 0.5, blood_amount, blood_dry, blood_zk * blood_metal, step(0.0001, blood_zone.y), albedo, rough, blood_spec);
	metal *= 1.0 - blood_cov * 0.9;
	// Far terrain is fogged like the backdrop and the far trees, never paler than the sky behind it (terrain only).
	vec3 far_em = vec3(0.0);
	if (splat_mode && use_ctl) {
		float far_w = smoothstep(far_hill_dist.x, far_hill_dist.y, dist)
				* smoothstep(far_fog_radius.x, far_fog_radius.y, length(v_world_pos.xz));
		if (far_w > 0.0) {
			vec3 far_albedo = albedo;
			far_em = far_fog(dist, (INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).y, far_albedo) * far_w;
			albedo = mix(albedo, far_albedo, far_w);
		}
	}
	ALBEDO = albedo;
	ROUGHNESS = clamp(max(rough, roughness_min), 0.02, 1.0);
	// Moon sheen on the wet track: glossy ruts pick up a pale cold reflection at night, strongest at grazing view.
	float night_k = clamp(smoothstep(19.6, 20.6, g_time_of_day) + (1.0 - smoothstep(4.4, 5.6, g_time_of_day)), 0.0, 1.0);
	float graze = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	vec3 sheen = vec3(0.36, 0.44, 0.56) * sheen_k * mix(road_night_sheen, 1.0, g_wetness) * night_k * sheen_energy * (0.35 + 0.65 * graze);
	// water by day: it mirrors the overcast sky by view angle (dark underfoot, sky at a shallow view); night keeps the dark water.
	// Away from full day the mirrored sky is dim: a constant pale glow on flat patches read as snow (VIS-3)
	float noon_k = smoothstep(6.0, 9.0, g_time_of_day) * (1.0 - smoothstep(15.0, 18.0, g_time_of_day));
	float mirror_k = mix(puddle_sky_underfoot, 1.0, pow(graze, puddle_sky_power));
	mirror_k *= 1.0 - puddle_treeline * smoothstep(puddle_treeline_start, 0.9, graze);
	float sky_hour_k = min(day_k, mix(1.0, puddle_sky_evening, smoothstep(17.0, 18.1, g_time_of_day)));
	vec3 sky_col = mix(puddle_sky_low, puddle_sky_day * mix(1.0, puddle_sky_cobble, cobble_w), noon_k) * sky_hour_k;
	float per_metre = wet_px / max(length(fwidth(v_world_pos.xz)), 0.0001); // how fast the noise climbs from the edge inward
	vec3 sky_puddle = vec3(0.0);
	// only where water stands: the ripple and line noise costs nothing on walls, roofs and dry ground
	if (mire > 0.5 && puddle > 0.0) {
		vec3 to_eye = normalize(CAMERA_POSITION_WORLD - v_world_pos);
		float fres = mix(mire_water_f0, 1.0, pow(1.0 - clamp(to_eye.y, 0.0, 1.0), mire_water_power));
		// what stands against the sky in the water: ragged shapes by the direction looked in, taller in the distance's mirror
		// the mud under the water shakes the picture, so no shape in it has a ruled side
		float az = atan(to_eye.x, to_eye.z) + (mire_clod - 0.5) * 0.05;
		float skyline = mire_skyline * smoothstep(0.42, 0.72, nz_value(vec2(az * 17.0, 0.5)) * 0.75 + nz_value(vec2(az * 61.0, 3.5)) * 0.25);
		float open_k = mix(0.4, 1.0, smoothstep(skyline - 0.025, skyline + 0.025, to_eye.y));
		float still = 1.0;
		if (g_wetness > 0.8) {
			still = 1.0 + 0.3 * (nz_value(v_world_pos.xz * 3.1 + TIME * 0.7) - 0.5) * (1.0 - smoothstep(10.0, 25.0, dist));
		}
		sky_puddle = mire_water_sky * min(day_k, mix(1.0, puddle_sky_evening, smoothstep(17.0, 18.1, g_time_of_day)))
				* fres * open_k * still * puddle;
	} else if (wet_n > thr && up * puddle_amount * wet_gate > 0.0) {
		// two layers of noise drifting against each other break the mirrored sky; flat at a distance, where it would shimmer
		vec2 rp = v_world_pos.xz * puddle_ripple_scale;
		vec2 rd = puddle_ripple_drift * TIME;
		float ripple = 0.5 * (nz_fbm2(rp + rd) + nz_fbm2(rp * 1.9 - rd * 1.3 + 17.0));
		float ripple_k = 1.0 + puddle_ripple * clamp((ripple - 0.5) * 3.0, -1.0, 1.0) * (1.0 - smoothstep(10.0, 25.0, dist));
		// a thin, broken line of light just inside the water's edge; gone where it would be thinner than a pixel
		float line_w = min(edge * puddle_line_width, puddle_line_metres * per_metre);
		float line = smoothstep(thr, thr + line_w * 0.4, wet_n) * (1.0 - smoothstep(thr + line_w * 0.5, thr + line_w, wet_n));
		line *= smoothstep(0.45, 0.7, nz_value(v_world_pos.xz * 4.0 + 21.0)) * clamp(puddle_edge / max(wet_px, 0.0001), 0.0, 1.0);
		if (line > 0.0) {
			// no line where the noise only just reaches the threshold: a little way inward there must be real water
			vec2 climb = vec2(puddle_noise(v_world_pos.xz + vec2(0.02, 0.0)), puddle_noise(v_world_pos.xz + vec2(0.0, 0.02))) - wet_n;
			vec2 step_in = climb / max(length(climb), 0.00001) * puddle_line_probe;
			// half way and all the way in: a gap of dry stone between the line and a neighbouring puddle must not pass
			line *= smoothstep(thr + edge * 0.25, thr + edge, puddle_noise(v_world_pos.xz + step_in * 0.5));
			line *= smoothstep(thr + edge * 0.5, thr + edge * 1.5, puddle_noise(v_world_pos.xz + step_in));
		}
		line *= up * puddle_amount * wet_gate;
		sky_puddle = sky_col * (puddle * mirror_k * ripple_k + line * puddle_line);
	}
	// MOOD-6: wet mud is near black, so its form comes from a soft sheen of the same sky on the clods that face it
	if (mire > 0.01) {
		float clod = smoothstep(0.3, 0.75, mire_clod);
		sky_puddle += sky_col * (mire_sheen * mire * (1.0 + mire_rain_sheen * g_wetness) * (1.0 - puddle) * (graze + 0.5 * lip) * clod * (1.0 - foot));
	}
	// P3-G: held metal has nothing to reflect (the night sky is black, the day sky is a flat grey) and read as a cut-out. In the viewmodel
	// pass a soft studio sky, a bright band along the horizon and a dark floor, is reflected by whatever is metal.
	vec3 vm_env = vec3(0.0);
	if (vm_params.x > 0.0 && metallic > 0.03) {
		vec3 rv = reflect(-normalize(VIEW), normalize(NORMAL));
		// A forged plate is flat: its reflection would be one colour. Brushed, slightly dished steel: the lookup drifts along the piece and with the grain.
		float along = v_obj_pos.y * 5.0 + nz_value(v_obj_pos.xz * 28.0) * 2.4;
		float grain = nz_value(vec2(v_obj_pos.x * 90.0, v_obj_pos.y * 7.0 + v_obj_pos.z * 90.0)) - 0.5;
		float up = rv.y + 0.85 * sin(along) + 0.8 * grain;
		float side = rv.x + 0.3 * cos(along * 0.7 + v_obj_pos.x * 60.0);
		float sky = smoothstep(-0.55, 0.85, up);
		float band = exp(-pow((up - 0.15) * 3.0, 2.0)) * (0.5 + 0.5 * smoothstep(-0.6, 0.6, side));
		float dark_k = smoothstep(0.05, -0.8, up);
		vec3 hi = mix(vec3(1.0, 0.76, 0.52), vec3(0.86, 0.92, 1.0), day_k);
		vec3 lo = mix(vec3(0.38, 0.45, 0.58), vec3(0.50, 0.55, 0.62), day_k);
		vec3 env = mix(lo, hi, sky * sky) * (0.06 + 0.30 * sky + 0.40 * band) * mix(0.24, 0.5, day_k) * (1.0 - 0.85 * dark_k);
		vm_env = min(env * smoothstep(0.03, 0.12, metallic) * (1.0 - 0.5 * rough) * (1.0 - blood_cov), vec3(0.32)) * vm_env_gain;
	}
	EMISSION = emission_color * emission_energy + sheen + sky_puddle + vm_env + far_em;
	METALLIC = metal;
	SPECULAR = specular * spec_k * blood_spec * (1.0 - 0.55 * puddle) * (1.0 - mix(0.5, wet_spec_cut, day_k) * max(wet, max(mire * 0.7, pool))) * (1.0 - 0.4 * road_w * (1.0 - puddle));   // wet ground reflects the sky: keep it from reading as frost
	AO = mix(1.0, ao_v, ao_strength);
	AO_LIGHT_AFFECT = 0.6;

	// hatch sample for light(): world/object anchored, faded with distance
	v_hatch = vec4(0.0);
	if (hatch_strength > 0.001 && fade > 0.01) {
		v_hatch = woodcut_sample(P, dPx, dPy, w3) * fade;
	}
}

void light() {
	woodcut_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION, ALBEDO, ROUGHNESS, METALLIC, SPECULAR_AMOUNT,
			LIGHT_IS_DIRECTIONAL, v_hatch, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
