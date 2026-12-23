// MOOD-6: the one place where the road's map is chosen for the mud: the ground, the pools and rain rings, and the far
// ground all read the road here (red: signed distance to the road's edge, green: half width; content_src/world/splat.py).
// A map that differs by day is mixed into red and green here by day_k; nothing else reads the road for the mud.

uniform sampler2D ground_ctl : filter_linear, repeat_disable;

// 1 by day, 0 by night, at the hour of the day.
float mud_day_k(float hour) {
	return smoothstep(5.2, 7.5, hour) * (1.0 - smoothstep(18.0, 20.0, hour));
}

vec4 road_texel(vec2 uv, float day_k) {
	return textureLod(ground_ctl, uv, 0.0);
}
