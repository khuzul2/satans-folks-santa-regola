// Where the turf stands (VIS-36): the cards of grass_cover.gdshader and the ground under them (master_world.gdshader,
// MOOD-6) both ask here, so the ground's tint lines up with the blades. GrassField sets the values and mirrors the rules.
// `noise` is the field's own tile (GrassField._make_noise_texture).

uniform float sward_gain = 4.0;         // how fast thin ground fills: 1 - exp(-gain * density)
uniform float sward_bias = 0.12;        // how far the patches reach past that share
uniform float edge_big_m = 1.5;         // size of the patch shapes
uniform float edge_warp_m = 0.3;
uniform float edge_band = 0.65;         // noise margin of the edge zone (about 0.5 to 1 m)

float gn_of(sampler2D noise, vec2 p) {
	return textureLod(noise, p * 0.125, 0.0).r;
}

// How much turf a place may carry, 0..1: sw the splat weights (normalised), cobble the paving nearby, ctl the control
// texel, msk the footprint mask. Meadow and forest floor nearly continuous; yards, verges, roads and paving bare or thin.
float sward_density(sampler2D noise, vec2 rxz, vec4 sw, float cobble, vec4 ctl, vec4 msk) {
	float edge_m = ctl.r * 8.0 - 3.0;
	float road_k = (1.0 - smoothstep(-0.2, 0.7, edge_m)) * step(0.01, ctl.g);
	float meadow = clamp(ctl.b + (gn_of(noise, rxz * 0.045) - 0.5) * 0.5, 0.0, 1.0);
	float yard_k = smoothstep(0.35, 0.8, sw.r * (1.0 - road_k));
	float inside_k = smoothstep(0.62, 0.88, msk.r);
	float ring_k = smoothstep(0.12, 0.4, msk.r) * (1.0 - inside_k);
	float sd = mix(0.82, 1.0, smoothstep(0.1, 0.5, meadow));
	sd *= 1.0 - 0.25 * ctl.a;
	sd *= 1.0 - smoothstep(0.25, 0.75, sw.b);
	sd *= mix(1.0, smoothstep(0.5, 2.2, edge_m), step(0.01, ctl.g));
	sd *= mix(0.72, 1.0, smoothstep(0.25, 0.6, gn_of(noise, rxz * 0.33 + 17.0)));
	sd = mix(sd, 0.32 * sd, yard_k);
	sd *= 1.0 - smoothstep(0.02, 0.3, cobble);
	sd = mix(sd, 0.5 * sd, ring_k);
	sd *= 1.0 - inside_k;
	sd *= 1.0 - smoothstep(0.3, 0.6, msk.g);
	return clamp(sd, 0.0, 1.0);
}

// Share of the ground the sward covers, from its density and the distance fade.
float sward_cover(float density, float fade) {
	return (1.0 - exp(-sward_gain * density)) * fade;
}

// How far inside a patch a point lies, in noise units; negative outside. The big noise alone: no small holes, no filaments.
// Both ends blend, so no ring of another cover moves with the player.
float sward_margin_of(sampler2D noise, vec2 p, float share) {
	vec2 w = p + (textureLod(noise, p * 0.2375 + 0.31, 0.0).rg - 0.5) * edge_warp_m;
	float shape = gn_of(noise, w / edge_big_m) + (gn_of(noise, p * 0.09 + 71.0) - 0.5) * 0.15;
	float m = mix(0.1, 0.9, share) + sward_bias - shape;
	m = mix(-1.0, m, smoothstep(0.0, 0.08, share));
	return mix(m, 1.0, smoothstep(0.85, 1.0, share));
}
