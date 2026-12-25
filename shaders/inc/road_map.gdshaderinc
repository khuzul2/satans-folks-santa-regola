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

// The day's road at `uv`, its four texels blended here with float weights: the filtering unit's weights and results go in
// steps, stairs of millimetres to centimetres in the distance, and the mud's relief (the screen slope of its height) drew
// them as a woven dot pattern (P3-81). Only the near ground and the rain rings pay (ROAD_SMOOTH, set by inc/puddle).
vec2 road_mud_at(vec2 uv) {
#ifdef ROAD_SMOOTH
	ivec2 last = textureSize(road_mud, 0) - 1;
	vec2 t = uv * vec2(last + 1) - 0.5;
	ivec2 i = ivec2(floor(t));
	vec2 f = t - floor(t);
	vec2 a = texelFetch(road_mud, clamp(i, ivec2(0), last), 0).rg;
	vec2 b = texelFetch(road_mud, clamp(i + ivec2(1, 0), ivec2(0), last), 0).rg;
	vec2 c = texelFetch(road_mud, clamp(i + ivec2(0, 1), ivec2(0), last), 0).rg;
	vec2 d = texelFetch(road_mud, clamp(i + ivec2(1, 1), ivec2(0), last), 0).rg;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
#else
	return textureLod(road_mud, uv, 0.0).rg;
#endif
}

// Red, green: the road; blue, alpha: the control map's meadow and forest shares.
vec4 road_texel(vec2 uv, float day_k) {
	vec4 ctl = textureLod(ground_ctl, uv, 0.0);
	if (day_k > 0.0) {
		ctl.rg = mix(ctl.rg, road_mud_at(uv + road_jag(uv, vec2(1024.0))), day_k);
	}
	return ctl;
}
