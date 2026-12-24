// VIS-36: where the turf stands. One copy of the rules, used by the turf cards (grass_cover.gdshader) and by the ground
// under them (inc/sward_ground.gdshaderinc), so the two cannot drift apart.

uniform float sward_gain = 4.0;         // how fast thin ground fills: 1 - exp(-gain * density)

// The inputs, one copy each. `noise` is GrassField's noise tile; edge_m and road_g come from the road control.
float sward_meadow(sampler2D noise, vec2 xz, float share) {
	return clamp(share + (textureLod(noise, xz * 0.045 * 0.125, 0.0).r - 0.5) * 0.5, 0.0, 1.0);
}

float sward_patches(sampler2D noise, vec2 xz) {
	return mix(0.72, 1.0, smoothstep(0.25, 0.6, textureLod(noise, (xz * 0.33 + 17.0) * 0.125, 0.0).r));
}

// 1 on a road (and only where there is one)
float sward_road_k(float edge_m, float road_g) {
	return (1.0 - smoothstep(-0.2, 0.7, edge_m)) * step(0.01, road_g);
}

// 1 away from roads
float sward_verge(float edge_m, float road_g) {
	return mix(1.0, smoothstep(0.5, 2.2, edge_m), step(0.01, road_g));
}

// `mud` is the splat's share of trodden ground
float sward_yard_k(float mud) {
	return smoothstep(0.35, 0.8, mud);
}

// x: a building's floor, y: the ground round it, from the footprint mask
vec2 sward_house(float mask_r) {
	float inside_k = smoothstep(0.62, 0.88, mask_r);
	return vec2(inside_k, smoothstep(0.12, 0.4, mask_r) * (1.0 - inside_k));
}

// paving here or within `tap` (2.4 m in the splat's UV); `here` is the paving at wuv itself
float sward_paved(sampler2D splat, vec2 wuv, float here, vec2 tap) {
	here = max(here, textureLod(splat, wuv + vec2(tap.x, 0.0), 0.0).a);
	here = max(here, textureLod(splat, wuv - vec2(tap.x, 0.0), 0.0).a);
	here = max(here, textureLod(splat, wuv + vec2(0.0, tap.y), 0.0).a);
	return max(here, textureLod(splat, wuv - vec2(0.0, tap.y), 0.0).a);
}

// meadow, forest: 0..1; patches: the slow noise factor; verge: 0..1 (1 away from roads); rock: the splat's share;
// yard_k, ring_k, inside_k: trodden yard, ground round a building, floor; cobble: paving; water: the mask's hole share.
float sward_density(float meadow, float forest, float rock, float verge, float patches, float yard_k, float cobble,
		float ring_k, float inside_k, float water) {
	float sd = mix(0.82, 1.0, smoothstep(0.1, 0.5, meadow));
	sd *= 1.0 - 0.25 * forest;
	sd *= 1.0 - smoothstep(0.25, 0.75, rock);
	sd *= verge;
	sd *= patches;
	sd = mix(sd, 0.32 * sd, yard_k);
	sd *= 1.0 - smoothstep(0.02, 0.3, cobble);
	sd = mix(sd, 0.5 * sd, ring_k);
	sd *= 1.0 - inside_k;
	sd *= 1.0 - smoothstep(0.3, 0.6, water);
	return clamp(sd, 0.0, 1.0);
}

float sward_cover(float density, float fade) {
	return (1.0 - exp(-sward_gain * density)) * fade;
}
