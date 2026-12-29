shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, specular_schlick_ggx;
// Ground cover (PM1-L5). Baked patches of clumps (src/render/grass_mesh_builder.gd) are laid on the terrain by this
// shader: the root height comes from the height texture, what grows where from the splat / ground_ctl / mask textures
// (never baked), so the field follows whatever the terrain is. Clumps are thinned, never discarded, as distance and
// level of detail change. Sway travels in world space with g_wind; blades darken with g_wetness; blades near the player
// bend away; with distance the colour goes to the terrain's own.


global uniform vec3 g_wind;
global uniform float g_wetness;
global uniform float g_time_of_day;
#include "res://shaders/inc/leaf_green.gdshaderinc"
uniform float green_amount : hint_range(0.0, 1.0) = 0.7;
#include "res://shaders/inc/autumn.gdshaderinc"
#include "res://shaders/inc/pit_cut.gdshaderinc"
uniform vec3 col_stubble : source_color = vec3(0.45, 0.39, 0.28);

group_uniforms world;
uniform sampler2D height_tex : filter_linear, repeat_disable;     // R32F, texel i at x = i - 512
uniform sampler2D splat_map : filter_linear, repeat_disable;      // R mud, G forest floor, B rock, A cobble
uniform sampler2D ground_ctl : filter_linear, repeat_disable;     // R road edge distance, G road half width, B meadow, A forest
uniform sampler2D noise_tex : filter_linear, repeat_enable;      // RG seamless fbm, 8 features per tile
uniform sampler2D mask_tex : filter_linear, repeat_disable;       // R building footprint (1 inside, 0.5 wall ring), G hole
uniform vec2 world_origin = vec2(-512.0, -512.0);
uniform float world_size = 1024.0;
uniform float height_texels = 1025.0;

group_uniforms level;
uniform vec2 fade_in = vec2(0.0, 0.0);
uniform vec2 fade_out = vec2(10.0, 15.0);
uniform float tuft_density = 0.16;
uniform float wall_ring_density = 0.22;
uniform float lod_width = 1.0;
uniform float cover = 0.0;               // 1: the ground-cover level (short, dense, never a bare-ground tuft)

group_uniforms player;
uniform vec4 player_pos = vec4(0.0, -1000.0, 0.0, 0.0);   // xyz, w = push radius (0 = off)

group_uniforms look;
uniform vec3 col_base : source_color = vec3(0.095, 0.125, 0.050);
uniform vec3 col_mid : source_color = vec3(0.150, 0.235, 0.065);
uniform vec3 col_tip : source_color = vec3(0.330, 0.400, 0.140);
uniform vec3 col_dry_tip : source_color = vec3(0.350, 0.315, 0.235);
uniform vec3 col_clover : source_color = vec3(0.150, 0.300, 0.085);
uniform vec3 col_dead : source_color = vec3(0.300, 0.250, 0.170);
uniform vec3 terrain_grass : source_color = vec3(0.150, 0.175, 0.062);
uniform vec3 terrain_scree : source_color = vec3(0.230, 0.205, 0.160);
uniform vec3 terrain_forest : source_color = vec3(0.050, 0.062, 0.038);
uniform float translucency : hint_range(0.0, 3.0) = 1.1;
uniform vec2 terrain_blend = vec2(24.0, 70.0);

varying vec3 v_base;
varying vec3 v_tip;
varying float v_v;
varying float v_part;
varying float v_rand;
varying vec3 v_nface;
varying float v_far;
varying float v_species;
varying vec3 v_terrain;
varying float v_up_mix;
varying float v_dryk;     // share of dry straw colour: a few dead blades, some clumps more
varying vec3 v_extra;     // x flower hue pick, y head tone, z clump tone
varying float v_frost;
varying float v_sky;
#include "res://shaders/inc/sky_share.gdshaderinc"

float gn(vec2 p) {
	return textureLod(noise_tex, p * 0.125, 0.0).r;
}

float gn2(vec2 p) {
	return textureLod(noise_tex, p * 0.125 + vec2(0.37, 0.71), 0.0).g;
}

float h11(float n) {
	return fract(sin(n * 12.9898 + 78.233) * 43758.5453);
}

void vertex() {
	float seed = fract(CUSTOM0.w + INSTANCE_CUSTOM.x);
	mat3 rot = mat3(MODEL_MATRIX);
	vec3 root_w = (MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz;
	v_sky = sky_share(root_w, vec3(0.0, 1.0, 0.0));
	vec2 rxz = root_w.xz;
	// LORE-5: on a stubble field the clumps stand in its rows, cut short
	vec4 field = au_field(rxz);
	bool stubble = field.x > 0.5;
	if (stubble) {
		float shift = (floor(field.y / AU_ROW_M) + 0.25) * AU_ROW_M - field.y;
		root_w.xz += field.zw * shift;
		rxz = root_w.xz;
	}
	float cd = length(rxz - CAMERA_POSITION_WORLD.xz);
	float lodk = smoothstep(fade_in.x, fade_in.y, cd) * (1.0 - smoothstep(fade_out.x, fade_out.y, cd));
	if (fade_in.y <= 0.0) {
		lodk = 1.0 - smoothstep(fade_out.x, fade_out.y, cd);
	}

	vec2 wuv = (rxz - world_origin) / world_size;
	float gy = textureLod(height_tex, (rxz - world_origin + 0.5) / height_texels, 0.0).r;

	// ---- what grows here
	vec4 sw = textureLod(splat_map, wuv, 0.0);
	sw /= max(sw.r + sw.g + sw.b + sw.a, 0.0001);
	vec4 ctl = textureLod(ground_ctl, wuv, 0.0);
	vec4 msk = textureLod(mask_tex, wuv, 0.0);
	float edge_m = ctl.r * 8.0 - 3.0;
	float road_k = (1.0 - smoothstep(-0.2, 0.7, edge_m)) * step(0.01, ctl.g);
	float verge = smoothstep(0.5, 2.2, edge_m);
	float meadow = clamp(ctl.b + (gn(rxz * 0.045) - 0.5) * 0.5, 0.0, 1.0);
	float forest_k = ctl.a;
	// paving is read wider than the splat itself (the terrain warps the splat; joints and edges must stay clear)
	float cobble = sw.a;
	{
		vec2 tap = vec2(2.4) / world_size;
		cobble = max(cobble, textureLod(splat_map, wuv + vec2(tap.x, 0.0), 0.0).a);
		cobble = max(cobble, textureLod(splat_map, wuv - vec2(tap.x, 0.0), 0.0).a);
		cobble = max(cobble, textureLod(splat_map, wuv + vec2(0.0, tap.y), 0.0).a);
		cobble = max(cobble, textureLod(splat_map, wuv - vec2(0.0, tap.y), 0.0).a);
	}
	float yard = sw.r * (1.0 - road_k);
	float dens = 1.0;
	dens *= mix(0.30, 1.0, smoothstep(0.12, 0.55, meadow));
	dens *= 1.0 - 0.45 * forest_k;
	dens *= 1.0 - smoothstep(0.25, 0.75, sw.b);
	// patchy: slow clearings and worn bald spots
	dens *= mix(0.50, 1.0, smoothstep(0.25, 0.6, gn(rxz * 0.33 + 17.0)));
	dens *= 1.0 - 0.92 * smoothstep(0.72, 0.84, gn(rxz * 0.8 + 3.0));
	// roads: clear, the verge grows in
	dens *= mix(1.0, verge, step(0.01, ctl.g));
	// yards (mud off the road) and cobbles keep only sparse tufts, more where the two meet
	float tuft = tuft_density * (0.5 + 0.8 * gn(rxz * 1.7 + 11.0));
	float cob_edge = smoothstep(0.04, 0.3, cobble) * (1.0 - smoothstep(0.5, 0.9, cobble));
	float sparse_k = max(smoothstep(0.35, 0.8, yard), smoothstep(0.02, 0.35, cobble)) * (1.0 - road_k);
	// mid-cobble stays clean: tufts only on the paving edge and in joints (cob_edge), and a thin share in yards
	dens = mix(dens, tuft * (0.12 * (1.0 - smoothstep(0.02, 0.5, cobble)) + cob_edge * 1.6), sparse_k);
	// buildings: nothing inside, a thin tuft line at the wall base
	float inside_k = smoothstep(0.62, 0.88, msk.r);
	float ring_k = smoothstep(0.12, 0.4, msk.r) * (1.0 - inside_k);
	dens = mix(dens, wall_ring_density * (0.4 + 1.2 * gn(rxz * 2.3 + 5.0)), ring_k);
	sparse_k = max(sparse_k, ring_k);
	dens *= 1.0 - inside_k;
	dens *= 1.0 - smoothstep(0.3, 0.6, msk.g);
	dens = clamp(dens, 0.0, 1.0);

	float cover_k = 0.0;
	if (cover > 0.5) {
		// the cover level: continuous where the ground is soil (meadow, verge, forest floor), gone on roads, rock,
		// paving and inside buildings; a thin edge on the paving where the tufts also grow
		float c = mix(0.7, 1.0, smoothstep(0.1, 0.5, meadow));
		c *= 1.0 - 0.35 * forest_k;
		c *= 1.0 - smoothstep(0.25, 0.75, sw.b);
		c *= mix(1.0, verge, step(0.01, ctl.g));
		c *= mix(0.8, 1.0, smoothstep(0.25, 0.6, gn(rxz * 0.33 + 17.0)));
		float yard_k = smoothstep(0.35, 0.8, yard);
		c = mix(c, 0.22 * c, yard_k);
		c = mix(c, cob_edge * 0.55, smoothstep(0.02, 0.35, cobble) * (1.0 - road_k));
		c = mix(c, 0.25 * c, ring_k);
		c *= 1.0 - inside_k;
		c *= 1.0 - smoothstep(0.3, 0.6, msk.g);
		dens = clamp(c, 0.0, 1.0);
		cover_k = 1.0;
	}
	if (stubble && sparse_k < 0.5 && road_k < 0.1) {
		dens = cover > 0.5 ? 0.0 : 0.85 * (1.0 - inside_k);
	} else {
		stubble = false;
	}
	bool alive = seed < dens * lodk && !au_in_pit(rxz, 0.25);

	float verge_dry = smoothstep(0.4, 1.6, edge_m) * (1.0 - smoothstep(2.4, 5.0, edge_m)) * step(0.01, ctl.g);
	float dry = smoothstep(0.62, 0.86, gn(rxz * 0.04 + 9.0)) * 0.6 + (1.0 - meadow) * 0.15 + verge_dry * 0.8;
	float tall_k = smoothstep(0.55, 0.82, gn(rxz * 0.06 + 2.0));
	float flo_k = smoothstep(0.35, 0.6, meadow) * smoothstep(0.35, 0.65, gn(rxz * 0.11 + 31.0));
	float pick = h11(seed * 91.7 + INSTANCE_CUSTOM.y * 13.0);
	float p_dead = 0.015 + 0.06 * dry;
	float p_clover = p_dead + 0.07 + 0.12 * (1.0 - tall_k) * smoothstep(0.3, 0.8, gn(rxz * 0.2 + 5.0));
	float p_flower = p_clover + 0.040 * flo_k;
	float p_tall = p_flower + mix(0.004, 0.085, tall_k) * (1.0 - forest_k * 0.7) * (1.0 - sparse_k * 0.8);
	// species: 0 fine, 1 tall seed-head, 2 clover, 3 wildflower, 4 dead tuft
	float species = 0.0;
	float H = 0.33;
	float W = 1.0;
	float L = 0.55;
	if (pick < p_dead) {
		species = 4.0; H = 0.26; W = 1.1; L = 0.85;
	} else if (pick < p_clover) {
		species = 2.0; H = 0.10; W = 2.3; L = 0.45;
	} else if (pick < p_flower) {
		species = 3.0; H = 0.14; W = 1.6; L = 0.35;
	} else if (pick < p_tall) {
		species = 1.0; H = 0.62; W = 0.85; L = 0.42;
	}
	float hvar = 0.55 + 0.95 * h11(seed * 53.1 + 1.0);
	if (cover_k > 0.5) {
		species = 0.0; H = 0.08; W = 4.0; L = 0.5;
		hvar = 0.7 + 0.6 * h11(seed * 53.1 + 1.0);
	}
	if (stubble) {
		species = 4.0; H = 0.17; W = 1.5; L = 0.12;
		hvar = 0.75 + 0.5 * h11(seed * 53.1 + 1.0);
	}
	H *= hvar;
	H *= mix(1.0, 0.7, forest_k);
	float wet = clamp(g_wetness, 0.0, 1.0);
	L += 0.22 * wet;

	float central = COLOR.a;
	float blade_h = H * (0.38 + 1.1 * COLOR.r * (0.6 + 0.6 * COLOR.r));
	if (species == 3.0) {
		blade_h = mix(H * (0.8 + 0.5 * COLOR.r), (0.46 + 0.22 * hvar) * (0.9 + 0.2 * COLOR.r), central);
	} else if (species == 1.0) {
		blade_h *= mix(1.0, 1.3, central);
	}

	float part = COLOR.g;
	float v = VERTEX.y;
	vec3 off_local = vec3(VERTEX.x, 0.0, VERTEX.z);
	vec3 base_local = vec3(UV2.x, 0.0, UV2.y);
	vec3 face_local = vec3(NORMAL.x, 0.0, NORMAL.z);
	float width_k = W / max(lod_width, 0.001);
	float head_on = (species == 1.0 || (species == 0.0 && h11(seed * 37.0 + 1.0) > 0.90)) ? 1.0 : 0.0;
	float flower_on = (species == 3.0) ? 1.0 : 0.0;
	float spread = (species == 2.0 || species == 3.0) ? 1.3 : 1.0;
	// parts the species does not have fold onto the blade tip
	if (part > 0.25 && part < 0.75) {
		if (head_on < 0.5) {
			v = 1.0;
			off_local = vec3(0.0);
		}
		width_k = 1.0;
	} else if (part > 0.75) {
		if (flower_on < 0.5) {
			off_local = vec3(0.0);
		}
		width_k = 1.0;
	}

	vec3 rb = rot * (base_local * spread);
	vec3 ro = rot * (off_local * width_k);
	vec3 rf = rot * face_local;

	// lean arc (blades fan out and droop); the central stem stays upright
	float lean = COLOR.b * L;
	float theta = lean * v * 2.0;
	float arc = sin(theta * 0.5) * v;
	vec3 lean_dir = normalize(rf + vec3(0.0001));
	vec3 p = root_w + rb + ro;
	p.xz += lean_dir.xz * blade_h * arc;
	p.y = gy + blade_h * v * cos(theta * 0.5);
	// the whole clump leans one way, the blades droop at the tip: tufts, not a fan of spikes
	float cang = h11(seed * 23.0 + 7.0) * 6.2832;
	float cbend = (0.25 + 0.75 * h11(seed * 3.3 + 1.0)) * (species == 4.0 ? 1.4 : 1.0);
	p.xz += vec2(cos(cang), sin(cang)) * blade_h * 0.24 * cbend * v * v;
	p.y -= blade_h * 0.16 * COLOR.b * v * v * v;
	if (part > 0.25 && part < 0.75 && head_on > 0.5) {
		// the seed head nods: it hangs from the top of the stalk
		float hv = clamp((v - 0.72) / 0.28, 0.0, 1.0);
		p.xz += vec2(cos(cang), sin(cang)) * blade_h * 0.10 * hv;
		p.y -= blade_h * 0.09 * hv;
	}

	// wind: gusts travelling in world space, flutter on top
	float ws = length(g_wind.xz);
	vec2 wdir = ws > 0.001 ? g_wind.xz / ws : vec2(1.0, 0.0);
	float tv = pow(max(v, 0.0), 1.55);
	float travel = dot(rxz, wdir);
	float gust = 0.5 + 0.5 * sin(travel * 0.16 - TIME * (0.9 + 1.4 * ws));
	float gust2 = 0.5 + 0.5 * sin(travel * 0.05 - TIME * 0.45 + gn(rxz * 0.03) * 6.0);
	float wave = sin(travel * 0.9 - TIME * (2.2 + 3.0 * ws) + COLOR.r * 6.28);
	float flutter = sin(TIME * (5.0 + 4.0 * ws) + dot(rxz, vec2(2.3, 3.1)) + COLOR.r * 9.0);
	float amp = 0.035 + 0.30 * clamp(ws, 0.0, 1.4);
	float sway = (0.55 * gust + 0.45 * gust2) * 0.9 + 0.12 * wave + 0.07 * flutter * clamp(ws * 2.0, 0.2, 1.0);
	vec2 perp_w = vec2(-wdir.y, wdir.x);
	p.xz += (wdir * sway + perp_w * 0.25 * wave) * amp * blade_h * tv * (central > 0.5 ? 1.15 : 1.0);
	p.y -= abs(sway) * amp * blade_h * tv * 0.25;

	// the player pushes blades aside
	if (player_pos.w > 0.0) {
		vec2 dp = rxz - player_pos.xz;
		float dd = length(dp);
		float k = 1.0 - smoothstep(0.0, player_pos.w, dd);
		k *= k;
		vec2 away = dd > 0.001 ? dp / dd : vec2(1.0, 0.0);
		p.xz += away * k * 0.6 * blade_h * tv * 1.6;
		p.y = mix(p.y, gy + (p.y - gy) * 0.55, k * v);
	}

	// face and ground-contact normals
	vec3 nf = rf;
	v_nface = nf;
	v_up_mix = mix(0.7, 0.3, v);
	if (cover_k > 0.5) {
		v_up_mix = 1.0;   // the carpet is lit like the ground it lies on, not blade by blade
	}

	// colours of the clump
	float tone = 0.78 + 0.44 * h11(seed * 17.3 + 3.0);
	float patch_tone = 0.85 + 0.3 * gn(rxz * 0.12 + 40.0);
	vec3 base_c = col_base * tone;
	vec3 tip_c = mix(col_tip, col_dry_tip, clamp(dry * 0.7 + 0.12 * tall_k, 0.0, 1.0));
	vec3 mid_c = col_mid * mix(1.0, 0.8, 0.7 * dry);
	vec3 body_tip = mix(mid_c, tip_c, 0.35 + 0.4 * dry);
	if (species == 2.0) {
		base_c = col_base * 1.2;
		body_tip = col_clover * (0.8 + 0.4 * h11(seed * 7.0));
		tip_c = body_tip * 1.1;
	} else if (species == 4.0) {
		body_tip = col_dead * (0.7 + 0.5 * h11(seed * 5.0));
		base_c = col_base * 0.9 + col_dead * 0.15;
		tip_c = body_tip;
	} else if (species == 1.0) {
		body_tip = mix(mid_c, col_dry_tip, 0.25 + 0.2 * tall_k);
		tip_c = mix(col_tip, col_dry_tip, 0.45);
	}
	if (cover_k > 0.5) {
		// desaturated, a little darker than the tufts, pulled to the ground tint: it reads as turf, not as blades
		vec3 turf = mix(col_mid * 0.85, terrain_grass * 1.1, 0.5);
		body_tip = mix(turf, vec3(dot(turf, vec3(0.333))), 0.5) * (0.92 + 0.2 * h11(seed * 9.0 + 2.0));
		base_c = body_tip * 0.7;
		tip_c = body_tip;
	}
	if (stubble) {
		body_tip = col_stubble * (0.6 + 0.6 * h11(seed * 5.0));
		base_c = body_tip * 0.55;
		tip_c = body_tip;
	}
	body_tip *= patch_tone;
	v_frost = g_frost > 0.0 ? au_frost(msk.a * (1.0 - 0.6 * forest_k), gn(rxz * 0.23 + 29.0)) : 0.0;
	float forest_dark = mix(1.0, 0.55, forest_k);
	v_base = base_c * forest_dark;
	v_tip = body_tip * forest_dark;
	v_species = species;
	v_v = v;
	v_part = part;
	v_rand = COLOR.r;
	v_dryk = max(step(0.9, fract(COLOR.r * 7.0 + 0.3)) * 0.85 * (1.0 - float(central > 0.5)), pow(h11(seed * 6.1 + 2.0), 5.0) * 0.8);
	v_extra = vec3(h11(seed * 29.0 + 4.0), h11(seed * 3.0 + 8.0), tone);

	float tmix = clamp(meadow, 0.0, 1.0);
	vec3 terr = mix(terrain_scree, terrain_grass, tmix);
	terr = mix(terr, terrain_forest, forest_k);
	v_terrain = terr;
	v_far = smoothstep(terrain_blend.x, terrain_blend.y, cd);

	if (alive) {
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		NORMAL = (VIEW_MATRIX * vec4(nf, 0.0)).xyz;
	} else {
		VERTEX = (VIEW_MATRIX * vec4(root_w.x, gy - 6.0, root_w.z, 1.0)).xyz;
		NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	}
}

void fragment() {
	float v = clamp(v_v, 0.0, 1.0);
	vec3 col;
	float ao = 1.0;
	if (v_part > 0.75) {
		// petals: greys only, no brighter than the grass tips (VIS-26: the ochre passed the colour grade as fire)
		float hp = v_extra.x * 4.0;
		vec3 c0 = vec3(0.31, 0.31, 0.31);   // pale
		vec3 c1 = vec3(0.22, 0.22, 0.22);   // mid
		vec3 c2 = vec3(0.28, 0.28, 0.28);
		vec3 c3 = vec3(0.25, 0.25, 0.25);
		col = hp < 1.0 ? c0 : (hp < 2.0 ? c1 : (hp < 3.0 ? c2 : c3));
		col = pow(col, vec3(2.2)) * (0.9 + 0.3 * v_extra.y);
		ao = 1.0;
	} else if (v_part > 0.25) {
		col = mix(v_tip, vec3(0.135, 0.118, 0.085), 0.65) * (0.75 + 0.4 * v_extra.y);   // dull straw-grey (linear), well under the 35 % saturation cap
		ao = 1.0;
	} else {
		float g = smoothstep(0.0, 1.0, pow(v, 1.15));
		col = mix(v_base, v_tip, g);
		col *= 0.82 + 0.36 * v_rand;
		col = leaf_green(col, v_species > 3.5 ? 0.0 : green_amount);   // dead tufts stay straw
		// clump tone: yellower tips in some clumps; a few dry straw blades
		col = mix(col, col * vec3(1.15, 1.08, 0.88), smoothstep(0.35, 1.0, v) * v_extra.y * 0.5);
		col = mix(col, col_dead * vec3(0.9, 0.9, 0.95) * (0.55 + 0.5 * v_rand) * mix(0.7, 1.1, v), v_dryk * smoothstep(0.0, 0.25, v));
		// a pale midrib along the blade
		float rib = 1.0 - smoothstep(0.0, 0.35, abs(UV.x));
		col *= 1.0 + 0.10 * rib * (1.0 - v);
		ao = mix(0.12, 1.0, smoothstep(0.0, 0.5, v));
	}
	float wet = clamp(g_wetness, 0.0, 1.0);
	col *= mix(1.0, 0.6, wet);
	col = mix(col, v_terrain * (0.7 + 0.5 * v), v_far * 0.75);
	col = au_rime(col, v_frost * (0.3 + 0.7 * v) * (1.0 - v_far), g_time_of_day, 0.03, 2.2);   // LORE-5: rime on the blades, more at the tips

	vec3 nv = (VIEW_MATRIX * vec4(v_nface, 0.0)).xyz;
	float side = dot(nv, VIEW) >= 0.0 ? 1.0 : -1.0;
	vec3 up_v = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize(mix(nv * side, up_v, v_up_mix));
	ALBEDO = col;
	ROUGHNESS = mix(0.68, 0.34, wet);
	SPECULAR = 0.3;
	vec2 sky_ao = sky_share_ao(v_sky, ao, 0.85);
	AO = sky_ao.x;
	AO_LIGHT_AFFECT = sky_ao.y;
}

void light() {
	vec3 L = LIGHT;
	vec3 N = NORMAL;
	float ndl = dot(N, L);
	float wrap = clamp((ndl + 0.45) / 1.45, 0.0, 1.0);
	// grass is thin: light also reaches the side that faces away, more so from a lantern at hand
	float diff = mix(max(ndl, 0.0), wrap, 0.45) + 0.38 * abs(ndl) * (1.0 - step(0.0, ndl) * 0.5);
	// light passing through the blade towards the eye: strongest on the thin upper blade
	float through = pow(clamp(dot(L, -VIEW), 0.0, 1.0), 2.5);
	float thin = mix(0.45, 1.0, clamp(v_v, 0.0, 1.0));
	float trans = (through + 0.22 * (1.0 - abs(ndl))) * thin * translucency;
	DIFFUSE_LIGHT += (diff + trans) * ATTENUATION * LIGHT_COLOR / PI;
	float wet = clamp(g_wetness, 0.0, 1.0);
	vec3 hv = normalize(L + VIEW);
	float spec = pow(max(dot(N, hv), 0.0), mix(24.0, 70.0, wet)) * mix(0.05, 0.3, wet);
	SPECULAR_LIGHT += spec * ATTENUATION * LIGHT_COLOR * step(0.0, ndl);
}
