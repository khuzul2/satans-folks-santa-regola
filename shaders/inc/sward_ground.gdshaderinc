// VIS-36: the ground's tint by day under and around the turf (master_world.gdshader). The turf's rules are the cards' own
// (inc/sward_density.gdshaderinc). GrassField sets the values.

#include "res://shaders/inc/leaf_green.gdshaderinc"
#include "res://shaders/inc/sward_density.gdshaderinc"

uniform sampler2D sward_noise : filter_linear, repeat_enable;     // GrassField's noise tile and footprint mask
uniform sampler2D sward_mask : filter_linear, repeat_disable;
uniform sampler2D road_map : filter_linear, repeat_disable;      // the road distance and width, unmangled by the import
uniform float sward_ground_value : hint_range(0.0, 1.0) = 1.0;    // ground albedo where turf stands (1 = no tint)
uniform float sward_ground_value_far : hint_range(0.0, 1.0) = 1.0; // the same further off, where the haze and the gloss lighten it
uniform float sward_ground_green : hint_range(0.0, 1.0) = 0.0;    // and how much leaf hue it takes
uniform float sward_ground_matte : hint_range(0.0, 1.0) = 0.0;    // and how much of the sky's gloss it loses
uniform float edge_bite_m = 0.75;                                  // size of the bites along a road's rim
uniform float edge_bite_depth_m = 0.8;                            // and how far they reach across it
uniform vec4 sward_paved_box = vec4(-22.0, -54.0, 21.0, 21.0);  // x, z from and to: all paving lies inside (tested)
uniform vec2 sward_reach = vec2(60.0, 110.0);                     // the tint fades out before the hills (m)

// The ground where turf would grow takes the turf's tone, with a ragged rim along the roads, also far beyond the
// blades. `sw` is the splat (normalised) and `ctl` the ground control, both as the terrain already read them; `flatness`
// is the world normal's y. Call by day only. Returns the albedo and, in w, the turf's share here: the caller takes the
// gloss off by it (at a shallow view the pale ground is mostly the mirrored sky, not albedo).
// It runs on every pixel of ground, so it reads little: the mask, the road and, on a road's rim, the noise once. The
// turf's share saturates wherever any turf grows, so the cards' slow patches are a constant here.
vec4 sward_tint(vec3 albedo, sampler2D splat, vec4 sw, vec4 ctl, vec2 gxz, vec2 wuv, float dist, float flatness, float day_k) {
	float show = day_k * smoothstep(0.75, 0.9, flatness) * (1.0 - smoothstep(sward_reach.x, sward_reach.y, dist));
	if (show <= 0.0) {
		return vec4(albedo, 0.0);
	}
	vec2 msk = textureLod(sward_mask, wuv, 0.0).rg;
	float paved = sw.a;
	// no turf within 2.4 m of paving, as for the cards; paving lies only around the square, so only there is it looked for
	if (all(greaterThan(gxz, sward_paved_box.xy)) && all(lessThan(gxz, sward_paved_box.zw))) {
		vec2 tap = vec2(2.4) / vec2(1024.0);
		paved = max(paved, max(max(textureLod(splat, wuv + vec2(tap.x, 0.0), 0.0).a, textureLod(splat, wuv - vec2(tap.x, 0.0), 0.0).a),
				max(textureLod(splat, wuv + vec2(0.0, tap.y), 0.0).a, textureLod(splat, wuv - vec2(0.0, tap.y), 0.0).a)));
	}
	float inside_k = smoothstep(0.62, 0.88, msk.r);
	float density = sward_density(ctl.b, ctl.a, sw.b, 1.0, 0.86, smoothstep(0.35, 0.8, sw.r), paved,
			smoothstep(0.12, 0.4, msk.r) * (1.0 - inside_k), inside_k, msk.g);
	// any ground with a fair share of turf takes the meadow's tone whole: no pale holes, no paler far meadow
	float under = smoothstep(0.05, 0.55, sward_cover(density, 1.0));
	// a road's rim breaks up in broad bites; its middle stays pale
	vec2 road = textureLod(road_map, wuv, 0.0).rg;
	float edge_m = road.r * 8.0 - 3.0;
	if (road.g > 0.01 && edge_m < 1.0) {
		edge_m += (textureLod(sward_noise, (gxz / edge_bite_m + 23.0) * 0.125, 0.0).r - 0.5) * edge_bite_depth_m;
		under *= smoothstep(-0.7, 0.0, edge_m);
	}
	under *= show;
	vec3 toned = albedo * mix(sward_ground_value, sward_ground_value_far, smoothstep(8.0, 30.0, dist));
	return vec4(leaf_green(mix(albedo, toned, under), sward_ground_green * under), under);
}
