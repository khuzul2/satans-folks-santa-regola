shader_type canvas_item;
// Film motion blur (MotionBlur): the picture smeared along the velocity, centred on the frame as an open shutter is, and
// the outline of a fast thing with it (after McGuire et al. 2012, "A Reconstruction Filter for Plausible Motion Blur").
// Under the film texture, so the grain and the interface stay sharp. The length is MotionBlur.length_px.
// The taps lie along the longest velocity near the pixel. Each stands for one part of the shutter's time, and shows
// instead of this pixel if a thing in front of it smears as far as here, or if this pixel's own smear reaches that far
// and shows what lies behind it. Hard reach (McGuire's cylinder) rather than his cones: that is a shutter's box, so the
// outline is half covered on both sides of its edge and shows no step.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D velocity_tex : filter_nearest, repeat_disable, hint_default_black;   // xy velocity, z metres
uniform sampler2D tiles_tex : filter_nearest, repeat_disable, hint_default_black;
uniform float tile_texels = 1.0;
uniform float shutter_ratio = 0.0;
uniform float rest_share = 0.004;
uniform float cap_share = 0.02;
uniform float cap_knee = 0.6;
uniform float min_px = 1.0;
uniform int taps = 8;
uniform float depth_soft_m = 0.1;

// MotionBlur.length_px: the smear drawn for a velocity, in px
float smear_px(vec2 velocity, vec2 size) {
	float long_px = length(velocity * size) * shutter_ratio;
	float rest = rest_share * size.x;
	long_px *= smoothstep(rest, 2.0 * rest, long_px);
	float cap = cap_share * size.x;
	float knee = cap_knee * cap;
	if (long_px > knee) {
		long_px = knee + (cap - knee) * (1.0 - exp((knee - long_px) / max(cap - knee, 0.001)));
	}
	return long_px >= min_px ? long_px : 0.0;
}

// 1 within a smear that reaches `half_px` to each side, 0 beyond
float reaches(float half_px, float far_px) {
	return half_px > 0.0 ? 1.0 - smoothstep(0.95 * half_px, 1.05 * half_px, far_px) : 0.0;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 col = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec2 size = 1.0 / SCREEN_PIXEL_SIZE;
	// the tile is looked up a little off, another way at every pixel, so no tile border shows
	vec2 off = vec2(hash(FRAGCOORD.xy), hash(FRAGCOORD.yx + 19.19)) - 0.5;
	vec2 tile = SCREEN_UV * vec2(textureSize(velocity_tex, 0)) / tile_texels + off * 0.5;
	ivec2 at = clamp(ivec2(floor(tile)), ivec2(0), textureSize(tiles_tex, 0) - 1);
	vec2 moved = texelFetch(tiles_tex, at, 0).xy;
	float reach_px = 0.5 * smear_px(moved, size);
	if (reach_px > 0.0) {                              // nothing fast near: nearly the whole of a calm frame
		vec3 here = textureLod(velocity_tex, SCREEN_UV, 0.0).xyz;
		float own = 0.5 * smear_px(here.xy, size);
		vec2 along = normalize(moved * size) * SCREEN_PIXEL_SIZE;
		// interleaved gradient noise: each pixel starts its taps elsewhere, so no steps show (the grain hides the rest)
		float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		vec3 sum = vec3(0.0);
		float total = 0.0;
		float hidden = 0.0;                            // taps that fell on a still thing in front: they tell nothing
		for (int i = 0; i < taps; i++) {
			float far_px = ((float(i) + jitter) / float(taps) * 2.0 - 1.0) * reach_px;
			vec2 uv = SCREEN_UV + along * far_px;
			vec3 there = textureLod(velocity_tex, uv, 0.0).xyz;
			float theirs = 0.5 * smear_px(there.xy, size);
			float in_front = clamp(1.0 - (there.z - here.z) / depth_soft_m, 0.0, 1.0);
			float behind = clamp(1.0 - (here.z - there.z) / depth_soft_m, 0.0, 1.0);
			// the taps spread as far as the longest smear near: fewer fall within a shorter one, so each counts for more
			float w_in = in_front * reaches(theirs, abs(far_px)) * clamp(reach_px / max(theirs, 0.001), 1.0, 3.0);
			float mine = reaches(own, abs(far_px)) * clamp(reach_px / max(own, 0.001), 1.0, 3.0);
			float w_out = behind * mine;
			float w = max(w_in, w_out);
			sum += textureLod(screen_tex, uv, 0.0).rgb * w;
			total += w;
			hidden += max(mine * (1.0 - behind) - w, 0.0);
		}
		// what is behind a still thing is smeared up to its edge: the parts hidden by it are left out of the time
		float time = max(float(taps) - hidden, total);
		if (time > 0.5) {
			col = (sum + col * (time - total)) / time;
		}
	}
	COLOR = vec4(col, 1.0);
}
