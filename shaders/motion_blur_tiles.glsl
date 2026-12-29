#[compute]
#version 450
// The longest velocity near each pixel, for shaders/motion_blur.gdshader (MotionBlurVelocity). Step 0: the longest in
// each tile of k x k velocity texels. Step 1: the longest of each tile and its eight neighbours. A tile is at least as
// long as the longest smear, so whatever can smear over a pixel lies within its neighbourhood.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0) uniform sampler2D source_tex;
layout(rgba16f, set = 0, binding = 1) uniform restrict writeonly image2D out_image;

layout(push_constant, std430) uniform Params {
	ivec2 out_size;
	int k;
	int step_index;
} params;

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, params.out_size))) {
		return;
	}
	ivec2 source_size = textureSize(source_tex, 0);
	ivec2 from = params.step_index == 0 ? at * params.k : at - 1;
	ivec2 to = params.step_index == 0 ? from + params.k : at + 2;
	from = max(from, ivec2(0));
	to = min(to, source_size);
	// in texels, so that the picture's shape does not favour one direction
	vec2 shape = params.step_index == 0 ? vec2(source_size) : vec2(source_size * params.k);
	vec2 longest = vec2(0.0);
	float best = 0.0;
	for (int y = from.y; y < to.y; y++) {
		for (int x = from.x; x < to.x; x++) {
			vec2 v = texelFetch(source_tex, ivec2(x, y), 0).xy;
			vec2 px = v * shape;
			float size = dot(px, px);
			if (size > best) {
				best = size;
				longest = v;
			}
		}
	}
	imageStore(out_image, at, vec4(longest, 0.0, 0.0));
}
