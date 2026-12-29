shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, specular_schlick_ggx;
// Ground cover cards (PM1-R3-F). Baked patches of small cards (GrassMeshBuilder.build_cover) are laid on the terrain like the
// tufts of grass.gdshader (same masks, same density rules) but each card is one of six alpha-tested species from the atlas
// (assets/forged/groundcover/cover_atlas.png): 0 clover rosette, 1 plantain rosette, 2 broadleaf weed, 3 moss tuft,
// 4 dry grass, 5 stones and twigs. Which species grows where: yards trodden and bare (plantain, dry grass, stones), meadow
// lush (clover, weeds, plantain), road verges dusty (dry grass, stones), forest floor and wall bases mossy.

global uniform vec3 g_wind;
global uniform float g_time_of_day;
global uniform float g_wetness;
#include "res://shaders/inc/sward_density.gdshaderinc"
#include "res://shaders/inc/pit_cut.gdshaderinc"
#include "res://shaders/inc/leaf_green.gdshaderinc"
#define NZ_LATTICE
#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/road_jag.gdshaderinc"
uniform float green_amount : hint_range(0.0, 1.0) = 0.7;

group_uniforms world;
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform sampler2D splat_map : filter_linear, repeat_disable;      // R mud, G forest floor, B rock, A cobble
uniform sampler2D ground_ctl : filter_linear, repeat_disable;     // R road edge distance, G road half width, B meadow, A forest
uniform sampler2D road_map : filter_linear, repeat_disable;        // ground_road.png, the turf's road map, not a distance map (+0.55 m in named areas)
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform sampler2D mask_tex : filter_linear, repeat_disable;       // R building footprint (1 inside, 0.5 wall ring), G hole
uniform sampler2D cover_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D sward_tex : source_color, filter_linear_mipmap, repeat_disable;   // turf seen from above, one big flat card
uniform vec2 world_origin = vec2(-512.0, -512.0);
uniform float world_size = 1024.0;
uniform float height_texels = 1025.0;

group_uniforms level;
uniform vec2 fade_in = vec2(0.0, 0.0);
uniform vec2 fade_out = vec2(9.0, 14.0);
uniform float card_size_m = 0.4;
uniform float gain = 0.78;
uniform float desat = 0.62;
uniform vec2 sward_size_m = vec2(0.7, 1.55);    // the continuous sward underlay: card size range (m)

group_uniforms edge;
// VIS-36: the sward's outline is never a card's circle. The 1.5 m noise gives the patch its shape (read at the card's
// corners); in the outer half to one metre tufts drop out one by one (tuft_tex: every blade carries its tuft's rank), thinned
// by the 0.3 m noise, so the border ends in blades and single tufts. GrassTuning `sward_*`; GrassField mirrors the rules.
uniform sampler2D tuft_tex : filter_linear_mipmap, repeat_enable;
uniform float tuft_tile_m = 2.56;
uniform float sward_bias = 0.12;        // how far the patches reach past that share
uniform float edge_big_m = 1.5;         // size of the patch shapes
uniform float edge_small_m = 0.3;       // size of the clumping inside the edge zone
uniform float edge_small_share = 0.45;
uniform float edge_warp_m = 0.3;
uniform float edge_band = 0.65;          // noise margin of the edge zone (about 0.5 to 1 m)
uniform float turf_day_lift = 1.08;   // VIS-36: the turf by day against the approved night value (grass_tuning)
uniform float rim_bite = 0.35;        // by day the card rim is bitten unevenly: no rounded piece of outline
uniform float road_look_m = 3.0;     // VIS-36: a card rooted this far off a road touches none
uniform float road_fade = 1.2;        // by day: how far the outline margin drops on a road
uniform float edge_lift = 0.15;          // the outer blades are lighter (hue kept): a softer step to the pale ground
uniform float stray_share = 0.22;       // single tufts just outside a patch

group_uniforms look;
uniform vec3 terrain_grass : source_color = vec3(0.150, 0.175, 0.062);
uniform vec3 terrain_scree : source_color = vec3(0.230, 0.205, 0.160);
uniform vec3 terrain_forest : source_color = vec3(0.050, 0.062, 0.038);
uniform vec2 terrain_blend = vec2(6.0, 15.0);

varying float v_far;
varying vec3 v_terrain;
varying vec3 v_tint;
varying float v_rim;
varying float v_species;
varying vec3 v_sward;     // xy world position, z margin inside the patch (at this corner)

float gn(vec2 p) {
	return textureLod(noise_tex, p * 0.125, 0.0).r;
}

// How far inside a patch a point lies, in noise units; negative outside. The big noise alone: no small holes, no filaments.
// Both ends blend, so no ring of another cover moves with the player.
float sward_margin(vec2 p, float share) {
	vec2 w = p + (textureLod(noise_tex, p * 0.2375 + 0.31, 0.0).rg - 0.5) * edge_warp_m;
	float shape = gn(w / edge_big_m) + (gn(p * 0.09 + 71.0) - 0.5) * 0.15;
	float m = mix(0.1, 0.9, share) + sward_bias - shape;
	m = mix(-1.0, m, smoothstep(0.0, 0.08, share));
	return mix(m, 1.0, smoothstep(0.85, 1.0, share));
}

// Which tufts stand here: 1 the closed middle, 0 none.
float sward_edge_density(vec2 p, float margin) {
	if (margin >= 0.25 * edge_band) {
		return 1.0;
	}
	vec2 r = vec2(p.x * 0.825 - p.y * 0.565, p.x * 0.565 + p.y * 0.825);
	float small = gn(r / edge_small_m + 23.0);
	float d = clamp(margin / edge_band + 0.75 + (small - 0.5) * 2.0 * edge_small_share * (1.0 - smoothstep(0.0, 0.25 * edge_band, margin)), 0.0, 1.0);
	return d * smoothstep(0.0, 0.4, d);   // thin ground keeps fewer flecks
}

// A card's own rim loses tufts too: where one card ends the patch its circle must not show (inside, others cover it).
float sward_card_rim(float rr) {
	return 1.6 * (1.0 - smoothstep(0.18, 0.48, rr));
}

float h11(float n) {
	return fract(sin(n * 12.9898 + 78.233) * 43758.5453);
}

float ground_y(vec2 xz) {
	return textureLod(height_tex, (xz - world_origin + 0.5) / height_texels, 0.0).r;
}

// LORE-5: stubble fields carry no turf; rime before dawn
#include "res://shaders/inc/autumn.gdshaderinc"
varying float v_frost;
varying float v_sky;
#include "res://shaders/inc/sky_share.gdshaderinc"

void vertex() {
	float seed = fract(CUSTOM0.w + INSTANCE_CUSTOM.x);
	mat3 rot = mat3(MODEL_MATRIX);
	vec3 root_w = (MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz;
	v_sky = sky_share(root_w, vec3(0.0, 1.0, 0.0));
	vec2 rxz = root_w.xz;
	float cd = length(rxz - CAMERA_POSITION_WORLD.xz);
	float lodk = 1.0 - smoothstep(fade_out.x, fade_out.y, cd);

	vec2 wuv = (rxz - world_origin) / world_size;
	float gy = ground_y(rxz);

	// ---- what grows here (the density rules of grass.gdshader's cover level)
	vec4 sw = textureLod(splat_map, wuv, 0.0);
	sw /= max(sw.r + sw.g + sw.b + sw.a, 0.0001);
	// VIS-36: by day the turf reads road_map (ground_ctl as the game reads it, but the true road in a few areas), by
	// night ground_ctl as approved
	float day_k = smoothstep(5.2, 7.5, g_time_of_day) * (1.0 - smoothstep(18.0, 20.0, g_time_of_day));
	vec4 ctl;
	if (day_k >= 1.0) {
		ctl = textureLod(road_map, wuv, 0.0);
	} else {
		ctl = textureLod(ground_ctl, wuv, 0.0);
		if (day_k > 0.0) {
			ctl = mix(ctl, textureLod(road_map, wuv, 0.0), day_k);
		}
	}
	vec2 jag = road_jag(wuv, vec2(world_size));      // nought but at the lane's cliff (inc/road_jag): the grass goes with the mud
	if (day_k > 0.0 && jag != vec2(0.0)) {
		ctl.rg += (textureLod(road_map, wuv + jag, 0.0).rg - textureLod(road_map, wuv, 0.0).rg) * day_k;
	}
	vec4 msk = textureLod(mask_tex, wuv, 0.0);
	float edge_m = ctl.r * 8.0 - 3.0;
	float road_k = sward_road_k(edge_m, ctl.g);
	float verge = sward_verge(edge_m, ctl.g);
	float meadow = sward_meadow(noise_tex, rxz, ctl.b);
	float forest_k = ctl.a;
	float cobble = sward_paved(splat_map, wuv, sw.a, vec2(2.4) / world_size);
	float yard_k = sward_yard_k(sw.r * (1.0 - road_k));
	float cob_edge = smoothstep(0.04, 0.3, cobble) * (1.0 - smoothstep(0.5, 0.9, cobble));
	vec2 house = sward_house(msk.r);
	float inside_k = house.x;
	float ring_k = house.y;

	float c = mix(0.7, 1.0, smoothstep(0.1, 0.5, meadow));
	c *= 1.0 - 0.35 * forest_k;
	c *= 1.0 - smoothstep(0.25, 0.75, sw.b);
	c *= verge;
	c *= mix(0.8, 1.0, smoothstep(0.25, 0.6, gn(rxz * 0.33 + 17.0)));
	c = mix(c, 0.30 * c, yard_k);
	c = mix(c, cob_edge * 0.55, smoothstep(0.02, 0.35, cobble) * (1.0 - road_k));
	c = mix(c, 0.25 * c, ring_k);
	c *= 1.0 - inside_k;
	c *= 1.0 - smoothstep(0.3, 0.6, msk.g);
	// bare trodden patches and slow clearings
	c *= mix(0.55, 1.0, smoothstep(0.25, 0.6, gn(rxz * 0.33 + 17.0)));
	float unsown = 1.0 - au_field(rxz).x;
	float dens = clamp(c, 0.0, 1.0) * unsown;
	v_frost = g_frost > 0.0 ? au_frost(msk.a * (1.0 - 0.6 * forest_k), gn(rxz * 0.23 + 29.0)) : 0.0;
	bool alive = seed < dens * lodk && inside_k < 0.5;

	// ---- the sward underlay: a few clumps carry one big flat turf card, so the soil between the rosettes reads as grass.
	// Meadow and forest floor: nearly continuous; trodden yards, verges, roads, paving and floors: bare or a thin edge.
	bool is_sward = COLOR.g > 0.5;
	float sd = sward_density(meadow, forest_k, sw.b, verge, sward_patches(noise_tex, rxz), yard_k, cobble, ring_k, inside_k,
			msk.g) * unsown;
	// VIS-36: the patch the rosette stands in; shorter towards its edge, a few single tufts just outside
	float margin = sward_margin(rxz, sward_cover(sd, lodk));
	float edge_size = mix(0.6, 1.0, smoothstep(0.0, edge_band, margin));
	if (!is_sward && margin < 0.0 && margin > -edge_band && sd > 0.01) {
		alive = alive || (h11(seed * 7.3 + 1.7) < stray_share * lodk && inside_k < 0.5);
	}
	// every sward card over soil lives: the fragment cuts the patch out of them, and distance wears the patch down
	// instead of leaving single cards
	if (is_sward) {
		alive = h11(seed * 7.3 + 1.7) < smoothstep(0.0, 0.2, sd) && lodk > 0.001 && inside_k < 0.5 && margin > -0.9; // the root; blades reach to -0.78
	}
	alive = alive && !au_in_pit(rxz, is_sward ? 0.8 : 0.3);     // a turf card is broad: none reaches over an open grave

	// ---- which species
	float verge_dry = smoothstep(0.4, 1.6, edge_m) * (1.0 - smoothstep(2.4, 5.0, edge_m)) * step(0.01, ctl.g);
	float dry = smoothstep(0.62, 0.86, gn(rxz * 0.04 + 9.0)) * 0.6 + (1.0 - meadow) * 0.2 + verge_dry * 0.8;
	float lush = smoothstep(0.2, 0.7, meadow) * (1.0 - yard_k) * (1.0 - 0.6 * verge_dry);
	float patch_a = gn(rxz * 0.35 + 3.0);       // slow patches so one species forms drifts, not noise
	float patch_b = gn(rxz * 0.31 + 61.0);
	float w0 = lush * (0.35 + 1.1 * patch_a);                                                    // clover
	float w1 = 0.25 * lush + 0.65 * yard_k + 0.15;                                               // plantain
	float w2 = lush * (0.25 + 0.9 * patch_b) + 0.08;                                             // broadleaf weeds
	float w3 = forest_k * 1.4 + ring_k * 1.2 + 0.12 * smoothstep(0.55, 0.9, patch_a);            // moss
	float w4 = dry * 0.65 + verge_dry * 1.6 + yard_k * 0.55;                                      // dry grass
	float w5 = yard_k * 0.6 + verge_dry * 0.9 + cob_edge * 0.6 + 0.04 + smoothstep(0.1, 0.5, sw.b) * 1.0;   // stones, twigs
	float tot = w0 + w1 + w2 + w3 + w4 + w5;
	float pick = h11(seed * 91.7 + INSTANCE_CUSTOM.y * 13.0) * tot;
	float species = 0.0;
	float acc = w0;
	if (pick >= acc) { species = 1.0; acc += w1; }
	if (pick >= acc) { species = 2.0; acc += w2; }
	if (pick >= acc) { species = 3.0; acc += w3; }
	if (pick >= acc) { species = 4.0; acc += w4; }
	if (pick >= acc) { species = 5.0; }
	v_species = is_sward ? 6.0 : species;

	// size and lift by species: rosettes arch at the rim, moss domes, stones lie flat
	float size = card_size_m * (0.75 + 0.55 * h11(seed * 13.7 + 2.0));
	float lift = 0.0;
	float base_h = 0.006;
	if (species < 0.5) { size *= 0.9; lift = 0.09; }
	else if (species < 1.5) { size *= 1.1; lift = 0.14; }
	else if (species < 2.5) { size *= 1.15; lift = 0.10; }
	else if (species < 3.5) { size *= 0.8; lift = -0.05; base_h = 0.035; }
	else if (species < 4.5) { size *= 1.2; lift = 0.16; }
	else { size *= 0.85; lift = 0.0; base_h = 0.012; }

	size *= edge_size;
	if (is_sward) {
		size = mix(sward_size_m.x, sward_size_m.y, h11(seed * 13.7 + 2.0));
		lift = 0.0;
		base_h = 0.012 + 0.03 * COLOR.r;   // every card on its own level: no z-fighting between neighbours
	}
	vec2 corner = VERTEX.xz;
	float rad = length(corner);
	float yaw = h11(seed * 71.3 + 5.0) * 6.2832;
	float cy = cos(yaw);
	float sy = sin(yaw);
	vec2 rc = vec2(corner.x * cy - corner.y * sy, corner.x * sy + corner.y * cy);
	vec3 p = root_w + rot * vec3(rc.x, 0.0, rc.y) * size * 0.5;
	float gyc = ground_y(p.xz);
	p.y = gyc + base_h + max(lift * size * rad, -0.02);
	if (is_sward) {
		// the four-corner card's low dome; the day card lies as flat as that card was, or it would bury what lies on the ground
		p.y += COLOR.b > 0.5 ? 0.0 : 0.04 * (1.0 - rad * rad * 0.5);
	}
	// stems and twigs reach a little further than rosettes
	// a breath of wind on the rim
	float ws = length(g_wind.xz);
	vec2 wdir = ws > 0.001 ? g_wind.xz / ws : vec2(1.0, 0.0);
	float sway = sin(dot(rxz, wdir) * 0.7 - TIME * (1.8 + 2.0 * ws) + seed * 6.28);
	if (!is_sward && (species < 3.0 || (species > 3.5 && species < 4.5))) {
		p.xz += wdir * sway * (0.004 + 0.02 * clamp(ws, 0.0, 1.4)) * rad * size;
	}
	v_rim = is_sward ? 0.72 : rad;
	float corner_fade = 1.0 - smoothstep(fade_out.x, fade_out.y, length(p.xz - CAMERA_POSITION_WORLD.xz));
	v_sward = vec3(p.xz, is_sward ? sward_margin(p.xz, sward_cover(sd, corner_fade)) : 0.0);
	// VIS-36: the day card (middle vertex) follows the ground, so a road no longer cuts it away: each of its vertices over a road or
	// beside it loses margin, down to single tufts at the edge and none in the middle
	// (the vertices of a card rooted well away from a road have none to look for)
	if (is_sward && day_k > 0.0 && ctl.g > 0.01 && edge_m < road_look_m) {
		vec2 here_uv = (p.xz - world_origin) / world_size;
		vec4 here = textureLod(road_map, here_uv + road_jag(here_uv, vec2(world_size)), 0.0);
		v_sward.z -= road_fade * day_k * (1.0 - smoothstep(-0.2, 1.1, here.r * 8.0 - 3.0)) * step(0.01, here.g);
	}

	// ---- colour of the card: zone tint x card tone
	// the turf tones by place, not by card: a card of its own tone reads as a disc
	float tone = (is_sward ? 0.71 + 0.5 * gn(p.xz * 0.9 + 5.0) : 0.72 + 0.5 * h11(seed * 17.3 + 3.0));
	float patch_tone = 0.85 + 0.3 * gn(rxz * 0.12 + 40.0);
	vec3 tint = vec3(tone * patch_tone);
	float dusty = clamp(verge_dry * 0.9 + yard_k * 0.4 + 0.4 * (1.0 - meadow), 0.0, 1.0);
	tint *= mix(vec3(1.0), vec3(1.35, 1.2, 0.95), dusty * 0.6);   // dust on the leaves of verges and yards
	if (is_sward) {
		// turf: greener in the lush meadow, straw in dry patches and near verges, dark under the trees
		tint = vec3(tone * patch_tone) * mix(vec3(1.0, 1.0, 1.0), vec3(1.25, 1.1, 0.75), clamp(0.5 * dry + 0.5 * verge_dry, 0.0, 1.0));
		tint *= mix(1.0, 0.7, forest_k);
	} else if (species < 3.0) {
		tint *= mix(vec3(1.0), vec3(1.25, 1.15, 0.7), 0.4 * dry);  // late summer: yellowing greens
	}
	tint *= mix(1.0, 0.65, forest_k);
	v_tint = tint * gain;
	float tmix = clamp(meadow, 0.0, 1.0);
	vec3 terr = mix(terrain_scree, terrain_grass, tmix);
	terr = mix(terr, terrain_forest, forest_k);
	v_terrain = terr;
	v_far = smoothstep(terrain_blend.x, terrain_blend.y, cd);

	// atlas cell (3 x 2), a hair inside so mip levels do not bleed the neighbour
	vec2 cell = vec2(mod(species, 3.0), floor(species / 3.0));
	vec2 uvc = clamp(UV, vec2(0.003), vec2(0.997));
	UV = is_sward ? uvc : (cell + uvc) / vec2(3.0, 2.0);

	if (alive) {
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	} else {
		VERTEX = (VIEW_MATRIX * vec4(root_w.x, gy - 6.0, root_w.z, 1.0)).xyz;
		NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	}
}

void fragment() {
	vec4 t = v_species > 5.5 ? texture(sward_tex, UV) : texture(cover_atlas, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	float wet = clamp(g_wetness, 0.0, 1.0);
	vec3 col = t.rgb * v_tint;
	if (v_species > 5.5) {
		// PM1-R5-F: the turf card never shows a square (corner texels cut) and is darker than the ground it lies on at night
		// (it read as a pale mat under the lantern). VIS-36: its patch ends on a ragged world-space line, thins out before it
		// and takes the colour of the ground there, so no card edge shows.
		// cheapest tests first: the card's own holes cost no noise
		float rr = length(UV - 0.5);
		if (t.a < 0.5 || rr > 0.48) {
			discard;
		}
		float margin = v_sward.z;
		// inside the turf the cards stay whole (no small holes); the rim frays them towards the edge
		// by day only: the approved nights stay (hours as in far_terrain.gdshader)
		float day_k = smoothstep(5.2, 7.5, g_time_of_day) * (1.0 - smoothstep(18.0, 20.0, g_time_of_day));
		float bitten = rr;
		if (day_k > 0.0 && margin < edge_band && rr > 0.05) {
			bitten += max(gn(v_sward.xy * 2.3 + 9.0) - 0.45, 0.0) * rim_bite * day_k;
		}
		float density = min(sward_edge_density(v_sward.xy, margin), max(sward_card_rim(bitten), smoothstep(0.0, edge_band, margin)));
		if (density < 1.0 && (density <= 0.0 || texture(tuft_tex, v_sward.xy / tuft_tile_m).r > density)) {
			discard;
		}
		col *= mix(1.0, turf_day_lift, day_k);
		col *= 0.62 * (1.0 - 0.06 * day_k) * (1.0 + edge_lift * day_k * (1.0 - smoothstep(0.0, edge_band, margin)));
	}
	col = mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, desat);
	// rosettes, moss and the sward are leaves; dry grass (4) and stones with twigs (5) stay as they are
	col = leaf_green(col, v_species > 3.5 && v_species < 5.5 ? 0.0 : green_amount);
	col *= mix(1.0, 0.6, wet);
	// the rim of a leaf is lit, the heart of the rosette sits in its own shade
	col *= mix(0.62, 1.0, smoothstep(0.0, 0.8, v_rim));
	col = mix(col, v_terrain * (0.75 + 0.4 * clamp(v_rim, 0.0, 1.0)), v_far * 0.7);
	col = au_rime(col, v_frost * clamp(v_rim, 0.3, 1.0) * (1.0 - v_far), g_time_of_day, 0.03, 2.2);   // LORE-5: rime
	ALBEDO = col;
	ROUGHNESS = mix(0.85, 0.5, wet);
	SPECULAR = 0.12;
	vec2 sky_ao = sky_share_ao(v_sky, mix(0.45, 1.0, smoothstep(0.0, 0.7, v_rim)), 0.7);
	AO = sky_ao.x;
	AO_LIGHT_AFFECT = sky_ao.y;
	vec3 nv = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize(nv);
}

void light() {
	vec3 L = LIGHT;
	float ndl = dot(NORMAL, L);
	float diff = mix(max(ndl, 0.0), clamp((ndl + 0.5) / 1.5, 0.0, 1.0), 0.5);
	DIFFUSE_LIGHT += diff * ATTENUATION * LIGHT_COLOR / PI;
}
