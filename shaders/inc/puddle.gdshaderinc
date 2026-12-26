// Where rain water stands (VIS-3). The ground (master_world) and the rain rings (rain_splash_draw) both
// read it here, so a ring can only land on water. Needs noise.gdshaderinc included first.
// MOOD-6: the churned mud of the square and the lanes and the pools in it are worked out here for both.

#define ROAD_SMOOTH    // the ground and the rings read the day's road finely (P3-81)
#include "res://shaders/inc/road_map.gdshaderinc"

const float PUDDLE_SCALE = 0.9;       // puddle noise cycles per metre
const float PUDDLE_THRESHOLD = 0.57;  // noise level where water stands in full rain (higher = less water)

float puddle_noise(vec2 world_xz) {
	return nz_fbm2(world_xz * PUDDLE_SCALE + 3.7);
}

// The noise level above which the ground holds water at this wetness: none until it really rains.
float puddle_level(float wetness) {
	return mix(1.05, PUDDLE_THRESHOLD, smoothstep(0.35, 1.0, wetness));
}

uniform sampler2D splat_map : filter_linear_mipmap, repeat_disable; // R mud, G forest floor, B rock, A cobble
uniform vec2 splat_origin = vec2(-512.0, -512.0);
uniform float splat_size = 1024.0;
uniform float splat_warp = 2.5;        // metres of noise warp on the splat lookup: ragged layer borders
uniform float ground_grunge : hint_range(0.0, 1.0) = 0.8;        // terrain: mud, litter and gravel patches, damp stains, dirt in the cobbles
uniform float puddle_amount : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D tex_cobble_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 splat_tile = vec4(3.0, 3.5, 5.0, 2.2);   // metres per tile: mud, forest floor, rock, cobble
uniform float mud_cover : hint_range(0.0, 1.0) = 1.0;            // share of the cobbles under mud between the patches that show (below 1 every
                                                                  // muddy pixel pays for the stone layer too)
uniform float cobble_patch = 0.67;                                // noise level above which stones show (higher = fewer)
uniform float cobble_patch_scale = 0.32;                          // patches per metre
uniform float cobble_single = 0.65;                              // score above which a single stone presses through the mud (lower = more stone)
uniform float cobble_single_show : hint_range(0.0, 1.0) = 0.4;   // ... and how far it is clear of it: dull, near the mud's own brightness
uniform float cobble_single_patch = 0.45;                         // the score's patches per metre: stones (and mud) lie in ragged groups
uniform float cobble_single_rand : hint_range(0.0, 1.0) = 0.3;    // ... each stone's own luck in the score
uniform float cobble_far_show = 0.045;                            // far off, where a stone is under a few pixels: the mean of all
uniform sampler2D cobble_stones : filter_nearest, repeat_enable;  // content_src/world/stone_map.py: tiles with tex_cobble
uniform vec2 cobble_cross = vec2(-5.8, -1.4);                     // the market cross (world x, z); the well stands at the origin
uniform vec4 inn_yard = vec4(12.2, 96.8, 4.5, 8.0);              // world x, z of the inn's cobbled yard, its core and outer radius (m)
uniform vec2 inn_mud_bare = vec2(0.58, 0.68);                    // share of bare path from which the yard's ground is churned mud
uniform vec3 inn_door = vec3(14.6, 95.0, 5.0);                    // world x, z of the inn's door and how far the mud before it reaches (m) *
uniform float inn_stone_step = 0.22;                              // m from a paving stone to its neighbour *
// * read only by the bake and its test: run content_src/world/inn_stones.py after a change
uniform sampler2D inn_bake : hint_default_black, filter_linear, repeat_disable;   // content_src/world/inn_stones.py
uniform float inn_bake_half = 10.5;                                // ... m each way from the yard's middle
uniform vec4 cart_track_0 = vec4(0.0, 25.0, -2.0, 6.0);          // cart tracks across the square: from x, z to x, z
uniform vec4 cart_track_1 = vec4(-2.0, 6.0, 7.0, -5.0);
uniform vec4 cart_track_2 = vec4(7.0, -5.0, 0.5, -24.0);
uniform vec4 cart_track_3 = vec4(-2.0, 6.0, -22.0, 9.0);
uniform vec4 cart_track_4 = vec4(3.0, 0.0, 23.0, 20.0);
uniform float cart_reach = 34.0;                                  // no cart track and no rut of one beyond this from the well (m)
uniform float cart_half_day = 0.7;                                // a road's wheel tracks by day, at least this far from its middle (m)
uniform float cart_gauge = 0.75;                                  // half the track gauge (m)
uniform float cart_rut_width = 0.2;
uniform float cart_rut_night : hint_range(0.0, 1.0) = 0.35;       // share of the cart tracks' depth seen on a dry night: full, they lie as ruled black lines
uniform float mire_pool_scale = 0.3;                              // hollows per metre: few and large
uniform float track_stretch = 3.0;                                // by day the hollows by a cart track are this much longer than wide
uniform float mire_pool_trim : hint_range(0.0, 0.1) = 0.025;      // by day the square away from the tracks holds less water
uniform float mire_pool_dry = 0.67;                               // noise level above which water stands on a dry day (higher = less) ...
uniform float mire_pool_wet = 0.6;                                // ... and in full rain
uniform float mire_rut_water : hint_range(0.0, 0.5) = 0.17;       // ruts fill first
uniform float mire_pool_night : hint_range(0.0, 1.0) = 0.12;      // how much of a dry day's pools stays on a dry night
uniform vec3 road_way_end = vec3(4.5, 12.0, 18.0);                // P3-82: the day's way into the square (half width, its end z, full z)
uniform vec2 road_way_run = vec2(0.95, 6.0);                      // ... its wheel tracks: m from the middle, and the z they run out to

float sq(float x) {
	return x * x;
}

// Metres from p to the segment s (from xy to zw).
float seg_dist(vec2 p, vec4 s) {
	vec2 d = s.zw - s.xy;
	return distance(p, s.xy + d * clamp(dot(p - s.xy, d) / max(dot(d, d), 0.0001), 0.0, 1.0));
}

// Where the splat map is read for a world point: warped, so the layer borders are ragged.
vec2 mud_suv(vec2 xz) {
	vec2 warp = vec2(nz_fbm2(xz * 0.15), nz_fbm2(xz * 0.15 + 31.0)) - 0.5;
	return (xz + warp * 2.0 * splat_warp - splat_origin) / splat_size;
}

// The road at xz from its control texel: x how much road, y its two wheel tracks by night, z 0 at the centre line, 1 at
// the edge, w the tracks by day. The night's follow the road's ragged edge, which bends a narrow road's two tracks into
// loops; the day's follow the road's line itself, two gentle tracks at least a cart's half gauge from its middle.
vec4 mud_road(vec2 xz, vec4 ctl, float day_k) {
	float edge_m = ctl.r * 8.0 - 3.0 + (nz_fbm2(xz * 1.1) - 0.5) * 0.7 + (nz_fbm2(xz * 0.23 + 8.0) - 0.5) * 2.4 * ground_grunge;
	float half_w = max(ctl.g * 4.0, 0.5);
	float road_k = (1.0 - smoothstep(-0.45, 0.55, edge_m)) * step(0.01, ctl.g);
	float dc = abs(edge_m + half_w);
	float rut = exp(-sq((dc - 0.38 * half_w) / (0.11 + 0.05 * half_w))) * road_k * (0.75 + 0.5 * nz_value(xz * 0.6));
	if (day_k <= 0.0) {
		return vec4(road_k, rut, clamp(dc / half_w, 0.0, 1.0), 0.0);
	}
	float line_m = ctl.r * 8.0 - 3.0;
	float line_c = abs(line_m + half_w) + (nz_value(xz * 0.45 + 5.0) - 0.5) * 0.14
			+ (nz_value(xz * 3.3 + 37.0) - 0.5) * 0.24 + (nz_value(xz * 9.0 + 19.0) - 0.5) * 0.1;    // ragged sides
	// the lane to the church door is a bier's way, no cart road: its tracks wander and break off, or they lay in the yard as ruled ditches
	float whole = 1.0;
	if (abs(xz.x) < 3.0 && xz.y > -40.0 && xz.y < -20.0) {
		float lane = (1.0 - smoothstep(2.2, 3.0, abs(xz.x))) * smoothstep(0.0, 1.5, min(xz.y + 40.0, -20.0 - xz.y));    // no step at its ends
		line_c += (nz_value(xz * vec2(0.3, 0.42) + 13.0) - 0.5) * 0.9 * lane;
		whole = mix(1.0, smoothstep(0.45, 0.68, nz_value(xz * vec2(0.8, 0.5) + 83.0)), lane);
	}
	float day_rut = whole * exp(-sq((line_c - max(0.38 * half_w, cart_half_day)) / (0.11 + 0.05 * half_w)))
			* (1.0 - smoothstep(-0.2, 0.4, line_m)) * step(0.01, ctl.g) * (0.75 + 0.5 * nz_value(xz * 0.6));
	day_rut *= 1.0 - road_cliff_near(xz, 0.7, 1.1);    // the track squeezed into the map's cliff drew a pale line
	// P3-82: the road map's carried-on way ends square at road_way_end.y. Cut off there it showed as an arc across the
	// square (the road's mud is darker and duller than the square's), so by day the road fades into the square before it.
	if (abs(xz.x) < road_way_end.x && xz.y > road_way_end.y - 2.0 && xz.y < road_way_end.z + 1.0) {
		float z = xz.y + (nz_fbm2(xz * 0.7 + 3.0) - 0.5) * 2.0;
		float k = mix(1.0, smoothstep(road_way_end.y, road_way_end.z, z), day_k);
		road_k *= k;
		rut *= k;
		day_rut *= k;
	}
	return vec4(road_k, rut, clamp(dc / half_w, 0.0, 1.0), day_rut);
}

// The stone of the paving at xz: x its own number (0 in a joint), yz the world place of its centre.
vec3 cobble_stone(vec2 xz) {
	vec2 uv = xz / splat_tile.w;
	vec3 m = textureLod(cobble_stones, uv, 0.0).rgb;
	vec2 centre = uv + (m.rg - 0.5) * 0.5;
	float own = m.b > 0.0 ? fract(m.b + dot(floor(centre), vec2(0.3719, 0.6181))) * 0.998 + 0.001 : 0.0;
	return vec3(own, centre * splat_tile.w);
}

// The share of the cobbles here that is under mud. Mud stops at the joints: a whole stone shows or none. Round the well
// and the cross the stones stand clear; elsewhere a few press through, dull, in ragged groups, and the joints stay mud.
// `far` 0..1: where stones are too small on screen to be told apart, their mean. (The maps do not tell the house walls.)
float mud_plaza(float cobble, vec2 xz, float far) {
	vec3 stone = cobble_stone(xz);
	vec2 at = stone.yz;
	float near = max(1.0 - smoothstep(3.0, 4.5, length(at)), 1.0 - smoothstep(1.8, 3.0, distance(at, cobble_cross)));
	float score = mix(nz_fbm2(at * cobble_single_patch + 29.0), stone.x, cobble_single_rand);
	float shows = cobble_single_show * step(cobble_single, score) * step(0.0001, stone.x);
	if (near > 0.0) {    // round the well and the cross the joints stand clear too (a joint is judged where it is)
		shows = max(shows, step(cobble_patch - 0.09, near * (0.45 + 0.7 * nz_fbm2(at * cobble_patch_scale + 13.0))));
	}
	return cobble * mud_cover * (1.0 - mix(shows, max(cobble_far_show, near * 0.6), far));
}

// 0..1 inside the inn's cobbled yard.
float mud_yard(vec2 xz) {
	float d = distance(xz, inn_yard.xy);
	return d < inn_yard.w + 2.0 ? 1.0 - smoothstep(inn_yard.z, inn_yard.w, d + (nz_value(xz * 0.7) - 0.5) * 3.0) : 0.0;
}

// The inn yard's paving is the bare path to its door: the turf (GrassField, from the unwarped splat) stands on everything
// else, so the churned fringe follows the path's edge, ragged, and is widest at the door. Which place and which stone is
// paving never changes, so it is worked out once (content_src/world/inn_stones.py, from inn_yard, inn_door,
// inn_stone_step and the splat map) and read from inn_bake.

// As far out as a stone of the inn's yard can reach from its middle: the yard's noisy edge and one stone.
bool mud_near_inn(vec2 xz) {
	return distance(xz, inn_yard.xy) < inn_yard.w + 2.3;
}

// The baked rule at a place: r how much it is paving, the yard judged there too, g what a whole stone centred there is (paving,
// or left to the mud; a single covered stone among paving stays paving, or it lay as a round patch with a pale ring).
// test_inn_yard holds the picture to the rule said again there.
vec2 mud_inn_baked(vec2 at) {
	return textureLod(inn_bake, (at - inn_yard.xy) / (2.0 * inn_bake_half) + 0.5, 0.0).rg;
}

// As on the square (mud_plaza): mud or stone by the whole stone, judged at the stone's centre. `far` 0..1: where stones
// are too small on screen to be told apart, the smooth field instead.
float mud_inn_stones(vec2 xz, float far) {
	if (!mud_near_inn(xz)) {
		return 0.0;
	}
	float field = mud_inn_baked(xz).r;
	if (far >= 1.0) {
		return field;
	}
	vec3 stone = cobble_stone(xz);
	return stone.x <= 0.0 ? field : mix(step(0.5, mud_inn_baked(stone.yz).g), field, far);
}

// 0..1 churned mud in the yard: a band where the turf gives way to the bare path (GrassField keeps its blades off it).
float mud_inn(vec2 xz, float yard, float stones) {
	if (yard <= 0.0) {
		return 0.0;
	}
	vec4 w = textureLod(splat_map, (xz - splat_origin) / splat_size, 0.0);
	float bare = w.r / max(w.r + w.g + w.b + w.a, 0.0001) + (nz_value(xz * 1.3 + 7.0) - 0.5) * 0.08;
	return smoothstep(0.0, 0.15, yard) * smoothstep(inn_mud_bare.x, inn_mud_bare.y, bare) * (1.0 - stones);
}

// The cart tracks across the square: x the wheel grooves, y the ridges of mud pushed up beside them.
vec2 mud_cart(vec2 xz) {
	if (dot(xz, xz) > cart_reach * cart_reach) {
		return vec2(0.0);
	}
	vec2 p = xz + (nz_value(xz * 0.17) - 0.5) * vec2(1.8, -1.8);   // no cart drives a ruled line
	float d = min(min(seg_dist(p, cart_track_0), seg_dist(p, cart_track_1)),
			min(seg_dist(p, cart_track_2), min(seg_dist(p, cart_track_3), seg_dist(p, cart_track_4))));
	return vec2(exp(-sq((d - cart_gauge) / cart_rut_width)), exp(-sq((abs(d - cart_gauge) - cart_rut_width * 1.7) / (cart_rut_width * 0.6))));
}

// P3-82: the way's two wheel tracks run on over the square's mud where the road's own fade out, and run out there.
float mud_way_tracks(vec2 xz) {
	if (abs(xz.x) >= 2.0 || xz.y <= road_way_run.y - 2.0 || xz.y >= road_way_end.z + 1.0) {
		return 0.0;
	}
	float n = nz_value(xz * 0.45 + 5.0);
	float side = abs(xz.x + (nz_value(xz * 0.3 + 71.0) - 0.5) * 0.5);
	float z = xz.y + (nz_fbm2(xz * 0.7 + 3.0) - 0.5) * 2.0;
	float line = exp(-sq((side - road_way_run.x + (n - 0.5) * 0.24) / 0.23));
	return line * (1.0 - smoothstep(road_way_end.z - 2.0, road_way_end.z, z)) * smoothstep(road_way_run.y - 1.0, road_way_run.y + 4.0, z)
			* (0.75 + 0.5 * nz_value(xz * 0.6));
}

// The way's tracks lie on the road's mud as on the square's: in the fade neither alone is whole.
float mud_cart_depth(vec2 xz, float groove, float plaza, float road, float day_k) {
	float worn = groove * smoothstep(0.2, 0.7, nz_value(xz * 0.45 + 31.0)) * smoothstep(0.1, 0.6, plaza);
	if (day_k > 0.0) {
		worn = max(worn, mud_way_tracks(xz) * smoothstep(0.1, 0.6, max(plaza, road)) * day_k);
	}
	return min(worn, 1.0);
}

// The height field whose highest parts (low ground) hold the mud's water, with a ragged shore.
// `fine` is nz_value(xz * 8.0), or 0.5 where it is too far to matter: the ground shares the one sample with its grit.
float mud_hollow(vec2 xz, float clod, float fine) {
	// bent first: a shore cut from the bare value lattice turned square corners close up
	vec2 bent = xz + (vec2(nz_value(xz * 0.9 + 19.0), nz_value(xz * 0.9 + 43.0)) - 0.5) * 1.6;
	return nz_fbm2(bent * mire_pool_scale + 11.0) + (clod - 0.5) * 0.09 + (fine - 0.5) * 0.045;
}

// A point by one segment of a cart track: x metres from it, y across it, z along it.
vec3 mud_frame(vec2 xz, vec4 s) {
	vec2 way = normalize(s.zw - s.xy);
	vec2 r = xz - s.xy;
	return vec3(seg_dist(xz, s), way.x * r.y - way.y * r.x, dot(r, way));
}

// The hollows by day: by a cart track they are drawn out along it, so water lies in long strips in and beside the ruts;
// away from the tracks the square holds a little less. `open_ground` is mud_hollow (ask it only if mud_by_track is below 1).
float mud_by_track(vec2 xz, out vec2 frame) {
	if (dot(xz, xz) > cart_reach * cart_reach) {
		frame = vec2(0.0);
		return 0.0;
	}
	vec3 best = mud_frame(xz, cart_track_0);
	float next = 1000.0;
	float which = 0.0;
	vec3 others[4] = vec3[4](mud_frame(xz, cart_track_1), mud_frame(xz, cart_track_2), mud_frame(xz, cart_track_3), mud_frame(xz, cart_track_4));
	for (int i = 0; i < 4; i++) {
		if (others[i].x < best.x) {
			next = best.x;
			best = others[i];
			which = float(i + 1);
		} else {
			next = min(next, others[i].x);
		}
	}
	frame = vec2(best.y * track_stretch, best.z + which * 23.0) * mire_pool_scale;
	// faded out 2 to 3 m from the track, and where two tracks are equally near
	return (1.0 - smoothstep(2.0, 3.0, best.x)) * smoothstep(0.0, 1.0, next - best.x);
}

float mud_day_ground(vec2 xz, float open_ground, float by_track, vec2 frame, float clod, float fine) {
	float low = open_ground - mire_pool_trim * (1.0 - smoothstep(14.0, 18.0, length(xz)));
	if (by_track > 0.0) {
		low = mix(low, nz_fbm2(frame + 11.0) + (clod - 0.5) * 0.09 + (fine - 0.5) * 0.045, by_track);
	}
	return low;
}

float mud_level(float wetness) {
	return mix(mire_pool_dry, mire_pool_wet, clamp(wetness, 0.0, 1.0));
}

// By day, off the square, no open-ground pool in the thin zone where a road's edge fades out: only that sliver of a large
// hollow showed, a pale line of even width along the edge. 1 elsewhere.
float mud_edge_dry(float road_w, float road_share, float plaza, float day_k) {
	return 1.0 - day_k * smoothstep(0.02, 0.2, road_w) * (1.0 - road_share) * (1.0 - smoothstep(0.05, 0.3, plaza));
}

// 0..1 water on churned mud. On a road it lies in the two wheel tracks, broken, with a mud crown between them; elsewhere
// in wide ragged pools, with a stone breaking the surface here and there.
float mud_water(vec2 xz, float hollow, float level, float shore, float road_share, float road_rut, bool by_day) {
	float open_pool = smoothstep(level - shore, level + shore, hollow);
	if (road_share > 0.0) {
		// the cuts along a track are read bent: a value noise's own contour can run straight across and end the water flat
		vec2 bent = xz + (vec2(nz_value(xz * 2.6 + 71.0), nz_value(xz * 2.6 + 113.0)) - 0.5) * 0.9;
		float line = smoothstep(0.55, 0.68, road_rut) * smoothstep(0.34, 0.44, nz_value(xz * 0.6 + 9.0));
		if (by_day) {
			// stretches of unequal length with mud between them, and ragged sides
			line = smoothstep(0.55, 0.68, road_rut + (nz_value(xz * 6.0 + 4.0) - 0.5) * 0.34)
					* smoothstep(0.45, 0.53, nz_value(bent * 0.35 + 9.0))        // long: a short piece lay as a round eye
					* smoothstep(0.26, 0.32, nz_value(bent * 0.8 + 23.0));       // ... broken here and there, never one even ribbon
		}
		float big = smoothstep(level + 0.09 - shore, level + 0.09 + shore, hollow);
		// by day no pool of its own on a road: only its few highest hollows held one, each a small round eye
		open_pool = mix(open_pool, max(line, by_day ? 0.0 : big), road_share);
	}
	if (open_pool <= 0.0) {
		return 0.0;
	}
	if (by_day) {
		return open_pool;    // no stone through it by day: the hole read as a black eye in the water
	}
	// the lattice is bent and frayed before the cut: a bare value noise cut near its peak left square stones
	vec2 q = vec2(xz.x * 5.0 + xz.y * 1.7, xz.y * 3.1) + 5.0 + (vec2(nz_value(xz * 9.0 + 2.0), nz_value(xz * 9.0 + 27.0)) - 0.5) * 1.1;
	return open_pool * (1.0 - smoothstep(0.88, 0.93, nz_value(q) + (nz_value(xz * 17.0 + 13.0) - 0.5) * 0.16));
}

// The crown of a paving stone, above the water in its joints: from the stone's own occlusion and how much stone is here.
float mud_stone_top(float stone_ao, float stone_share) {
	return smoothstep(0.55, 0.85, stone_ao) * smoothstep(0.2, 0.7, stone_share);
}

// The water at a world point from the textures alone, for the rain rings: the mud's pools on churned ground, the rain
// puddles elsewhere (`rain`, which the caller reads from puddle_noise). 0..1; the ground draws water in the same places.
float water_at(vec2 xz, float wetness, float rain, float day_k) {
	vec4 sw = textureLod(splat_map, mud_suv(xz), 0.0);
	sw /= max(sw.r + sw.g + sw.b + sw.a, 0.0001);
	vec4 road = mud_road(xz, road_texel((xz - splat_origin) / splat_size, day_k), day_k);
	float cobble = mix(sw.a, 0.0, road.x);
	float yard = mud_yard(xz);
	float stones = mud_inn_stones(xz, 0.0);
	float plaza = max(mud_plaza(cobble, xz, 0.0) * (1.0 - yard), mud_inn(xz, yard, stones));
	float mire = mix(max(plaza, road.x * (1.0 - yard)), min(plaza + road.x * (1.0 - yard), 1.0), day_k);    // as the ground sums them
	float muddy = max(smoothstep(0.3, 0.7, mire), day_k * smoothstep(0.15, 0.38, mire));
	float level = mud_level(wetness);
	float clod = nz_value(xz * 2.3);
	float fine = nz_value(xz * 8.0);
	float night_ground = mud_hollow(xz, clod, fine);
	float cart = mud_cart_depth(xz, mud_cart(xz).x, plaza, road.x * (1.0 - yard), day_k);
	float road_share = smoothstep(0.3, 0.7, road.x * (1.0 - yard));
	// as the ground does it: the night's water and the day's, one fading into the other at dusk and dawn
	float pool = 0.0;
	if (day_k < 1.0) {
		pool = mud_water(xz, night_ground + cart * mire_rut_water, level + 0.008, 0.006, road_share, road.y * (1.0 - yard), false);
	}
	if (day_k > 0.0) {
		vec2 frame;
		float by_track = mud_by_track(xz, frame);
		float day_ground = mud_day_ground(xz, night_ground, by_track, frame, clod, fine);
		float fray = min(cart * 1.7 * smoothstep(0.2, 0.8, nz_value(xz * 2.6 + 61.0)), 1.0);     // the ground's frayed ruts by day
		pool = mix(pool, mud_water(xz, day_ground + fray * mire_rut_water, level + 0.008, 0.006, road_share, road.w * (1.0 - yard), true), day_k);
	}
	pool *= muddy * mud_edge_dry(road.x * (1.0 - yard), road_share, plaza, day_k);
	// no water, and so no ring, on the stone tops of the inn's paving that the ground leaves dry
	float top = stones > 0.0 ? mud_stone_top(textureLod(tex_cobble_ao, xz / splat_tile.w, 0.0).r, stones) : 0.0;
	pool *= 1.0 - top;
	// by day the ground lays no round rain puddle on paving or mud (master_world), so no ring lands there
	float paved = day_k * max(smoothstep(0.05, 0.5, max(cobble, stones)), smoothstep(0.0, 0.15, mire));
	return max(rain * (1.0 - muddy) * (1.0 - paved), pool) * puddle_amount;
}
