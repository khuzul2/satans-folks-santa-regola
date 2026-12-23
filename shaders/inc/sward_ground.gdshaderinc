// VIS-36: where the turf stands, for the ground (master_world.gdshader): a copy of the density and outline rules of
// grass_cover.gdshader (tests compare them), and the ground's tint by day. GrassField sets the values.

#include "res://shaders/inc/leaf_green.gdshaderinc"

uniform sampler2D sward_noise : filter_linear, repeat_enable;     // GrassField's noise tile and footprint mask
uniform sampler2D sward_mask : filter_linear, repeat_disable;
uniform sampler2D road_map : filter_linear, repeat_disable;      // the road distance and width, unmangled by the import
uniform float sward_ground_value : hint_range(0.0, 1.0) = 1.0;    // ground albedo where turf stands (1 = no tint)
uniform float sward_ground_value_far : hint_range(0.0, 1.0) = 1.0; // the same further off, where the haze and the gloss lighten it
uniform float sward_ground_green : hint_range(0.0, 1.0) = 0.0;    // and how much leaf hue it takes
uniform float sward_ground_matte : hint_range(0.0, 1.0) = 0.0;    // and how much of the sky's gloss it loses
uniform float sward_gain = 4.0;
uniform float edge_bite_m = 0.75;                                  // size of the bites along a road's rim
uniform float sward_edge_jitter_m = 0.3;                          // the ground's road edge is ragged by this much
uniform vec2 sward_core_from = vec2(12.0, 18.0);                 // from here on a road's core takes no tint (m)
uniform vec2 sward_reach = vec2(60.0, 110.0);                     // the tint fades out before the hills (m)

float gn_of(sampler2D noise, vec2 p) {
	return textureLod(noise, p * 0.125, 0.0).r;
}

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

float sward_cover(float density, float fade) {
	return (1.0 - exp(-sward_gain * density)) * fade;
}

// The ground where turf would grow takes the turf's tone, with a soft irregular step of about a metre around it, also far
// beyond the blades. `flatness` is the world normal's y. Call by day only. Returns the albedo and, in w, the turf's share
// here: the caller takes the gloss off by it (at a shallow view the pale ground is mostly the mirrored sky, not albedo).
vec4 sward_tint(vec3 albedo, sampler2D splat, sampler2D ctl_tex, vec2 gxz, vec2 wuv, float uv_per_m, float dist, float flatness, float day_k) {
	vec4 gsw = textureLod(splat, wuv, 0.0);
	gsw /= max(gsw.r + gsw.g + gsw.b + gsw.a, 0.0001);
	vec2 tap = vec2(2.4) * uv_per_m;
	float paved = max(gsw.a, max(max(textureLod(splat, wuv + vec2(tap.x, 0.0), 0.0).a, textureLod(splat, wuv - vec2(tap.x, 0.0), 0.0).a),
			max(textureLod(splat, wuv + vec2(0.0, tap.y), 0.0).a, textureLod(splat, wuv - vec2(0.0, tap.y), 0.0).a)));
	// the road is read a little off its place, so the tint's edge along it is no ruled line
	vec2 jitter = vec2(gn_of(sward_noise, gxz * 0.45 + 3.0), gn_of(sward_noise, gxz * 0.45 + 47.0)) - 0.5;
	vec4 ctl = textureLod(ctl_tex, wuv, 0.0);
	ctl.rg = textureLod(ctl_tex, wuv + jitter * sward_edge_jitter_m * 2.0 * uv_per_m, 0.0).rg;
	vec4 msk = textureLod(sward_mask, wuv, 0.0);
	// any ground with a fair share of turf takes the meadow's tone whole: no pale holes, no paler far meadow
	float under = smoothstep(0.05, 0.55, sward_cover(sward_density(sward_noise, gxz, gsw, paved, ctl, msk), 1.0));
	if (ctl.g > 0.01) {
		// a road's rim takes it too, in broad soft bites; its middle stays pale
		float edge_m = ctl.r * 8.0 - 3.0 + (gn_of(sward_noise, gxz / edge_bite_m + 23.0) - 0.5) * 0.9
				+ (gn_of(sward_noise, gxz / 0.28 + 61.0) - 0.5) * 0.55 * (1.0 - smoothstep(7.0, 14.0, dist));   // far off it combs
		float beside = smoothstep(0.05, 0.55, sward_cover(sward_density(sward_noise, gxz, gsw, paved, vec4(ctl.r, 0.0, ctl.ba), msk), 1.0));
		under = mix(beside * smoothstep(0.1, 0.9, edge_m), under, smoothstep(1.2, 2.2, edge_m));
	}
	// Beyond the turf a road's core keeps its value, also where roads meet. ground_ctl loses most of each road in the import
	// (R and G are rewritten where A is 0), so the core comes from road_map. Near the eye the approved turf stays as it is.
	float core_k = smoothstep(sward_core_from.x, sward_core_from.y, dist);
	if (core_k > 0.0) {
		vec2 core = textureLod(road_map, wuv, 0.0).rg;
		under *= mix(1.0, smoothstep(-0.9, -0.2, core.r * 8.0 - 3.0), core_k * step(0.01, core.g));
	}
	under *= day_k * smoothstep(0.75, 0.9, flatness) * (1.0 - smoothstep(sward_reach.x, sward_reach.y, dist));
	vec3 toned = albedo * mix(sward_ground_value, sward_ground_value_far, smoothstep(8.0, 30.0, dist));
	return vec4(leaf_green(mix(albedo, toned, under), sward_ground_green * under), under);
}
