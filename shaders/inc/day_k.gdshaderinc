// 1 by day, 0 by night, at the hour of the day: the hours of the turf's day_k (grass_cover.gdshader).
float mud_day_k(float hour) {
	return smoothstep(5.2, 7.5, hour) * (1.0 - smoothstep(18.0, 20.0, hour));
}
