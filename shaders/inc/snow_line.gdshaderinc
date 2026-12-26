// The snow line of the valley walls (game-design.md 3; src/world/snow_line.gd feeds it). The line is a world height
// for each of 16 wedges round the valley, blended between neighbours. It wanders with noise, lies lower on north
// faces and in gullies, breaks into patches at its edge and toward the slice, which takes no snow. A low line wanders
// and feathers less than a high one (down to half), so that its levels stay apart on the low slopes the village sees.

uniform float snow_on = 0.0;
uniform float snow_sector[16];
uniform vec4 snow_edge = vec4(30.0, 45.0, 18.0, 45.0);     // wander, gully depth, aspect, feather (metres)
uniform vec4 snow_limits = vec4(40.0, 30.0, 0.45, 0.8);   // lowest y, patches toward the slice (m), rock share, tree dust
uniform vec3 snow_colour : source_color = vec3(0.585, 0.615, 0.66);

float snow_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float snow_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(snow_hash(i), snow_hash(i + vec2(1.0, 0.0)), f.x),
			mix(snow_hash(i + vec2(0.0, 1.0)), snow_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Metres outside the slice's two rectangles (FarForest.RECTS).
float snow_off_slice(vec2 p) {
	vec2 a = max(abs(p - vec2(64.0, 96.0)) - vec2(192.0, 224.0), vec2(0.0));
	vec2 b = max(abs(p - vec2(0.0, 416.0)) - vec2(64.0, 96.0), vec2(0.0));
	return min(length(a), length(b));
}

// 0..1 of snow lying at `wpos` on ground with the world normal `n`, on open level ground.
float snow_cover(vec3 wpos, vec3 n) {
	if (snow_on < 0.5) {
		return 0.0;
	}
	vec2 p = wpos.xz;
	float a = fract(atan(p.x, -p.y) / TAU) * 16.0;
	int i = int(a) % 16;
	float line = mix(snow_sector[i], snow_sector[(i + 1) % 16], fract(a));
	float span = clamp((line - 20.0) * 0.005, 0.5, 1.0);
	// North faces (normal towards -z) hold it lower.
	line += ((snow_noise(p * 0.0042) - 0.5) * 2.0 * snow_edge.x + (snow_noise(p * 0.017 + 9.0) - 0.5) * snow_edge.x * 0.7
			+ n.z * snow_edge.z) * span;
	// Runnels down the fall of the slope: streaks that are narrow across and long in height.
	float across = abs(n.x) > abs(n.z) ? p.y : p.x;
	float gully = smoothstep(0.52, 0.8, snow_noise(vec2(across * 0.028 + snow_noise(vec2(wpos.y * 0.012, across * 0.008)) * 1.6, wpos.y * 0.0045)));
	line -= gully * snow_edge.y * span;
	float rag = snow_noise(p * 0.02) - 0.5;
	line = max(line, snow_limits.x + rag * 24.0);
	// Thin patches begin a little under the line; it is closed some way above.
	float depth = clamp((wpos.y - line) / (snow_edge.w * span) * 0.75 + 0.25, 0.0, 1.0);
	// Toward the slice it thins into patches the same way.
	depth = min(depth, snow_off_slice(p) * (1.0 + rag * 1.4) / snow_limits.y);
	if (depth <= 0.0) {
		return 0.0;
	}
	float patchy = snow_noise(p * 0.031 + wpos.y * 0.021) * 0.55 + snow_noise(p * 0.093 + wpos.y * 0.05) * 0.3
			+ snow_noise(p * 0.23 + wpos.y * 0.11) * 0.15;
	float lies = smoothstep(-0.07, 0.07, depth * 1.3 - 0.1 - patchy);
	// Thin where it has only just come.
	return lies * mix(0.7, 1.0, smoothstep(0.2, 0.7, depth));
}
