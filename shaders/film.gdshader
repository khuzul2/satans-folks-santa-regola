// Film texture (MOOD-4, FilmPass): one pass over the finished 3D picture, under the interface. Soft edges (four taps that
// spread towards the corners), a faint glow round the brightest areas (two low mips), dark corners, and grey grain that is
// strongest in the mid greys. grain_frame steps at the film's own rate; every amount of 0 leaves the picture alone.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float grain_amp = 0.0;
uniform float grain_px = 1.5;                 // at 1080 lines
uniform float grain_floor = 0.3;
uniform int grain_frame = 0;
uniform float corner = 0.0;
uniform float corner_start = 0.35;
uniform float soft_px = 0.0;                  // at 720 lines
uniform float glow = 0.0;
uniform float glow_threshold = 0.55;

float hash(ivec2 p, int frame) {
	uvec3 v = uvec3(uint(p.x), uint(p.y), uint(frame)) * 1664525u + 1013904223u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z;
	return float(v.x >> 8u) / 16777216.0;
}

// Value noise with one random value per grain cell, -1..1.
float grain_noise(vec2 p, int frame) {
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(hash(i, frame), hash(i + ivec2(1, 0), frame), f.x);
	float b = mix(hash(i + ivec2(0, 1), frame), hash(i + ivec2(1, 1), frame), f.x);
	return clamp((mix(a, b, f.y) - 0.5) * 3.2, -1.0, 1.0);
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	float lines = 1.0 / px.y;
	float r = length(SCREEN_UV * 2.0 - 1.0) * 0.70710678;    // 0 at the centre, 1 in a corner
	float edge = smoothstep(corner_start, 1.0, r);
	vec3 col = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	float soft = soft_px * lines / 720.0 * edge;
	if (soft > 0.2) {
		vec2 o = px * soft * 0.5;
		vec3 around = textureLod(screen_tex, SCREEN_UV + vec2(o.x, o.y), 0.0).rgb
				+ textureLod(screen_tex, SCREEN_UV + vec2(-o.x, o.y), 0.0).rgb
				+ textureLod(screen_tex, SCREEN_UV + vec2(o.x, -o.y), 0.0).rgb
				+ textureLod(screen_tex, SCREEN_UV + vec2(-o.x, -o.y), 0.0).rgb;
		col = around * 0.25;
	}
	if (glow > 0.0) {
		vec2 g = px * 12.0;
		vec3 wide = textureLod(screen_tex, SCREEN_UV + vec2(g.x, g.y * 0.5), 3.5).rgb
				+ textureLod(screen_tex, SCREEN_UV - vec2(g.x, g.y * 0.5), 3.5).rgb
				+ textureLod(screen_tex, SCREEN_UV + vec2(-g.x * 0.5, g.y), 4.5).rgb
				+ textureLod(screen_tex, SCREEN_UV - vec2(-g.x * 0.5, g.y), 4.5).rgb;
		wide *= 0.25;
		col += max(wide - glow_threshold, vec3(0.0)) / (1.0 - glow_threshold) * glow * (1.0 - col);
	}
	col *= 1.0 - corner * edge;
	if (grain_amp > 0.0) {
		float cell = max(grain_px * lines / 1080.0, 1.0);
		float l = clamp(dot(col, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
		float weight = mix(grain_floor, 1.0, 4.0 * l * (1.0 - l));
		col += grain_noise(FRAGCOORD.xy / cell, grain_frame) * grain_amp * weight;
	}
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
