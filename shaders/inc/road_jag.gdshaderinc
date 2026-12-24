// MOOD-6: the road's map has a cliff along the lane (a jump of several metres between two neighbouring texels, x -1 to 0,
// z 40 to 98), which no noise on the distance can move: its edge was cut as with a ruler. There, and only there, the map
// is read a little out of true by day, the same way for the mud (inc/road_map) and the grass that grows up to it
// (grass_cover), so the two edges stay together. Every other road edge is read exactly. Needs noise.gdshaderinc first.

uniform float road_edge_jag = 0.7;                       // m, half of it each way
uniform vec4 road_cliff = vec4(-0.5, 0.0, 39.0, 99.0);   // x of the cliff (y unused), z from and to (m)

// 0..1 how near the world place `p` lies to the cliff: within `full` m all of it, none beyond `none` m.
float road_cliff_near(vec2 p, float full, float none) {
	return (1.0 - smoothstep(full, none, abs(p.x - road_cliff.x)))
			* smoothstep(road_cliff.z - 0.5, road_cliff.z + 0.5, p.y) * (1.0 - smoothstep(road_cliff.w - 0.5, road_cliff.w + 0.5, p.y));
}

// The offset to add to the map coordinate `uv`; `size`: the metres the map spans, centred on the world's origin.
vec2 road_jag(vec2 uv, vec2 size) {
	vec2 p = uv * size - size * 0.5;
	float near = road_cliff_near(p, 0.8, 1.6);
	if (near <= 0.0) {
		return vec2(0.0);
	}
	vec2 at = p * 1.7;
	return (vec2(nz_value(at), nz_value(at + 17.0)) - 0.5) * road_edge_jag * near / size;
}
