// Dream look B, "Smoke and ember vision": no sky at all, a wall of umber smoke that never quite stops, slow
// layered density, and far off in it the amber smudges of other candles, burning where nobody walks.
shader_type sky;

#include "res://shaders/inc/noise.gdshaderinc"

uniform vec3 smoke_dark : source_color = vec3(0.045, 0.040, 0.038);
uniform vec3 smoke_light : source_color = vec3(0.24, 0.20, 0.175);
uniform vec3 glow_color : source_color = vec3(1.0, 0.55, 0.2);

const float TAU_C = 6.2831853;

float glows(vec3 d) {
	float a = atan(d.x, d.z) / TAU_C + 0.5;
	float sum = 0.0;
	for (int k = 0; k < 3; k++) {
		float cells = 9.0 + float(k) * 7.0;
		float yscale = 7.0 + float(k) * 6.0;
		vec2 p = vec2(a * cells, d.y * yscale);
		vec2 id = floor(p);
		vec2 f = fract(p);
		float h = nz_hash21(id + float(k) * 13.7);
		float h2 = nz_hash21(id.yx + 4.0 + float(k) * 3.1);
		vec2 c = vec2(0.25 + 0.5 * h2, 0.25 + 0.5 * h);
		float on = step(0.72, nz_hash21(id * 1.3 + 2.0 + float(k)));
		float r = length((f - c) * vec2(1.0, 1.2));
		float flick = 0.75 + 0.25 * sin(TIME * (1.5 + h * 3.0) + h * 30.0) * sin(TIME * 0.7 + h2 * 9.0);
		sum += on * exp(-r * r * 70.0) * flick * (0.7 - float(k) * 0.18) * smoothstep(0.01, 0.06, d.y) * smoothstep(0.55, 0.12, d.y);
	}
	return sum;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	vec2 p = vec2(atan(d.x, d.z) * 1.4, y * 3.0);
	float t = TIME * 0.025;
	float n1 = nz_fbm2(p * 1.1 + vec2(t, -t * 0.7));
	float n2 = nz_fbm2(p * 2.6 + vec2(-t * 1.6, t) + 11.0);
	float smoke = clamp(n1 * 0.9 + n2 * 0.5 - 0.35, 0.0, 1.0);
	vec3 col = mix(smoke_dark, smoke_light, smoke * smoke);
	// a lighter belt at the horizon where the smoke is thickest, and a very dark crown
	col += smoke_light * 0.8 * exp(-abs(y) * 5.0);
	col *= mix(1.0, 0.5, smoothstep(0.2, 0.9, y));
	col += glow_color * glows(d) * 0.55;
	if (y < 0.0) {
		col = mix(col, smoke_light * 0.9, 0.5);
	}
	COLOR = col;
}
