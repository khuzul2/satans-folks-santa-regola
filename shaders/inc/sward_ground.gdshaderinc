// VIS-36: the ground's tint by day under and around the turf (master_world.gdshader). The turf's rules are the cards' own
// (inc/sward_density.gdshaderinc). GrassField sets the values.

#include "res://shaders/inc/leaf_green.gdshaderinc"
#include "res://shaders/inc/sward_density.gdshaderinc"

uniform sampler2D sward_noise : filter_linear, repeat_enable;     // GrassField's noise tile and footprint mask
uniform sampler2D sward_mask : filter_linear, repeat_disable;
uniform sampler2D road_map : filter_linear, repeat_disable;       // ground_road.png: the road as the turf reads it by day
uniform float sward_ground_value : hint_range(0.0, 1.0) = 1.0;    // ground albedo where turf stands (1 = no tint)
uniform float sward_ground_value_far : hint_range(0.0, 1.0) = 1.0; // the same further off, where the haze and the gloss lighten it
uniform float sward_ground_green : hint_range(0.0, 1.0) = 0.0;    // and how much leaf hue it takes
uniform float sward_ground_matte : hint_range(0.0, 1.0) = 0.0;    // and how much of the sky's gloss it loses
uniform float edge_bite_m = 0.75;                                  // size of the bites along a road's rim
uniform float edge_bite_depth_m = 0.8;                             // and how far they go in and out
uniform float sward_edge_jitter_m = 0.3;                           // and the road is read this much off its place
uniform vec4 sward_paved_box = vec4(-22.0, -54.0, 21.0, 21.0);  // x, z from and to: all paving lies inside (tested)
uniform vec2 sward_reach = vec2(60.0, 110.0);                     // the tint fades out before the hills (m)

float gn_of(vec2 p) {
	return textureLod(sward_noise, p * 0.125, 0.0).r;
}

// The ground where turf would grow takes the turf's tone, with a ragged rim along the roads, also far beyond the
// blades. `ctl_read` is the ground control as the terrain already read it; `flatness` is the world normal's y. Call by
// day only. Returns the albedo and, in w, the turf's share here: the caller takes the gloss off by it (at a shallow view
// the pale ground is mostly the mirrored sky, not albedo).
vec4 sward_tint(vec3 albedo, sampler2D splat, vec4 ctl_read, vec2 gxz, vec2 wuv, float dist, float flatness, float day_k) {
	float show = day_k * smoothstep(0.75, 0.9, flatness) * (1.0 - smoothstep(sward_reach.x, sward_reach.y, dist));
	if (show <= 0.0) {
		return vec4(albedo, 0.0);
	}
	const float uv_per_m = 1.0 / 1024.0;
	vec4 sw = textureLod(splat, wuv, 0.0);
	sw /= max(sw.r + sw.g + sw.b + sw.a, 0.0001);
	float paved = sw.a;
	// no turf within 2.4 m of paving, as for the cards; paving lies only around the square, so only there is it looked for
	if (all(greaterThan(gxz, sward_paved_box.xy)) && all(lessThan(gxz, sward_paved_box.zw))) {
		vec2 tap = vec2(2.4 * uv_per_m);
		paved = max(paved, max(max(textureLod(splat, wuv + vec2(tap.x, 0.0), 0.0).a, textureLod(splat, wuv - vec2(tap.x, 0.0), 0.0).a),
				max(textureLod(splat, wuv + vec2(0.0, tap.y), 0.0).a, textureLod(splat, wuv - vec2(0.0, tap.y), 0.0).a)));
	}
	// near a road it is read a little off its place, so the tint's edge along it is no ruled line
	vec2 off = vec2(0.0);
	if (ctl_read.g > 0.01) {
		vec2 jitter = vec2(gn_of(gxz * 0.9 + 3.0), gn_of(gxz * 0.9 + 47.0)) - 0.5;
		jitter += 0.5 * (vec2(gn_of(gxz * 2.6 + 11.0), gn_of(gxz * 2.6 + 61.0)) - 0.5);
		off = jitter * sward_edge_jitter_m * 2.0 * uv_per_m;
	}
	vec2 road = textureLod(road_map, wuv + off, 0.0).rg;
	vec2 msk = textureLod(sward_mask, wuv, 0.0).rg;
	float edge_raw = road.r * 8.0 - 3.0;
	float on_road = step(0.01, road.g);
	float road_k = (1.0 - smoothstep(-0.2, 0.7, edge_raw)) * on_road;
	float inside_k = smoothstep(0.62, 0.88, msk.r);
	float ring_k = smoothstep(0.12, 0.4, msk.r) * (1.0 - inside_k);
	float meadow = clamp(ctl_read.b + (gn_of(gxz * 0.045) - 0.5) * 0.5, 0.0, 1.0);
	float patches = mix(0.72, 1.0, smoothstep(0.25, 0.6, gn_of(gxz * 0.33 + 17.0)));
	float density = sward_density(meadow, ctl_read.a, sw.b, 1.0, patches, smoothstep(0.35, 0.8, sw.r), paved, ring_k,
			inside_k, msk.g);
	// any ground with a fair share of turf takes the meadow's tone whole: no pale holes, no paler far meadow
	float under = smoothstep(0.05, 0.55, sward_cover(density, 1.0));
	if (on_road > 0.0) {
		// a road's rim takes it too, ragged; its middle stays pale. Further out the verge thins the turf.
		float edge_m = edge_raw + (gn_of(gxz / edge_bite_m + 23.0) - 0.5) * edge_bite_depth_m;
		float thinned = sward_density(meadow, ctl_read.a, sw.b, smoothstep(0.5, 2.2, edge_raw), patches,
				smoothstep(0.35, 0.8, sw.r * (1.0 - road_k)), paved, ring_k, inside_k, msk.g);
		float verge = smoothstep(0.05, 0.55, sward_cover(thinned, 1.0));
		under = mix(under * smoothstep(0.0, 1.0, edge_m), verge, smoothstep(1.2, 2.2, edge_m));
	}
	under *= show;
	vec3 toned = albedo * mix(sward_ground_value, sward_ground_value_far, smoothstep(8.0, 30.0, dist));
	return vec4(leaf_green(mix(albedo, toned, under), sward_ground_green * under), under);
}
