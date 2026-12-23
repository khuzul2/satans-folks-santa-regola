// VIS-36: where the turf stands. One copy of the rules, used by the turf cards (grass_cover.gdshader) and by the ground
// under them (inc/sward_ground.gdshaderinc), so the two cannot drift apart.

uniform float sward_gain = 4.0;         // how fast thin ground fills: 1 - exp(-gain * density)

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
