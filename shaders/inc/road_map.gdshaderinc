// MOOD-6: the one place where the road's map is chosen for the mud: the ground, the pools and rain rings, and the far
// ground all read the road here (red: signed distance to the road's edge, green: half width; content_src/world/splat.py).
// By day the road is road_mud.png, the turf's road (ground_road.png) without the turf's shift; by night the control map,
// as approved. Nothing else reads the road for the mud.

uniform sampler2D ground_ctl : filter_linear, repeat_disable;
uniform sampler2D road_mud : hint_default_white, filter_linear, repeat_disable;
#include "res://shaders/inc/road_jag.gdshaderinc"

// 1 by day, 0 by night, at the hour of the day: the hours of the turf's day_k (grass_cover.gdshader).
float mud_day_k(float hour) {
	return smoothstep(5.2, 7.5, hour) * (1.0 - smoothstep(18.0, 20.0, hour));
}

// Red, green: the road; blue, alpha: the control map's meadow and forest shares.
vec4 road_texel(vec2 uv, float day_k) {
	vec4 ctl = textureLod(ground_ctl, uv, 0.0);
	if (day_k > 0.0) {
		ctl.rg = mix(ctl.rg, textureLod(road_mud, uv + road_jag(uv, vec2(1024.0)), 0.0).rg, day_k);
	}
	return ctl;
}
