#[compute]
#version 450
// The scene's velocity (xy) and view depth in metres (z) at half the internal size, for shaders/motion_blur.gdshader
// and the tiles (MotionBlurVelocity).

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0) uniform sampler2D velocity_tex;
layout(set = 0, binding = 1) uniform sampler2D depth_tex;
layout(rgba16f, set = 0, binding = 2) uniform restrict writeonly image2D out_image;

layout(push_constant, std430) uniform Params {
	mat4 back;          // this frame's clip space to the last one's
	ivec2 source_size;
	ivec2 out_size;
	vec4 depth;         // view depth is 1 / (x * stored depth + y)
} params;

const float FAR = 60000.0;   // nothing drawn (depth 0, reversed): the sky

// Where the pixel was minus where it is, in UV. (-1, -1) marks what has not moved by itself: the camera's share.
vec2 velocity_at(ivec2 p) {
	vec2 v = texelFetch(velocity_tex, p, 0).xy;
	if (v.x > -1.0 || v.y > -1.0) {
		return v;
	}
	vec2 uv = (vec2(p) + 0.5) / vec2(params.source_size);
	vec4 was = params.back * vec4(uv * 2.0 - 1.0, texelFetch(depth_tex, p, 0).x, 1.0);
	return was.w > 0.0 ? was.xy / was.w * 0.5 + 0.5 - uv : vec2(0.0);
}

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, params.out_size))) {
		return;
	}
	// The nearest of each 2x2 gives its velocity and depth, so a thing's outline is its own: a still weapon keeps its
	// rim sharp, a fast one keeps its speed to the edge. Reversed depth: the largest is the nearest.
	ivec2 near = ivec2(0);
	float nearest = -1.0;
	for (int i = 0; i < 4; i++) {
		ivec2 p = min(at * 2 + ivec2(i & 1, i >> 1), params.source_size - 1);
		float d = texelFetch(depth_tex, p, 0).x;
		if (d > nearest) {
			nearest = d;
			near = p;
		}
	}
	float metres = nearest > 0.0 ? min(1.0 / (params.depth.x * nearest + params.depth.y), FAR) : FAR;
	imageStore(out_image, at, vec4(velocity_at(near), metres, 0.0));
}
