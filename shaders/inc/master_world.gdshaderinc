// The body of master_world (walls, wood, stone, things) and of master_ground (the same with GROUND defined: the four-layer splat mode for
// terrain). Two shaders and not one with a switch: the ground is by far the longer half, and a wall that never takes it would still pay for it.
#define NZ_LATTICE
#include "res://shaders/inc/room_bounce.gdshaderinc"
#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/puddle.gdshaderinc"
#include "res://shaders/inc/mud_tone.gdshaderinc"
#include "res://shaders/inc/sward_ground.gdshaderinc"
#include "res://shaders/inc/woodcut.gdshaderinc"
#include "res://shaders/inc/blood.gdshaderinc"
#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/far_fog.gdshaderinc"
#include "res://shaders/inc/far_canopy.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
#include "res://shaders/inc/autumn.gdshaderinc"
#ifdef PIT_CUT
#include "res://shaders/inc/pit_cut.gdshaderinc"
#endif
// Held weapons: x = object-space y of the tip, y = length of the piece along y (0 = no zone: the whole surface may take blood).
// Blood starts at the tip and creeps down the piece, never past ~50% of it (BloodFx sets this from the mesh bounds).
// Exact-cuts trial: 10 m added to y (no piece is that long) says a club's head has crushed flesh and takes blood on its
// wood too. (There is no instance slot free for a uniform of its own.)
instance uniform vec2 blood_zone = vec2(0.0);

global uniform float g_wetness;
global uniform float g_time_of_day;
global uniform float g_shadow_level;
global uniform float g_sky_water;     // MOOD-6: the sky seen now beside an overcast noon's (0..1)
global uniform float g_puddle_mirror;  // 1 while screen-space reflections are on: puddles mirror what is really there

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
uniform float night_value : hint_range(0.0, 1.0) = 1.0;  // share of its value a surface keeps by night: a pale boulder under the moon stood there like a lamp (LORE-1)
uniform float side_fill : hint_range(0.0, 1.0) = 0.0;    // the pale sky's light on its shaded sides, by day only, as the houses' walls have it (AGE_FILL_WALL)
uniform float roughness : hint_range(0.0, 1.0) = 1.0;   // multiplies roughness_tex
uniform float metallic : hint_range(0.0, 1.0) = 0.0;    // multiplies metallic_tex
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform float honed_from_x : hint_range(0.0, 0.5) = 0.0;     // held axe: model x past which the steel is the bright ground edge (0 = none)
uniform float vm_env_gain : hint_range(0.0, 1.0) = 1.0;     // P3-I: share of the viewmodel's studio reflection a metal takes (dark worn steel and forged iron take little)
uniform float roughness_min : hint_range(0.0, 1.0) = 0.0;  // floor of the final roughness: roofs and stone must not glitter
uniform float wet_albedo_day : hint_range(0.0, 1.0) = 0.75;  // albedo of a soaked surface by day (night: 0.5): at 0.5 wet mud was crushed to black (MOOD-5)
uniform float wet_spec_cut : hint_range(0.0, 1.0) = 0.9;  // share of its gloss wet ground loses by day: it mirrored the pale sky white (MOOD-5); night keeps half, puddles their own mirror
uniform vec3 emission_color : source_color = vec3(0.0);    // embers, lit wax: warm and reserved (AD 2.1)
uniform float emission_energy : hint_range(0.0, 16.0) = 1.0;
uniform float normal_scale : hint_range(0.0, 2.0) = 1.0;
uniform float ao_strength : hint_range(0.0, 1.0) = 1.0;
uniform float ambient_share : hint_range(0.0, 1.0) = 1.0;  // a room with one window keeps this share of the sky's ambient light (MOOD-12)
uniform vec4 ambient_door = vec4(0.0);   // its open doorway (world x, y, z) and the reach over which the ambient light goes from the share there to the room's; w 0: none
uniform float ambient_door_share : hint_range(0.0, 1.0) = 1.0;  // the share at that doorway: what lies beyond has
uniform vec3 uv_scale = vec3(1.0, 1.0, 1.0);
uniform vec3 uv_offset = vec3(0.0);
uniform float macro_variation : hint_range(0.0, 1.0) = 0.2; // slow brightness drift that hides tiling
uniform bool tone_from_color = false;                       // the houses' forged shells: COLOR.r is the tone of a single stone or board, 0.5 = as it is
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
uniform float puddle_line : hint_range(0.0, 1.0) = 0.35;       // lit water line inside the edge, as a share of the sky colour
uniform float puddle_line_width : hint_range(1.0, 8.0) = 3.0;  // its width, in edge widths
uniform float puddle_line_metres = 0.035;                       // and never wider than this on the ground, where the noise runs flat
uniform float puddle_line_probe = 0.12;                         // metres inward that must still be water for the line to show
uniform float puddle_ripple : hint_range(0.0, 1.0) = 0.35;     // how much the ripples break up the mirrored sky
uniform float puddle_ripple_scale = 1.7;                        // ripples per metre
uniform vec2 puddle_ripple_drift = vec2(0.05, 0.02);           // noise cycles per second, as water.gdshader drifts
// With screen-space reflections on (g_puddle_mirror), a puddle is a real mirror; at 0 nothing below changes.
uniform float puddle_mirror_night : hint_range(0.0, 1.0) = 0.6;   // SPECULAR of standing water by night. By day the painted sky stays: the real one glared white in every puddle
uniform float puddle_mirror_roughness : hint_range(0.0, 1.0) = 0.03;
uniform vec2 puddle_mirror_from = vec2(0.3, 0.8);                  // share of puddle where the mirror's roughness starts and is whole
group_uniforms;
// The houses' age: damp, runs, soot over the openings, moss, thatch. Needs albedo_tex and noise (above).
#include "res://shaders/inc/house_age.gdshaderinc"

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
uniform bool takes_far_mist = false;   // the bark of trees drawn far off (FarHaze.misted_mesh): the foot mist
#ifdef GROUND
const bool splat_mode = true;
#else
const bool splat_mode = false;
#endif
uniform vec4 layer_gain = vec4(1.0);   // brightness per layer: mud, forest floor, rock, cobble
uniform float splat_height_contrast : hint_range(0.01, 1.0) = 0.4;
// Ground control map (content_src/world/splat.py): R signed distance to the road edge (m + 3) / 8, G road half width / 4,
// B meadow share, A forest share. The tints below turn the texture sets into the valley's ground: wet rutted road,
// alpine meadow, bare scree and dark needle floor. Textures keep the detail, the tint carries hue and value.
uniform bool use_ctl = false;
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
uniform vec2 far_edge_dist = vec2(40.0, 90.0);         // far_hill_dist at the edge: the blend is whole before the backdrop shows
uniform float sheen_energy : hint_range(0.0, 0.4) = 0.11;               // night moon sheen of the ruts and verge
uniform float rut_depth : hint_range(0.0, 1.0) = 0.55;
uniform float ground_macro : hint_range(0.0, 1.0) = 0.6;                // tonal drift over tens of metres: hides tiling
uniform sampler2D tex_mud_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud_relief : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;      // r occlusion, g height, b roughness
uniform sampler2D tex_forest_floor_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_forest_floor_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_forest_floor_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_forest_floor_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// Under the trees another picture lies over that layer: needles, twigs, moss and old leaves (tools/forge/ground/woods.py)
uniform bool woods_on = false;
uniform sampler2D tex_woods_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;     // grey, only its moss is green
uniform sampler2D tex_woods_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_woods_relief : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;      // as the mud's
uniform float woods_tile = 8.0;                                        // metres
uniform float woods_deep = 0.05;                                       // metres between its lowest and highest point
uniform float woods_gain = 1.0;                                        // against the meadow's ground: under trees it is dark, as the turf beside it
uniform float woods_matte : hint_range(0.0, 1.0) = 0.9;               // needles and moss mirror no sky: with it the bare patches lay like pools in the turf
uniform vec3 woods_moss = vec3(0.020, 0.029, 0.012);                   // linear: half the moss of the square, which lies in the open
uniform sampler2D tex_rock_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cobble_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cobble_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cobble_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cobble_height : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// Relief up close: the eye's ray is followed into the layer's height picture, so clods and stones hide what lies behind them
uniform float relief_reach : hint_range(0.0, 20.0) = 9.0;              // metres from the eye to which it is drawn (0 = flat); it fades out over the last third
uniform float relief_steps : hint_range(3.0, 24.0, 1.0) = 10.0;          // at most
uniform float relief_step_m = 0.012;                                   // metres along the ground between two looks
uniform float mud_deep = 0.05;                                        // metres between the mud's lowest and highest point
uniform float cobble_deep = 0.035;                                     // ... and the paving's
uniform float mud_slopes : hint_range(0.0, 2.0) = 0.6;                 // by day: how much darker clods get that lean away from the open sky
uniform float mud_shore : hint_range(0.0, 0.2) = 0.07;                 // how far clods stand out of a pool's shallows, in its own noise units
group_uniforms;

// ---- Autumn (LORE-5, inc/autumn.gdshaderinc) -------------------------------------------------------------
group_uniforms autumn;
uniform bool autumn_mask_on = false;            // GrassField gave sward_mask its B (leaves) and A (frost weight)
uniform vec3 au_earth_tint = vec3(1.3, 0.95, 0.66);   // hues only: stubble and earth keep the brightness of the meadow they replace
uniform vec3 au_straw_tint = vec3(1.34, 1.06, 0.68);
uniform float au_earth_value = 0.55;
uniform float au_straw_value = 2.6;              // by day; by night the field keeps about the meadow's brightness
uniform float au_straw_night = 2.3;
uniform float au_leaf_share : hint_range(0.0, 1.0) = 0.85;   // of the places in a full drift
uniform float au_leaf_far = 16.0;               // beyond this the leaves are a faint tone (m)
uniform float au_frost_night = 0.04;            // how much paler rimed ground is before first light (times itself) ...
uniform float au_frost_dawn = 3.0;              // ... and in it
group_uniforms;

// ---- Worn: anti-tiling and "used and dirty" (PM1-L1) -----------------------------------------------------
group_uniforms worn;
uniform bool stochastic = true;                                  // hex-tiled albedo on ground layers and triplanar surfaces: no visible repeat
uniform float grime_amount : hint_range(0.0, 1.0) = 0.6;         // 0 = clean; stains, streaks, soot under ceilings, crevice dirt, scuffed floors
uniform float rough_floor : hint_range(0.0, 1.0) = 0.5;          // weakest roughness a grimy surface may keep: nothing indoors shines
uniform float cobble_grime : hint_range(0.0, 1.0) = 0.85;        // PM1-R2-G: the plaza is trodden, wet and fouled: dark stones, mud in the joints, worn paths, stalls' straw and dung
uniform vec2 plaza_center = vec2(0.0, 0.0);                      // world xz of the square: worn paths run through it, the well stands in it
uniform float plaza_well_radius = 4.5;                           // metres of trampled wet mud around the well
// MOOD-6: the square has gone to mud. Cobbles surface only in patches, carts have cut it up, and water stands in the
// hollows and ruts of the square and the lanes even on a dry day. A cobbled yard is left before the inn.
uniform float mire_wet_albedo_day : hint_range(0.5, 1.2) = 1.0;   // churned mud is dark already: rain must not crush it between the pools
uniform float mire_night_gain : hint_range(0.5, 4.0) = 2.3;        // dry nights keep their approved brightness: the square's mud is as light as the cobbles it replaced
uniform float mire_night_grey : hint_range(0.0, 1.0) = 0.7;      // and as grey, so the lantern lays no broader amber on it than on stone
uniform float yard_stone_darken : hint_range(0.0, 1.0) = 0.4;     // the square's last stones are wet and fouled too, by day
uniform float mire_rain_sheen = 1.5;                              // extra sheen on the clods in rain
uniform float mire_relief = 0.09;                                 // clods and ruts, metres of apparent height
uniform float yard_night_lift = -0.48;                               // the inn's stones on a dry night, against the grass they replaced ...
uniform float yard_night_rain_lift = 0.55;                           // ... more in rain ...
uniform float yard_day_darken = 0.5;                                // ... and darker by day
uniform float inn_dry_night_gloss : hint_range(0.0, 1.0) = 0.05;  // the lamps' mirror left on the inn yard's dry stones at night: rough, dirty stone
uniform float inn_wet_night_gloss : hint_range(0.0, 1.0) = 0.8;  // ... and on its wet ones: its lamp laid a wide gold band down the path
uniform float inn_pool_night_rough : hint_range(0.0, 1.0) = 0.2;
uniform float paving_sheen : hint_range(0.0, 2.0) = 0.35;        // wet stone tops give back a little of the sky by day, as a share of the puddles'
uniform float mire_square_evening : hint_range(0.0, 1.0) = 0.33;   // by day the square's drier and wetter mud differ this much less: only water is bright
uniform float paving_dusk_show : hint_range(0.0, 1.0) = 1.0;      // ... and how far the stones show through the water on them then
uniform float road_rain_dim : hint_range(0.0, 1.0) = 0.45;       // wet road mud by day, beside the same mud dry
uniform float paving_dusk_lift = 5.0;                           // wet or dry stones at dawn and dusk, when their day darkening left them black
uniform float mire_lip_day : hint_range(0.0, 0.5) = 0.12;        // wet mud beside a pool by day is only a little darker than the rest
uniform float square_stone_darken : hint_range(0.0, 1.0) = 0.55;  // the square's cobble patches by day, down toward the mud round them
uniform float mire_shore_day : hint_range(0.0, 0.05) = 0.022;     // width of a pool's wet edge by day, in noise units: no cut line
uniform float joint_water : hint_range(0.0, 1.0) = 0.75;          // rain standing in the paving's joints by day, in place of round puddles
uniform float yard_day_spec : hint_range(0.0, 1.0) = 0.62;         // the trodden stones of the inn's paving mirror little of the day's sky
uniform float night_water_glint = 0.45;                            // what the night's water gives back in rain
uniform float yard_mud_night_gain = 0.55;                            // the night gain of the inn yard's mud (it replaced turf, not cobbles)
uniform vec2 yard_bare_night_gain = vec2(0.82, 1.0);              // the yard's bare earth and mud at night (dry, rain), against the turf they replaced
uniform float mire_night_rain_far = 1.1;                          // ... and on the paving beyond the square, which the approved rain showed as cobbles
uniform float mire_night_near : hint_range(0.8, 1.2) = 0.95;      // the dry night's gain on the square itself, where mud is now the ground the lamps stand over
uniform float mire_night_far = 1.08;                               // and the dry night's on the paving beyond the square: the church's forecourt stays as bright as approved
uniform float mire_night_rain_gain : hint_range(0.3, 4.0) = 0.68;  // the square's and the yard's mud on a rainy night, under sky and moon
uniform float mire_night_rain_lamp : hint_range(0.3, 4.0) = 0.48;   // ... and under a lamp: water-soaked mud throws less of its light back than wet stone did
uniform float mire_far = 40.0;                                     // beyond this the mud and its water are the flat version (m)
uniform float mire_sheen : hint_range(0.0, 2.0) = 0.4;            // soft sky sheen on wet clods, as a share of the puddles' sky
uniform float mire_day_rough : hint_range(0.0, 1.0) = 0.5;       // P3-84: the least roughness of the day's wet mud: sharper, the sun glittered on its clods
uniform float mire_glint_aa : hint_range(0.0, 8.0) = 0.5;         // ... and more where the normals turn faster than the pixels
uniform float night_sheen_break : hint_range(0.0, 1.0) = 0.85;    // P3-96: how far the night sheen of the ruts breaks into patches (0: one band)
uniform vec2 night_sheen_patch = vec2(0.32, 0.66);                 // ... the noise levels where a patch starts and is whole
uniform float night_sheen_patch_freq = 1.4;                        // ... patches per metre
uniform float night_sheen_grain_freq = 7.0;                        // ... and the grain within them, per metre
// standing water in the mud: a level mirror with a hard shore. Its share of the sky rises with the view's flatness
// (Fresnel): dark at your feet, a pale patch further off, with dark shapes where a roof or a body would stand in it
uniform vec3 mire_water_sky = vec3(0.095, 0.105, 0.116);         // linear: the pale sky as the water gives it back
uniform float mire_water_f0 : hint_range(0.0, 0.5) = 0.04;        // share mirrored looking straight down
uniform float mire_water_power : hint_range(1.0, 8.0) = 3.0;
uniform float mire_water_body : hint_range(0.0, 1.0) = 0.35;      // share of the mud's colour seen through the water
uniform float mire_skyline = 0.13;                                // how high (sine of the view's height) the dark shapes reach into the water
uniform vec2 rain_water_beat = vec2(0.62, 1.0);                   // by day in rain: least and most of the sky the beaten water gives back
uniform float rain_mud_dark : hint_range(0.0, 1.0) = 0.4;         // what is left of the mud's own tone in it
uniform float rain_mud_sheen = 0.55;                               // the sky on its wet film ...
uniform float rain_mud_power : hint_range(1.0, 8.0) = 3.0;        // ... seen where the surface turns away from the eye
uniform float rain_shallow_day = 0.09;                            // ... and how much deeper than its shore the water is before it shows the whole sky
group_uniforms;

varying vec3 v_world_pos;
varying vec3 v_world_n;
varying vec3 v_obj_pos;
varying vec3 v_obj_n;
varying float v_held_blood;                    // VIS-26: blood cover of a held piece, 0 everywhere else
varying float v_gloss;   // share of a lamp's mirror this pixel keeps
varying float v_lamp_diffuse;   // share of a lamp's diffuse light this pixel keeps
varying float v_tone;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_obj_pos = VERTEX;
	v_obj_n = NORMAL;
	UV = UV * uv_scale.xy + uv_offset.xy;
	v_tone = tone_from_color ? 2.0 * COLOR.r : 1.0;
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

// The ground's relief: how far (metres, xz) the point the eye really sees lies from the one on the flat ground. `lie` is
// the way to the eye, its y above the ground. The flat ground is the picture's middle height. The heights are read plain at one
// mip level, not anisotropic, and a short way takes fewer steps: this loop is the dearest part of the ground. `height` picks the
// channel (1 there, 0 else). Not by [index]: Godot's shader optimiser (re-spirv) then passes the whole
// shader on as it is ("OpVectorExtractDynamic is not supported yet"); what that costs on a real card is not measured.
vec2 relief_slide(sampler2D t, vec4 height, vec2 xz, vec2 dx, vec2 dy, float s, float deep, vec3 lie) {
	vec2 run = -lie.xz / max(lie.y, 0.18) * deep;
	vec2 from = xz - run * 0.5;
	vec2 texel = vec2(textureSize(t, 0)) * s;
	float lod = 0.25 * log2(max(dot(dx * texel, dx * texel) * dot(dy * texel, dy * texel), 0.000001));
	float stride = 1.0 / clamp(ceil(length(run) / relief_step_m), 3.0, relief_steps);
	float depth = 0.0;
	float gap = 1.0 - dot(textureLod(t, from * s, lod), height);
	float before = gap;
	while (gap > 0.0 && depth < 0.999) {
		before = gap;
		depth += stride;
		gap = 1.0 - dot(textureLod(t, (from + run * depth) * s, lod), height) - depth;
	}
	depth -= stride * clamp(-gap / max(before - gap, 0.0001), 0.0, 1.0);
	return run * (depth - 0.5);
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

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Pull a texture sample toward a target colour while keeping its light/dark detail.
vec3 retint(vec3 c, vec3 target, float ref_luma, float k) {
	float rel = clamp(luma(c) / max(ref_luma, 0.001), 0.35, 2.4);
	return mix(c, target * rel, k);
}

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

void fragment() {
#ifdef PIT_CUT
	// Only the terrain while a grave is open (PitCuts puts this variant on it): a discard costs early depth.
	if (au_in_pit(v_world_pos.xz, 0.0)) {
		discard;
	}
#endif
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
	float day_k = mud_day_k(g_time_of_day);
	float mire = 0.0;             // MOOD-6: 0..1 how much this ground is churned mud (the square, the lanes)
	float mire_rut = 0.0;
	float mire_h = 0.0;           // its clods and ruts as apparent height, for the normal
	float mire_clod = 0.0;
	float mire_fine = 0.5;        // one noise sample: the grit and the pools' ragged shore
	float lip = 0.0;              // mud pushed up beside prints and wheel tracks: it catches the sky
	float mud_high = 0.0;         // the mud's own relief here, -0.5 its lowest hollow to 0.5 its highest clod
	float woods = 0.0;            // the share of the woods' own floor in the forest layer
	float woods_seen = 0.0;       // and in the ground as a whole
	float mud_lean = 0.0;         // ... and how far it leans away from the ground's own slope
	float earth_mud = 0.0;        // MOOD-6: the mud layer's share: bare earth by the lanes is dark too
	float mire_act = 0.0;         // the mud's own relief and gloss: by day and on wet nights, never on a dry night
	float rut_night = 0.0;        // the road's own wheel tracks by night, apart from the carts'
	float rut_day = 0.0;          // ... and by day, along the road's line
	float cart_rut = 0.0;         // cart tracks across the square: dark and water-filled, without the road's moon sheen
	float cart_fray = 0.0;        // the same by day, frayed so none of its pieces ends in a round smear
	float road_w = 0.0;           // PM1-R5-R: 0..1 how much this pixel is gravel track (wet gravel darkens and glosses a little, never glares)
	float cobble_w = 0.0;   // terrain: share of this ground that is cobble
	bool paved_here = false;   // paving lies here, under mud or bare (P3-81)
	float rock_w = 0.0;     // ... and rock
	float yard_k = 0.0;     // 0..1 inside the inn's yard
	float stone_ao = 1.0;   // the paving's own occlusion: low in its joints
	float stone_top = 0.0;  // the inn yard's paving: the crown of a stone, above the water in its joints
	float sheen_k = 0.0;          // night: wet ruts catch the moon and the sky (PM1-R2)

	// VIS-36: the ground control as read here, for the sward tint further down
	vec4 ground_read = vec4(0.0);

	// metres of ground per pixel: where the paving's stones are too small to be told apart (read outside every branch)
	float stone_far = smoothstep(0.03, 0.1, length(fwidth(v_world_pos.xz)));
	float inn_far = smoothstep(0.08, 0.2, length(fwidth(v_world_pos.xz)));
	float au_px = length(fwidth(v_world_pos.xz));   // LORE-5: metres of ground per pixel
	float au_rut = 0.0;      // the wheel ruts of this pixel, road or cart
	float au_road = 0.0;
	float au_verge = 0.0;    // the road's edges, where leaves are swept
	float au_soil = 0.0;     // share of this ground that is earth or turf: not rock, not paving
	float au_forest = 0.0;
	if (splat_mode) {
		vec2 suv = mud_suv(v_world_pos.xz);
		vec4 sw = texture(splat_map, suv);
		sw /= max(sw.r + sw.g + sw.b + sw.a, 0.0001);
		float road_k = 0.0;
		float rut = 0.0;
		float meadow = 0.5;
		float forest_k = 0.0;
		float road_c = 0.0;     // 0 at the centre line, 1 at the edge
		vec3 p_mud = v_world_pos;       // where the mud and the paving are read: moved by their relief close to the eye
		vec3 p_stone = v_world_pos;
		float near_k = 1.0 - smoothstep(relief_reach * 0.67, max(relief_reach, 0.001), dist);
		vec3 lie = vec3(0.0, 1.0, 0.0);
		if (near_k > 0.0) {
			lie = normalize(CAMERA_POSITION_WORLD - v_world_pos);
			lie.y = dot(lie, Ng);
			if (sw.a > 0.004 || (use_ctl && mud_near_inn(v_world_pos.xz))) {
				p_stone.xz += relief_slide(tex_cobble_height, vec4(1.0, 0.0, 0.0, 0.0), v_world_pos.xz, dPx.xz, dPy.xz, 1.0 / splat_tile.w, cobble_deep * near_k, lie);
			}
		}
		if (use_ctl) {
			vec2 cuv = (v_world_pos.xz - splat_origin) / splat_size;
			vec4 ctl = road_texel(cuv, day_k);
			ground_read = ctl;
			vec4 road = mud_road(v_world_pos.xz, ctl, day_k);
			road_k = road.x;
			road_c = road.z;
			rut = mix(road.y, road.w, day_k);
			rut_night = road.y;
			rut_day = road.w;
			meadow = clamp(ctl.b + (nz_fbm2(v_world_pos.xz * 0.045) - 0.5) * 0.5, 0.0, 1.0);
			forest_k = ctl.a;
			sw = mix(sw, vec4(1.0, 0.0, 0.0, 0.0), road_k);
		}
		if (use_ctl) {
			vec2 xz = v_world_pos.xz;
			if (sw.a > 0.004) {
				paved_here = true;
				plaza_mud = mud_plaza(sw.a, p_stone.xz, stone_far);
				sw.r += plaza_mud;
				sw.a -= plaza_mud;
			}
			float yard = mud_yard(xz);
			yard_k = yard;
			if (mud_near_inn(xz)) {
				paved_here = true;
				// stones on the path to the door, churned mud round them
				float stones = mud_inn_stones(p_stone.xz, inn_far);
				float fringe = mud_inn(xz, yard, stones);
				sw = mix(sw, vec4(1.0, 0.0, 0.0, 0.0), fringe);
				sw = mix(sw, vec4(0.0, 0.0, 0.0, 1.0), stones);
				road_k *= 1.0 - yard;
				rut *= 1.0 - yard;
				rut_night *= 1.0 - yard;
				rut_day *= 1.0 - yard;
				plaza_mud = max(plaza_mud * (1.0 - yard), fringe);
			}
			if ((plaza_mud > 0.05 || (day_k > 0.0 && road_k > 0.05 && mud_way_tracks(xz) > 0.0)) && dist < 32.0) {
				vec2 cart = mud_cart(xz);
				float ridge = cart.y;
				// worn unevenly: a track fades out and comes back
				cart_rut = mud_cart_depth(xz, cart.x, plaza_mud, road_k, day_k) * mix(cart_rut_night, 1.0, max(day_k, g_wetness)) * (1.0 - smoothstep(22.0, 32.0, dist));
				if (day_k > 0.0 && cart_rut > 0.0) {
					cart_fray = min(cart_rut * 1.7 * smoothstep(0.2, 0.8, nz_value(xz * 2.6 + 61.0)), 1.0);
				}
				lip = max(lip, ridge * smoothstep(0.1, 0.6, plaza_mud) * day_k * (1.0 - smoothstep(22.0, 32.0, dist)));
			}
			mire = mix(max(plaza_mud, road_k), min(plaza_mud + road_k, 1.0), day_k);   // by day the road's mud and the square's add up: where one fades into the other it dipped
			mire_rut = min(max(rut, mix(cart_rut, cart_fray, day_k)), 1.0);
			if (mire > 0.0) {
				// both feed the pool shore: faded, so no shore jumps as one walks
				mire_clod = dist < mire_far ? mix(nz_value(xz * 2.3), 0.5, smoothstep(mire_far - 10.0, mire_far, dist)) : 0.5;
				mire_fine = dist < 18.0 ? mix(nz_value(xz * 8.0), 0.5, smoothstep(12.0, 18.0, dist)) : 0.5;
				float grit = mire_fine * (1.0 - smoothstep(9.0, 14.0, dist));
				float far_flat = 1.0 - 0.75 * smoothstep(7.0, 20.0, dist);    // big relief far off breaks the mud into blotches
				mire_act = max(day_k, smoothstep(0.0, 0.35, g_wetness));
				mire_h = mire * ((mire_clod * 0.7 + grit * 0.3) * far_flat - mire_rut) * mire_relief * mire_act * (1.0 - road_k * (1.0 - day_k) * (1.0 - smoothstep(0.1, 0.6, plaza_mud)));
			}
		}
		road_w = use_ctl ? road_k : 0.0;
		au_road = road_w;
		au_verge = road_w * smoothstep(0.45, 0.85, road_c);
		au_forest = forest_k;
		au_rut = max(rut * road_k, mire_rut);
		vec4 ts = 1.0 / splat_tile;
		vec3 wr = woodcut_weights(Ng, 3.0);
		// pass 1: albedo and AO of the layers that matter, for the height blend
		float far_k = smoothstep(7.0, 28.0, dist) * 0.55;
		float stk = st_fade(dist);
		float nk = stochastic ? 1.0 - smoothstep(12.0, 28.0, dist) : 0.0;
		vec4 c0 = vec4(0.0), c1 = vec4(0.0), c2 = vec4(0.0), c3 = vec4(0.0);
		vec4 h = vec4(-1.0);
		vec3 relief = vec3(1.0, 0.5, 0.53);    // the mud's: occlusion, height, roughness
		vec3 woods_relief = relief;
		vec3 p_woods = v_world_pos;
		float moss_k = 0.0;
		float a0 = 1.0, a1 = 1.0, a2 = 1.0, a3 = 1.0;
		if (sw.r > 0.004) {
			if (near_k > 0.0) {
				p_mud.xz += relief_slide(tex_mud_relief, vec4(0.0, 1.0, 0.0, 0.0), v_world_pos.xz, dPx.xz, dPy.xz, ts.x, mud_deep * near_k * smoothstep(0.0, 0.5, sw.r), lie);
			}
			// one tap: the tile is 8 m wide, and what it shows close up is gone where it would repeat
			c0 = flat_y(tex_mud_albedo, p_mud, dPx, dPy, ts.x);
			if (plaza_mud < 0.7) {
				c0.rgb = mix(c0.rgb, flat_y_far(tex_mud_albedo, v_world_pos, dPx, dPy, ts.x), far_k * (1.0 - smoothstep(0.3, 0.7, plaza_mud)));
			}
			c0.rgb *= layer_gain.x;
			relief = flat_y(tex_mud_relief, p_mud, dPx, dPy, ts.x).rgb;
			a0 = relief.r;
			h.r = a0 * 0.6 + luma(c0.rgb) * 0.4;
		}
		if (sw.g > 0.004) {
			if (woods_on && forest_k > 0.05) {
				float w1 = 1.0 / woods_tile;
				if (near_k > 0.0) {
					p_woods.xz += relief_slide(tex_woods_relief, vec4(0.0, 1.0, 0.0, 0.0), v_world_pos.xz, dPx.xz, dPy.xz, w1, woods_deep * near_k * smoothstep(0.0, 0.5, sw.g), lie);
				}
				woods_relief = flat_y(tex_woods_relief, p_woods, dPx, dPy, w1).rgb;
				woods = smoothstep(0.35, 0.6, forest_k + (woods_relief.g - 0.5) * 0.6 + (nz_value(v_world_pos.xz * 0.9) - 0.5) * 0.3);
			}
			if (woods < 1.0) {
				c1 = flat_a(tex_forest_floor_albedo, v_world_pos, dPx, dPy, ts.y, stk);
				if (stk < 1.0) {
					c1.rgb = mix(c1.rgb, flat_y_far(tex_forest_floor_albedo, v_world_pos, dPx, dPy, ts.y), far_k * (1.0 - stk));
				}
				c1.rgb *= layer_gain.y;
				a1 = flat_y(tex_forest_floor_ao, v_world_pos, dPx, dPy, ts.y).r;
			}
			if (woods > 0.0) {
				vec3 floor_c = flat_y(tex_woods_albedo, p_woods, dPx, dPy, 1.0 / woods_tile).rgb;
				floor_c = mix(floor_c, flat_y_far(tex_woods_albedo, v_world_pos, dPx, dPy, 1.0 / woods_tile), far_k * 0.6);
				moss_k = woods * clamp((floor_c.g - floor_c.r) / max(luma(floor_c) * 0.36, 0.001), 0.0, 1.0);
				c1.rgb = mix(c1.rgb, floor_c, woods);
				a1 = mix(a1, woods_relief.r, woods);
			}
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
			c3 = flat_y(tex_cobble_albedo, p_stone, dPx, dPy, ts.w);   // plain: hex blending smears the stones
			c3.rgb = mix(c3.rgb, flat_y_far(tex_cobble_albedo, v_world_pos, dPx, dPy, ts.w), far_k * 0.5) * layer_gain.w;
			a3 = flat_y(tex_cobble_ao, p_stone, dPx, dPy, ts.w).r;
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
		rock_w = bw.b;
		au_soil = clamp(1.0 - bw.a - bw.b, 0.0, 1.0);
		earth_mud = bw.r;
		woods_seen = bw.g * woods;
		mud_high = (relief.g - 0.5) * bw.r + (woods_relief.g - 0.5) * woods_seen;
		if (use_ctl) {
			c0.rgb = retint(c0.rgb, road_color, layer_ref.x, 0.85);
			vec3 ground = mix(scree_color, grass_color, meadow);
			ground = mix(ground, forest_color, forest_k);
			float edge_k = far_edge_k(v_world_pos.xz);
			float hill_k = far_hill_near(dist, edge_k)
					* smoothstep(far_hill_radius.x, far_hill_radius.y, length(v_world_pos.xz))
					* max(smoothstep(far_hill_slope.x, far_hill_slope.y, 1.0 - Ng.y), edge_k) * (1.0 - road_k);
			ground = mix(ground, forest_color * far_hill_floor, hill_k);
			c2.rgb *= mix(vec3(1.0), far_hill_rock, hill_k);
			c1.rgb = retint(c1.rgb, ground, layer_ref.y, 0.88);
			c1.rgb = mix(c1.rgb, woods_moss * (luma(c1.rgb) / max(luma(ground), 0.001)), moss_k);
			c1.rgb *= mix(1.0, woods_gain, woods);
			c2.rgb = retint(c2.rgb, mix(c2.rgb, scree_color * 0.8, 0.3), layer_ref.z, 0.0);
		}
		albedo = (c0.rgb * bw.r + c1.rgb * bw.g + c2.rgb * bw.b + c3.rgb * bw.a);
		ao_v = a0 * bw.r + a1 * bw.g + a2 * bw.b + a3 * bw.a;
		if (use_ctl) {
			// wet ruts, a grassy hump between them, a darker trodden edge
			albedo *= 1.0 - rut_depth * max(rut, mix(cart_rut, cart_fray, day_k));
			float hump = (1.0 - smoothstep(0.0, 0.28, road_c)) * road_k * smoothstep(0.35, 0.7, nz_fbm2(v_world_pos.xz * 0.8));
			albedo = mix(albedo, grass_color * (0.7 + 0.6 * nz_value(v_world_pos.xz * 3.0)), hump * 0.25);
			// packed pale earth along the track and between the ruts, so the road reads against the dark floor under the lantern
			albedo *= 1.0 + 0.45 * road_k * (1.0 - smoothstep(0.0, 0.8, road_c)) * (1.0 - rut);
			albedo *= 1.0 - 0.25 * smoothstep(0.75, 1.0, road_c) * road_k;
			ao_v *= 1.0 - 0.35 * max(rut, mix(cart_rut, cart_fray, day_k));
			// (by day none along the lane's cliff: the edge's sheen lay there as a thin pale line)
			sheen_k = rut * (0.55 + 0.45 * nz_value(v_world_pos.xz * 0.9 + 4.0))
					+ 0.18 * road_k * smoothstep(0.55, 0.95, road_c) * (1.0 - day_k * road_cliff_near(v_world_pos.xz, 1.1, 1.8));
			// P3-96: by night the wet track's sheen was one smooth band; it lies in ragged patches now, nowhere stronger
			if (day_k < 1.0 && sheen_k > 0.0) {
				float patches = smoothstep(night_sheen_patch.x, night_sheen_patch.y, nz_fbm2(v_world_pos.xz * night_sheen_patch_freq + 71.0))
						* (0.5 + nz_value(v_world_pos.xz * night_sheen_grain_freq));
				sheen_k *= mix(min(mix(1.0, patches, night_sheen_break), 1.0), 1.0, day_k);
			}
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
			float on_road = use_ctl ? road_k : 0.0;
			float gg = ground_grunge;
			albedo *= 1.0 - 0.38 * damp * gg * (1.0 - 0.8 * mire * day_k);   // by day only: the approved nights keep the stains
			float litter_k = patch_a * (bw.g * (1.0 - 0.8 * woods) + 0.25 * bw.r) * 0.6 * gg;      // the woods' floor has its own leaves
			if (litter_k > 0.0) {
				albedo = mix(albedo, vec3(0.115, 0.066, 0.030) * (0.6 + 0.9 * nz_value(gp * 7.0)), litter_k);
			}
			if (on_road > 0.0) {   // MOOD-6: the track's noise only on the track (the squares and fields pay for their own)
				vec3 gravel = scree_color * (0.34 + 0.4 * nz_value(gp * 4.3 + 9.0));   // soft, dark and not pale: a pale 9 cm speck read as frost or asphalt (PM1-R2-G)
				vec3 churn = mud_color * (0.8 + 0.6 * nz_value(gp * 4.0));
				// by day these read as soft round blobs on the wet mud: weaker then, the nights keep them (MOOD-6)
				float blobs = 1.0 - 0.7 * day_k;
				albedo = mix(albedo, gravel, patch_a * on_road * 0.55 * gg * blobs);
				albedo = mix(albedo, churn, patch_b * on_road * 0.75 * gg * blobs);
				albedo = mix(albedo, mud_color * (0.7 + 0.5 * nz_value(gp * 1.7 + 29.0)), on_road * smoothstep(0.45, 0.7, nz_value(gp * 0.45 + 51.0)) * 0.45 * gg * blobs);   // trodden slurry
			}
			if (bw.a > 0.01) {
				stone_ao = a3;
				float joints = 1.0 - smoothstep(0.35, 0.8, a3);
				float speck = nz_value(gp * 11.0);
				vec3 mossc = vec3(0.040, 0.058, 0.024) * (0.7 + 0.8 * speck);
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
				float yk = yard_k;
				if (yk > 0.0) {
					// the inn's paving lies in the mud: the joints fill first, the outer stones deeper, thin smears cross the middle
					float over = clamp(0.72 + 0.6 * (1.0 - smoothstep(0.5, 1.0, bw.a)) + 1.0 - smoothstep(0.35, 0.98, yk) + 0.75 * smoothstep(0.42, 0.72, nz_fbm2(gp * 1.3 + 71.0)), 0.0, 1.0);
					float low = (1.0 - smoothstep(0.4, 0.95, a3)) * 0.7 + nz_value(gp * 6.0) * 0.5;
					float cover = smoothstep(0.8 - over, 1.15 - over, low) * bw.a;
					albedo = mix(albedo, mud_color * (0.64 + 0.48 * nz_value(gp * 3.0)), 0.85 * cover * day_k);
					stone_top = mud_stone_top(a3, bw.a);
					// trodden filth: the stones darker and uneven by day, in patches
					float filth = 0.05 + 0.3 * smoothstep(0.35, 0.7, nz_fbm2(gp * 0.9 + 5.0));
					albedo *= 1.0 - filth * min(yk * 2.0, 1.0) * bw.a * day_k;
				}
				// worn walking lines: bare, smoother, a little paler stone along the two main axes and the ring round the well
				float lane = exp(-sq(pc.x / 2.6)) + exp(-sq(pc.y / 2.6));
				float ring = exp(-sq((length(pc) - plaza_well_radius) / 1.6));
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
			rough += bw.r * relief.b;
			vec3 clod = flat_y_normal(tex_mud_normal, p_mud, dPx, dPy, ts.x, Ng, normal_scale);
			nsum += bw.r * (clod - Ng);
			mud_lean = bw.r * (1.0 - dot(clod, Ng));
		} else {
			rough += bw.r * 0.9;
		}
		if (bw.g > 0.02) {
			if (woods < 1.0) {
				rough += bw.g * (1.0 - woods) * flat_y(tex_forest_floor_roughness, v_world_pos, dPx, dPy, ts.y).r;
				nsum += bw.g * (1.0 - woods) * (flat_y_normal_s(tex_forest_floor_normal, v_world_pos, dPx, dPy, ts.y, Ng, normal_scale, nk) - Ng);
			}
			if (woods > 0.0) {
				rough += bw.g * woods * max(woods_relief.b, 0.6);
				vec3 lump = flat_y_normal(tex_woods_normal, p_woods, dPx, dPy, 1.0 / woods_tile, Ng, normal_scale);
				nsum += bw.g * woods * (lump - Ng);
				mud_lean += bw.g * woods * (1.0 - dot(lump, Ng));
			}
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
			rough += bw.a * flat_y(tex_cobble_roughness, p_stone, dPx, dPy, ts.w).r;
			nsum += bw.a * (flat_y_normal(tex_cobble_normal, p_stone, dPx, dPy, ts.w, Ng, normal_scale) - Ng);
		} else {
			rough += bw.a * 0.9;
		}
		n_world = normalize(nsum);
		own_normal = true;
		// clods and ruts as relief: the normal leans with the screen-space slope of mire_h (no geometry), fading with distance
		vec3 r1 = cross(dPy, n_world);
		vec3 r2 = cross(n_world, dPx);
		float det = dot(dPx, r1);
		float relief_k = 1.0 - smoothstep(mix(12.0, 7.0, mire), mix(30.0, 22.0, mire), dist);
		if (abs(det) > 0.0000001) {
			// P3-81: where a stone shows the height drops to it within one pixel, a cliff the normal drew as a dark stitch
			// along the paving. Mud has no slope steeper than one in one: by day such a step leans nothing. Only where paving
			// lies: a road's ruts keep theirs (flattened, a steep one caught the sky as a pale line).
			vec2 rise = vec2(dFdx(mire_h), dFdy(mire_h));
			vec2 steep = abs(rise) / max(vec2(length(dPx), length(dPy)), vec2(0.000001));
			// The paving's own relief moves that edge from one pixel to the next, so close to the eye gentler steps count too.
			vec2 cliff = mix(vec2(1.0, 2.0), vec2(0.4, 0.9), near_k);
			rise *= 1.0 - (paved_here ? max(day_k, near_k) : 0.0) * smoothstep(vec2(cliff.x), vec2(cliff.y), steep);
			n_world = normalize(abs(det) * n_world - sign(det) * relief_k * (rise.x * r1 + rise.y * r2));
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
		albedo *= tint.rgb * v_tone;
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

	float house_fill = 0.0;
	float house_gloss = 1.0;
	if (!splat_mode) {
		house_fill = house_age(v_obj_pos, normalize(v_obj_n), UV, UV2, MODEL_MATRIX[3].xz, dist, albedo, rough, house_gloss);
		albedo *= mix(night_value, 1.0, day_k);
		house_fill += side_fill * day_k * day_k * (1.0 - smoothstep(0.35, 0.75, abs(normalize(v_world_n).y)));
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
	float thr = puddle_level(g_wetness);
	float up = smoothstep(0.9, 0.985, v_world_n.y);
	float wet_px = fwidth(wet_n);
	float edge = max(puddle_edge, wet_px);
	// a track outside the plaza is by night what it was before the mud: the approved nights are judged on it. The one
	// exception holds on every road: the ruts' night sheen lies in patches (P3-96, night_sheen_*)
	float road_night = road_w * (1.0 - day_k) * (1.0 - smoothstep(0.1, 0.6, plaza_mud));
	// by day a single stone pressing through the mud leaves it muddy, or it stood as a black disc in the water
	float muddy = max(smoothstep(0.3, 0.7, mire), day_k * smoothstep(0.15, 0.38, mire));
	// by day, paving and mud know no round rain puddle: cut from bare noise it lay on them as pale discs. It fades in
	// strength with the light, its shape stays: none grows or shrinks at dusk
	float paved = day_k * max(smoothstep(0.05, 0.5, cobble_w), smoothstep(0.0, 0.15, mire));
	float puddle = smoothstep(thr, thr + edge, wet_n) * up * puddle_amount * wet_gate * (1.0 - muddy) * (1.0 - paved);   // mud has its own larger pools
	float water_depth = 1.0;      // 0 at a pool's shore, 1 where it is a few cm deep
	float pool = 0.0;             // MOOD-6: water in the hollows and ruts of churned ground, dry day or wet
	if (mire > 0.01) {
		// by day the hollows follow the carts' tracks; where one covers the ground wholly, the open ground is not read
		vec2 track_frame = vec2(0.0);
		float by_track = day_k > 0.0 ? mud_by_track(v_world_pos.xz, track_frame) : 0.0;
		float night_ground = (by_track < 1.0 || day_k < 1.0) ? mud_hollow(v_world_pos.xz, mire_clod, mire_fine) : 0.0;
		float day_ground = day_k > 0.0 ? mud_day_ground(v_world_pos.xz, night_ground, by_track, track_frame, mire_clod, mire_fine) : night_ground;
		float low_ground = mix(night_ground, day_ground, day_k);
		float clods = -mud_high * mud_shore;      // the mud's own clods stand out of the shallows
		float hollow = low_ground + mix(cart_rut, cart_fray, day_k) * mire_rut_water + clods;
		// (a derivative under the branch: at its edge the water's strength (muddy) is nought, so nothing shows of it)
		float shore = max(max(0.006, fwidth(hollow) * 0.7), mire_shore_day * day_k);
		float level = mud_level(g_wetness);
		float on = muddy * up * puddle_amount * mix(mire_pool_night, 1.0, max(day_k, g_wetness));
		float road_share = use_ctl ? smoothstep(0.3, 0.7, road_w) : 0.0;
		on *= mix(1.0, max(day_k, smoothstep(0.0, 0.35, g_wetness)), road_share);   // no water stands in a road's ruts on a dry night
		on *= mud_edge_dry(road_w, road_share, plaza_mud, day_k);
		float water = mud_water(v_world_pos.xz, day_ground + (day_k > 0.0 ? cart_fray : cart_rut) * mire_rut_water + clods, level, shore, road_share, day_k > 0.0 ? rut_day : rut_night, day_k > 0.0);
		if (day_k > 0.0 && day_k < 1.0) {
			// the night's water and the day's, one fading into the other at dusk and dawn
			water = mix(mud_water(v_world_pos.xz, night_ground + cart_rut * mire_rut_water + clods, level, shore, road_share, rut_night, false), water, day_k);
		}
		pool = water * on * (1.0 - stone_top);
		// the wet lip of the shore: a thin dark line round the water
		albedo *= 1.0 - mire_lip_day * smoothstep(level - mix(0.012, shore + 0.006, day_k), level - shore, hollow) * (1.0 - pool) * on * day_k * (1.0 - road_share);
		// the sky in it is dimmer in the shallows, so a pool has no pale outline
		water_depth = mix(smoothstep(level, level + mix(0.035, rain_shallow_day, day_k * smoothstep(0.6, 1.0, g_wetness)), hollow), 1.0, road_share);
		puddle = max(puddle, pool);
	}
	// the rain on the paving stands in its joints, along the low ground
	float jointed = 0.0;
	if (cobble_w > 0.05 && day_k > 0.0 && wet_gate > 0.0) {
		jointed = joint_water * (1.0 - smoothstep(0.45, 0.8, stone_ao)) * smoothstep(0.4, 0.62, nz_fbm2(v_world_pos.xz * 0.8 + 57.0))
				* smoothstep(0.85, 1.0, cobble_w) * cobble_w * day_k * up * puddle_amount * wet_gate;
		if (jointed > puddle) {
			puddle = jointed;
			water_depth = 0.5;
		}
	}
	// MOOD-6: by day every pool and joint is the same water; below a mire of .5 it lost its sky and lay as a black hole
	bool mud_water_here = mire > 0.5 || (day_k > 0.0 && max(pool, jointed) > 0.0);
	float open_square = mire_square_evening * (1.0 - smoothstep(14.0, 18.0, length(v_world_pos.xz)));
	albedo = mix(albedo, vec3(mire_tone * (1.0 + mire_tone_rain * smoothstep(0.72, 1.0, g_wetness))), (1.0 - (1.0 - mire_even) * (1.0 - open_square)) * mire * day_k);
	albedo = max(albedo, vec3(mire_floor * mire * day_k));
	// the overcast sky lights a clod by how much of it the clod faces, and packed earth is paler on its crowns
	albedo *= 1.0 + day_k * (mud_high * 0.9 - mud_slopes * mud_lean * 2.0 + 0.1 * mud_slopes * earth_mud - 0.25 * mud_slopes * cobble_w);
	// the mud creeps over the square's patches of cobble through the joints: ragged islands, not pale stains
	float creep = cobble_w * (1.0 - min(2.0 * yard_k, 1.0)) * day_k;
	if (creep > 0.0) {
		creep *= smoothstep(0.35, 0.75, 1.0 - stone_ao + 0.7 * smoothstep(0.45, 0.75, nz_fbm2(v_world_pos.xz * 2.3 + 83.0)));
		albedo = mix(albedo, vec3(mire_tone), 0.85 * creep);
	}
	albedo *= mix(1.0, mix(0.5, mix(mix(wet_albedo_day, mire_wet_albedo_day, mire), 1.0, cobble_w), day_k), wet);   // by day paving is darkened once, wet or dry: twice it went black
	rough = rough * (1.0 - 0.35 * wet);
	albedo *= mix(1.0, mix(0.9, 0.7, road_night), wet * road_w);   // wet gravel is darker than dry, never paler
	albedo *= mix(1.0, mire_day_tone, day_k * max(mire, 0.7 * earth_mud));
	albedo *= mix(1.0, rain_mud_dark, day_k * smoothstep(0.6, 1.0, g_wetness) * max(mire, 0.7 * earth_mud));
	albedo *= (1.0 + 0.3 * lip);
	float night_rain_mud = plaza_mud * (1.0 - day_k) * g_wetness;
	// the paving beyond the square is judged apart: the church's forecourt, not the inn's yard
	float outer = smoothstep(16.0, 21.0, length(v_world_pos.xz)) * (1.0 - min(2.0 * yard_k, 1.0));
	float rain_gain = mix(mire_night_rain_gain, mire_night_rain_far, outer);
	albedo *= mix(1.0, rain_gain, night_rain_mud);
	// by the lamp and not by the eye's distance: with no lamp lit, no darker patch of ground walks with the player
	v_lamp_diffuse = mix(1.0, mire_night_rain_lamp, night_rain_mud) / mix(1.0, rain_gain, night_rain_mud);
	albedo = mix(albedo, vec3(luma(albedo)), mire_night_grey * plaza_mud * (1.0 - day_k));
	albedo *= mix(1.0, mix(mire_night_gain * mix(mire_night_near, mire_night_far, outer), yard_mud_night_gain, yard_k), plaza_mud * (1.0 - day_k));
	albedo *= 1.0 - mix(square_stone_darken, yard_stone_darken, min(2.0 * yard_k, 1.0)) * day_k * cobble_w;
	albedo *= mix(1.0, mix(yard_bare_night_gain.x, yard_bare_night_gain.y, g_wetness), min(2.0 * yard_k, 1.0) * (1.0 - cobble_w) * (1.0 - day_k));   // earth and mud where turf stood
	albedo *= 1.0 + ((yard_night_lift + yard_night_rain_lift * g_wetness) * (1.0 - day_k) - yard_day_darken * day_k) * cobble_w * yard_k;   // the inn yard's stones: darker by day, and by night as bright as the grass they replaced
	// the paving's darkening is for daylight: in the low light of dawn and dusk it is taken back, before the night's own
	float low_light = (smoothstep(17.0, 18.2, g_time_of_day) + 1.0 - smoothstep(6.8, 8.2, g_time_of_day)) * day_k * smoothstep(0.7, 0.95, cobble_w);    // real paving only: a single stone lifted lay as a pale spot
	albedo *= 1.0 + paving_dusk_lift * low_light;
	rough = mix(rough, mire_roughness, mire * 0.8 * mire_act * (1.0 - road_night));
	flat_k = max(wet * mix(0.25 * (2.0 - mire), 0.5, road_night) * (1.0 - cobble_w * day_k), mix(puddle, smoothstep(0.0, 0.5, puddle), day_k));   // wet mud keeps its clods
	float rim = smoothstep(thr - 0.14, thr, wet_n) * (1.0 - puddle) * up * puddle_amount * wet_gate * (1.0 - muddy) * (1.0 - paved);
	// PM1-R5-R: by day a puddle is not a hole: a dark body, plus the mirrored sky added below
	albedo *= mix(1.0, mix(puddle_body_night, mix(puddle_body, mire_water_body, float(mud_water_here)), day_k), puddle * (1.0 - paving_dusk_show * low_light)) * mix(1.0, 0.72, rim);
	rough = mix(rough, rough * 0.6, rim);
	albedo *= mix(1.0, road_rain_dim, road_w * wet * day_k * (1.0 - puddle));    // the lanes' wet mud was paler than the grass
	// by day the gloss comes where the water is whole: on a half-wet, still rough shore it sparkled as a white rim
	rough = mix(rough, puddle_roughness, puddle * (1.0 - day_k));     // by night smooth water; by day no gloss (it mirrored the dark in the middle of a pool, a black eye): the sky it shows is added below
	metal *= 1.0 - puddle;
	rough = mix(rough, max(rough, 0.4), road_w * (1.0 - puddle));   // gravel keeps a roughness floor: only puddles are mirrors

	if (own_normal) {
		vec3 nf = normalize(mix(n_world, v_world_n, flat_k));
		NORMAL = normalize((VIEW_MATRIX * vec4(nf, 0.0)).xyz);
	} else {
		NORMAL_MAP_DEPTH = normal_scale * (1.0 - flat_k);
	}

	if (honed_from_x > 0.0) {
		float honed = smoothstep(honed_from_x - 0.004, honed_from_x + 0.004, v_obj_pos.x);
		albedo = mix(albedo, albedo * 2.4 + 0.025, honed);
		rough = mix(rough, 0.34, honed);
	}
	// M2-11: blood on held weapons and other things that move (instance uniforms blood_amount, blood_dry)
	float blood_spec = 1.0;
	// only metal takes blood (blade, tines, spikes; grips, shafts and guards of wood never), from the tip down
	float blood_metal = smoothstep(0.03, 0.08, metallic);
	float blood_zk = blood_zone_k(v_obj_pos, blood_amount, blood_zone, nz_value(v_obj_pos.xz * 70.0 + v_obj_pos.y * 23.0));
	float blood_cov = blood_apply(v_obj_pos, 0.5, blood_amount, blood_dry, blood_zk * blood_metal, step(0.0001, blood_zone.y), albedo, rough, blood_spec);
	metal *= 1.0 - blood_cov * 0.9;
	if (blood_zone.y >= 10.0 && blood_amount > 0.0) {
		// a crushed head's blood and hair, wiped over the wood: broad blotches in the zone, dragged out along the haft
		float smear_n = nz_value(v_obj_pos.xz * 38.0 + v_obj_pos.y * 9.0) * 0.65 + nz_value(v_obj_pos.zy * vec2(120.0, 45.0)) * 0.35;
		float reach = clamp(blood_amount * 2.5, 0.0, 1.0);
		float smear = smoothstep(0.62 - 0.2 * reach, 0.74 - 0.2 * reach, smear_n) * blood_zk;
		// (a red the grade still sees; browner it read as a stain in the wood)
		albedo = mix(albedo, mix(mix(vec3(0.115, 0.002, 0.016), vec3(0.042, 0.002, 0.008), nz_value(v_obj_pos.xy * 90.0 + v_obj_pos.z * 60.0)),
				vec3(0.028, 0.008, 0.005), clamp(blood_dry, 0.0, 1.0)), smear * 0.92);
		rough = mix(rough, 0.45, smear);
		if (blood_zone.y >= 20.0) {
			// hair off a broken head: locks of dark strands stuck across the head of the club in their own blood
			float theta = atan(v_obj_pos.z, v_obj_pos.x);
			float lock_n = nz_value(vec2(theta * 1.6, v_obj_pos.y * 11.0) + 4.0);
			float lock = smoothstep(0.42, 0.56, lock_n) * blood_zk * clamp(blood_amount * 3.0, 0.0, 1.0);
			float lane = (theta * 0.045 + 0.010 * sin(v_obj_pos.y * 47.0) + v_obj_pos.y * 0.55) / 0.0075;
			float own = nz_value(vec2(floor(lane) * 7.3, 2.1));
			float strand = (1.0 - smoothstep(0.16, 0.30, abs(fract(lane + 0.3 * sin(v_obj_pos.y * 120.0 + own * 6.0)) - 0.5)))
					* step(0.36, nz_value(vec2(floor(lane) * 3.1, v_obj_pos.y * 15.0 + own * 9.0)));
			// the clot that holds them
			float clot = smoothstep(0.52, 0.66, lock_n) * blood_zk;
			albedo = mix(albedo, vec3(0.075, 0.001, 0.010), clot * 0.9);
			albedo = mix(albedo, vec3(0.002, 0.0015, 0.001), strand * lock);
			rough = mix(mix(rough, 0.55, clot), 0.95, strand * lock);
			blood_spec *= 1.0 - strand * lock;
		}
	}
	v_held_blood = blood_cov * step(0.0001, blood_zone.y);   // VIS-26: see light()
	// Far terrain is fogged like the backdrop and the far trees, never paler than the sky behind it (terrain only).
	vec3 far_em = vec3(0.0);
	float far_wood = 0.0;    // how far the terrain's edge is drawn as the backdrop beyond it
	if (splat_mode && use_ctl) {
		float edge_k = far_edge_k(v_world_pos.xz);
		float far_w = far_hill_near(dist, edge_k) * smoothstep(far_fog_radius.x, far_fog_radius.y, length(v_world_pos.xz));
		if (far_w > 0.0) {
			vec3 far_albedo = albedo;
			far_em = far_fog(dist, (INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).y, v_world_pos, far_mist_ground_share(normalize(v_world_n).y), far_albedo) * far_w;
			albedo = mix(albedo, far_albedo, far_w);
			far_wood = far_w * edge_k * (1.0 - clamp(au_road * 1.5, 0.0, 1.0));
		}
	}
	float trunk_mist = 0.0;
	if (takes_far_mist) {
		trunk_mist = far_mist_amount(dist, v_world_pos);
		far_em = far_mist_over(dist, trunk_mist, albedo);
	}
	// VIS-36: under and around the turf, and where it would grow further off, the ground takes its tone. By day only.
	float sward_under = 0.0;
	if (splat_mode && use_ctl && sward_ground_value < 1.0 && day_k > 0.0) {
		vec4 turf = sward_tint(albedo, splat_map, ground_read, v_world_pos.xz, (v_world_pos.xz - splat_origin) / splat_size,
				dist, v_world_n.y, day_k);
		// VIS-36 with MOOD-6: churned mud takes no tone of turf
		albedo = mix(turf.rgb, albedo, mire);
		sward_under = turf.a * (1.0 - mire);
	}
	// LORE-5: stubble on the fields, fallen leaves, white frost (inc/autumn.gdshaderinc)
	float au_frost_k = 0.0;
	if (splat_mode && use_ctl) {
		vec2 gxz = v_world_pos.xz;
		vec4 msk = autumn_mask_on ? textureLod(sward_mask, (gxz - splat_origin) / splat_size, 0.0) : vec4(0.0, 0.0, 0.0, 0.5);
		float au_open = au_soil * (1.0 - clamp(au_road * 1.5, 0.0, 1.0)) * (1.0 - clamp(mire * 1.5, 0.0, 1.0)) * (1.0 - puddle);
		vec4 field = au_field(gxz);
		float stubble = field.x * au_open * smoothstep(0.75, 0.9, v_world_n.y);
		if (stubble > 0.0) {
			float tone = luma(albedo);
			// rows of cut straw, dark earth between; finer than a few pixels they become their mean
			float fine = 1.0 - smoothstep(0.07, 0.2, au_px);
			// no ruled lines: the rows wander, thin out in patches and are made of single tufts of cut straw
			float wander = 3.4 * (nz_value(gxz * 0.7) - 0.5) + 1.6 * (nz_value(gxz * 3.3 + 41.0) - 0.5);
			float wave = sin(field.y * 6.2832 / AU_ROW_M + wander * fine);
			float stand = mix(0.25, 1.0, smoothstep(0.28, 0.66, nz_value(gxz * 0.8 + 9.0)));
			float row = mix(0.4, smoothstep(-0.2, 0.8, wave), fine) * stand;
			float clumps = mix(0.5, smoothstep(0.42, 0.66, nz_value(gxz * 10.0)), 1.0 - smoothstep(0.03, 0.09, au_px));
			float straw_k = row * (0.1 + 1.9 * clumps) + 0.45 * smoothstep(0.68, 0.82, nz_value(gxz * 6.3 + 77.0)) * fine;
			vec3 earth = au_earth_tint * tone * au_earth_value * (0.55 + 0.6 * nz_value(gxz * 3.7 + 19.0) + 0.3 * nz_value(gxz * 17.0));
			vec3 straw = au_straw_tint * tone * mix(au_straw_night, au_straw_value, day_k) * (0.75 + 0.5 * nz_value(gxz * 23.0 + 5.0));
			vec3 field_col = mix(earth, straw, clamp(straw_k, 0.0, 1.0));
			albedo = mix(albedo, field_col, stubble);
			// the rows stand up a little: the light catches one side of each
			float lean = cos(field.y * 6.2832 / AU_ROW_M + wander * fine) * 0.22 * stand * fine * stubble;
			NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(field.z * lean, 0.0, field.w * lean, 0.0)).xyz);
			rough = mix(rough, 0.95, stubble);
			sward_under *= 1.0 - stubble;
		}
		// fallen leaves: in the ruts, along the walls, under the broad-leaved trees
		float wall = smoothstep(0.1, 0.45, msk.r) * (1.0 - smoothstep(0.55, 0.8, msk.r));
		float drift = max(max(max(smoothstep(0.08, 0.5, au_rut), au_verge * 0.85), wall * 0.9), msk.b);
		drift *= smoothstep(0.32, 0.6, nz_fbm2(gxz * 0.55 + 133.0)) * (1.0 - puddle) * smoothstep(0.8, 0.95, v_world_n.y);
		drift = max(drift, 0.02 * au_soil);   // a stray one anywhere
		if (drift > 0.015) {
			float near = 1.0 - smoothstep(au_leaf_far * 0.6, au_leaf_far, dist);
			float leaf_tone = clamp(luma(albedo), mix(0.008, 0.03, day_k), 0.09);
			vec2 leaf = near > 0.0 ? au_leaves(gxz, drift * au_leaf_share, au_px / 0.085) : vec2(0.0);
			vec3 brown = vec3(1.28, 0.96, 0.68) * leaf_tone * mix(0.7, mix(1.5, 3.2, day_k), leaf.y);
			albedo = mix(albedo, brown, leaf.x * near);
			// further off a drift is a dull brown stain
			albedo = mix(albedo, vec3(1.2, 0.97, 0.75) * leaf_tone * 1.1, (1.0 - near) * drift * 0.45);
			rough = mix(rough, 0.55, leaf.x * near);
		}
		// white frost, on flat open ground first
		if (g_frost > 0.0 && v_world_n.y > 0.8) {
			float patch_n = nz_fbm2(gxz * 0.23 + 211.0) + 0.35 * (nz_value(gxz * 1.9 + 7.0) - 0.5);
			float weight = msk.a * (1.0 - 0.6 * au_forest) * smoothstep(0.8, 0.97, v_world_n.y);
			au_frost_k = au_frost(weight, patch_n) * (1.0 - puddle) * (1.0 - 0.8 * au_rut) * (1.0 - 0.45 * au_road)
					* (0.4 + 0.6 * au_soil);
			// speckled: rime sits on every stalk and clod of its own, it is no sheet of snow
			float grain = mix(0.8, 1.7 * smoothstep(0.3, 0.75, nz_value(gxz * 27.0)) + 0.5 * nz_value(gxz * 6.0),
					1.0 - smoothstep(0.02, 0.09, au_px));
			albedo = au_rime(albedo, au_frost_k * grain, g_time_of_day, au_frost_night, au_frost_dawn);
			rough = mix(rough, 0.9, au_frost_k * au_first_light(g_time_of_day));
		}
	}
	if (far_wood > 0.0) {
		vec3 wood = far_canopy(v_world_pos);
		vec3 wood_em = far_fog(dist, (INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).y, v_world_pos, far_mist_ground_share(normalize(v_world_n).y), wood);
		albedo = mix(albedo, wood, far_wood);
		far_em = mix(far_em, wood_em, far_wood);
		ao_v = mix(ao_v, 1.0, far_wood);
		NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * vec4(normalize(v_world_n), 0.0)).xyz), far_wood));
	}
	ALBEDO = albedo;
	// P3-84: by day the wet mud glittered white on its banks. Its shine stays, broad: a floor, and more where the
	// normal turns quickly from pixel to pixel. Water keeps its own.
	// (derivatives are read before the branch on what varies from pixel to pixel)
	vec3 turn_x = splat_mode ? dFdx(NORMAL) : vec3(0.0);
	vec3 turn_y = splat_mode ? dFdy(NORMAL) : vec3(0.0);
	if (splat_mode && day_k > 0.0 && (mire > 0.0 || wet > 0.0)) {
		float calm = max(rough, mire_day_rough);
		calm = sqrt(calm * calm + min(mire_glint_aa * (dot(turn_x, turn_x) + dot(turn_y, turn_y)), 0.12));
		// the banks beside a lane are half road, half verge: any mud or wet unpaved earth takes it, turf too; not rock or paving
		rough = mix(rough, calm, max(smoothstep(0.0, 0.3, mire), wet * clamp(1.0 - cobble_w - rock_w, 0.0, 1.0)) * day_k * (1.0 - puddle));
	}
	// the inn yard's water is no perfect mirror at night: its lamp stood in it as a candle's flame
	ROUGHNESS = clamp(max(rough, max(roughness_min, inn_pool_night_rough * min(2.0 * yard_k, 1.0) * (1.0 - day_k))), 0.02, 1.0);
	// Moon sheen on the wet track: glossy ruts pick up a pale cold reflection at night, strongest at grazing view.
	float night_k = clamp(smoothstep(19.6, 20.6, g_time_of_day) + (1.0 - smoothstep(4.4, 5.6, g_time_of_day)), 0.0, 1.0);
	float graze = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	vec3 sheen = vec3(0.36, 0.44, 0.56) * sheen_k * night_k * sheen_energy * (0.35 + 0.65 * graze);
	// water by day: it mirrors the overcast sky by view angle (dark underfoot, sky at a shallow view); night keeps the dark water.
	// Away from full day the mirrored sky is dim: a constant pale glow on flat patches read as snow (VIS-3)
	float noon_k = smoothstep(6.0, 9.0, g_time_of_day) * (1.0 - smoothstep(15.0, 18.0, g_time_of_day));
	float mirror_k = mix(puddle_sky_underfoot, 1.0, pow(graze, puddle_sky_power));
	mirror_k *= 1.0 - puddle_treeline * smoothstep(puddle_treeline_start, 0.9, graze);
	float sky_hour_k = day_k * g_sky_water;   // the mirrored sky fades with the one seen
	vec3 sky_col = mix(puddle_sky_low, puddle_sky_day * mix(1.0, puddle_sky_cobble, cobble_w), noon_k) * sky_hour_k;
	float per_metre = wet_px / max(length(fwidth(v_world_pos.xz)), 0.0001); // how fast the noise climbs from the edge inward
	vec3 sky_puddle = vec3(0.0);
	// only where water stands: the ripple and line noise costs nothing on walls, roofs and dry ground
	if (mud_water_here && puddle > 0.0) {
		vec3 to_eye = normalize(CAMERA_POSITION_WORLD - v_world_pos);
		float fres = mix(mire_water_f0, 1.0, pow(1.0 - clamp(to_eye.y, 0.0, 1.0), mire_water_power));
		// what stands against the sky in the water: ragged shapes by the direction looked in, taller in the distance's mirror
		// the mud under the water shakes the picture, so no shape in it has a ruled side
		float az = atan(to_eye.x, to_eye.z) + (mire_clod - 0.5) * 0.05;
		float skyline = dist < mire_far ? mix(mire_skyline * smoothstep(0.42, 0.72, nz_value(vec2(az * 17.0, 0.5)) * 0.75 + nz_value(vec2(az * 61.0, 3.5)) * 0.25), mire_skyline * 0.4, smoothstep(mire_far - 10.0, mire_far, dist)) : mire_skyline * 0.4;
		float open_k = mix(0.2, 1.0, smoothstep(skyline - 0.02, skyline + 0.02, to_eye.y));
		float still = 1.0;
		if (g_wetness > 0.8) {
			// the drops roughen the water: it gives the sky back in a restless pattern, and far off as its mean
			float beat = 0.6 * nz_value(v_world_pos.xz * 11.0 + TIME * vec2(1.1, -0.8)) + 0.4 * nz_value(v_world_pos.xz * 27.0 - TIME * vec2(1.7, 1.3));
			still = mix(mix(rain_water_beat.x, rain_water_beat.y, smoothstep(0.3, 0.75, beat)), 0.5 * (rain_water_beat.x + rain_water_beat.y), smoothstep(14.0, 34.0, dist) * 0.7);
			still = mix(1.0 + 0.3 * (nz_value(v_world_pos.xz * 3.1 + TIME * 0.7) - 0.5) * (1.0 - smoothstep(10.0, 25.0, dist)), still, day_k);
		}
		sky_puddle = mire_water_sky * sky_hour_k
				* fres * open_k * still * puddle * mix(mix(0.5, 0.15, day_k * smoothstep(0.6, 1.0, g_wetness)), 1.0, water_depth);
		// a rainy night's water gives back a faint glint here and there
		if (day_k < 1.0 && dist < mire_far) {
			sky_puddle += night_water_glint * vec3(0.010, 0.012, 0.016) * (1.0 - day_k) * g_wetness * puddle * open_k
					* smoothstep(0.62, 0.8, nz_value(v_world_pos.xz * 1.7 + 41.0));
		}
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
		line *= up * puddle_amount * wet_gate * (1.0 - paved);
		sky_puddle = sky_col * (puddle * mirror_k * ripple_k + line * puddle_line);
	}
	// wet paving by day: the stones' tops catch a little sky, the joints stay darkest
	if (cobble_w * day_k * wet > 0.0) {
		sky_puddle += sky_col * (paving_sheen * cobble_w * day_k * wet * smoothstep(0.5, 0.85, stone_ao) * (0.35 + graze) * (1.0 - puddle));
	}
	// MOOD-6: wet mud is near black, so its form comes from a soft sheen of the same sky on the clods that face it
	if (mire > 0.01) {
		float clod = mix(smoothstep(0.3, 0.75, mire_clod), 0.5, open_square);
		sky_puddle += sky_col * (mire_sheen * mire * (1.0 + mire_rain_sheen * g_wetness) * (1.0 - puddle) * (graze + 0.5 * lip) * clod);
	}
	// a day's rain leaves the mud nearly black, and what turns away from the eye gives the sky back in broken patches
	float soaked = day_k * smoothstep(0.6, 1.0, g_wetness);
	if (soaked > 0.0 && max(mire, earth_mud) > 0.01) {
		float turned = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rain_mud_power);
		// in lumps of a hand's breadth, in some places more than in others; far off as their mean
		float lumps = smoothstep(0.42, 0.72, 0.65 * nz_value(v_world_pos.xz * vec2(9.0, 7.0) + 59.0) + 0.35 * nz_value(v_world_pos.xz * 21.0 + 13.0));
		lumps = mix(lumps, 0.45, smoothstep(12.0, 28.0, dist));
		float film_here = lumps * mix(0.35, 1.0, smoothstep(0.3, 0.7, nz_fbm2(v_world_pos.xz * 0.9 + 59.0)));
		sky_puddle += mire_water_sky * sky_hour_k * (soaked * rain_mud_sheen * max(mire, 0.7 * earth_mud) * (1.0 - puddle) * turned * film_here);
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
		float band = exp(-sq((up - 0.15) * 3.0)) * (0.5 + 0.5 * smoothstep(-0.6, 0.6, side));
		float dark_k = smoothstep(0.05, -0.8, up);
		vec3 hi = mix(vec3(1.0, 0.76, 0.52), vec3(0.86, 0.92, 1.0), day_k);
		vec3 lo = mix(vec3(0.38, 0.45, 0.58), vec3(0.50, 0.55, 0.62), day_k);
		vec3 env = mix(lo, hi, sky * sky) * (0.06 + 0.30 * sky + 0.40 * band) * mix(0.24, 0.5, day_k) * (1.0 - 0.85 * dark_k);
		vm_env = min(env * smoothstep(0.03, 0.12, metallic) * (1.0 - 0.5 * rough) * (1.0 - blood_cov), vec3(0.32)) * vm_env_gain;
	}
	EMISSION = emission_color * emission_energy + sheen + sky_puddle + vm_env + far_em + albedo * ao_v * house_fill;
	METALLIC = metal;
	SPECULAR = specular * spec_k * blood_spec * (1.0 - 0.55 * puddle) * (1.0 - mix(0.5, wet_spec_cut, day_k) * max(wet, max(mire * 0.7 * mire_act, pool))) * (1.0 - 0.4 * road_w * (1.0 - puddle));   // wet ground reflects the sky: keep it from reading as frost
	// real reflections: as the day goes, standing water turns into a mirror of the lit windows and lanterns
	float mirror = g_puddle_mirror * (1.0 - day_k);
	SPECULAR = mix(SPECULAR, puddle_mirror_night, puddle * mirror);
	ROUGHNESS = mix(ROUGHNESS, puddle_mirror_roughness, smoothstep(puddle_mirror_from.x, puddle_mirror_from.y, puddle) * mirror);
	v_gloss = 1.0;
	if (yard_k > 0.0 && day_k < 1.0) {
		// the inn's lamp on its yard: gone from the dry stones, and broken into pieces on the wet ones. light() draws the
		// lamps' mirror, so SPECULAR does not reach it
		float yard_in = min(2.0 * yard_k, 1.0) * (1.0 - day_k);   // the whole yard: the bare earth by the path too
		float broken = smoothstep(0.42, 0.66, nz_value(v_world_pos.xz * 4.0 + 57.0));
		v_gloss = mix(1.0, mix(inn_dry_night_gloss, inn_wet_night_gloss * mix(0.2, 1.0, broken) * (1.0 - 0.6 * puddle), g_wetness), yard_in);
	}
	SPECULAR *= house_gloss;
	v_gloss *= house_gloss;
	SPECULAR *= mix(1.0, yard_day_spec, cobble_w * min(2.0 * yard_k, 1.0) * day_k);
	SPECULAR *= 1.0 - max(sward_ground_matte * sward_under, woods_matte * woods_seen);
	SPECULAR *= 1.0 - trunk_mist;
	// the backdrop is matt, but takes the open sky's faint light as anything of the engine's own does
	SPECULAR = mix(SPECULAR, 0.5, far_wood);
	ROUGHNESS = mix(ROUGHNESS, 1.0, far_wood);
	v_gloss *= (1.0 - far_wood);
	AO = mix(1.0, ao_v, ao_strength);
	AO_LIGHT_AFFECT = 0.6;
	if (ambient_share < 1.0) {      // less ambient only: the lamps' light keeps the same occlusion as before
		float share = ambient_share;
		if (ambient_door.w > 0.0) {
			share = mix(ambient_door_share, share, smoothstep(0.0, ambient_door.w, distance(v_world_pos.xz, ambient_door.xz)));
		}
		AO_LIGHT_AFFECT = 0.6 * (1.0 - AO) / max(1.0 - AO * share, 0.0001);
		AO *= share;
	}

	{       // the room's bounced light in place of a part of the flat ambient light; the lamps' own light stays as it was
		vec2 nm = NORMAL_MAP.xy * 2.0 - 1.0;
		vec3 bent = normalize((TANGENT * nm.x + BINORMAL * nm.y) * NORMAL_MAP_DEPTH + NORMAL * sqrt(max(1.0 - dot(nm, nm), 0.09)));
		vec4 room = room_bounce(v_world_pos, mat3(INV_VIEW_MATRIX) * bent);
		if (room != vec4(0.0, 0.0, 0.0, 1.0)) {
			EMISSION += ALBEDO * (1.0 - METALLIC) * ao_v * room.rgb;
			AO_LIGHT_AFFECT = AO_LIGHT_AFFECT * (1.0 - AO) / max(1.0 - AO * room.w, 0.0001);
			AO *= room.w;
		}
	}

	// hatch sample for light(): world/object anchored, faded with distance
	v_hatch = vec4(0.0);
	if (hatch_strength > 0.001 && fade > 0.01) {
		v_hatch = woodcut_sample(P, dPx, dPy, w3) * fade;
	}
}

void light() {
	// VIS-26, held blood only (v_held_blood is 0 everywhere else). SPECULAR_AMOUNT is the light's factor, not the material's: its
	// white sheen turned the stain copper under a lantern. A lamp a hand away also gets less of it, or it read as bright paint.
	vec3 lamp = LIGHT_IS_DIRECTIONAL ? LIGHT_COLOR : LIGHT_COLOR * mix(1.0, blood_held_lamp, v_held_blood);
	vec3 diffused = vec3(0.0);
	vec3 mirrored = vec3(0.0);
	woodcut_light(NORMAL, LIGHT, VIEW, lamp, ATTENUATION, ALBEDO, ROUGHNESS, METALLIC, SPECULAR_AMOUNT * (1.0 - v_held_blood),
			LIGHT_IS_DIRECTIONAL, v_hatch, diffused, mirrored);
	DIFFUSE_LIGHT += diffused * (LIGHT_IS_DIRECTIONAL ? 1.0 : v_lamp_diffuse);
	SPECULAR_LIGHT += mirrored * v_gloss;
}
