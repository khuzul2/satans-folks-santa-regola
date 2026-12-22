// Where rain water stands (VIS-3). The ground (master_world) and the rain rings (rain_splash_draw) both
// read it here, so a ring can only land on water. Needs noise.gdshaderinc included first.

const float PUDDLE_SCALE = 0.9;       // puddle noise cycles per metre
const float PUDDLE_THRESHOLD = 0.57;  // noise level where water stands in full rain (higher = less water)

float puddle_noise(vec2 world_xz) {
	return nz_fbm2(world_xz * PUDDLE_SCALE + 3.7);
}

// The noise level above which the ground holds water at this wetness: none until it really rains.
float puddle_level(float wetness) {
	return mix(1.05, PUDDLE_THRESHOLD, smoothstep(0.35, 1.0, wetness));
}
