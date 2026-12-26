shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled, skip_vertex_transform;
// The far forest: one pine card of the tree atlas per tree, turned to face the camera, fogged like the backdrop behind. A tree of the
// slice grows out of the ground as the camera draws away (grow_from to grow_to), so nothing pops into view.

#include "res://shaders/far_fog.gdshaderinc"
#include "res://shaders/inc/leaf_green.gdshaderinc"
#include "res://shaders/inc/snow_line.gdshaderinc"
uniform float green_amount : hint_range(0.0, 1.0) = 0.6;

uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform float alpha_cut = 0.2;                    // low: mipmaps thin a distant card
uniform vec3 tint : source_color = vec3(0.62, 0.68, 0.62);
uniform float tint_jitter = 0.25;
uniform float grow_from = -2.0;                   // metres from the camera; below zero: always full size
uniform float grow_to = -1.0;

varying float shade;
varying float snow;
varying float up_tree;                            // metres over the foot

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec2 to_eye = CAMERA_POSITION_WORLD.xz - origin.xz;
	float d = length(to_eye);
	to_eye /= max(d, 0.001);
	float grown = smoothstep(grow_from, grow_to, d);
	float h = fract(sin(dot(floor(origin.xz), vec2(12.9898, 78.233))) * 43758.5453);
	// Every second tree is mirrored, so that not all share one silhouette.
	vec3 side = vec3(to_eye.y, 0.0, -to_eye.x) * VERTEX.x * length(MODEL_MATRIX[0].xyz) * (fract(h * 7.0) < 0.5 ? -1.0 : 1.0);
	vec3 up = vec3(0.0, VERTEX.y * length(MODEL_MATRIX[1].xyz), 0.0);
	VERTEX = (VIEW_MATRIX * vec4(origin + (side + up) * grown, 1.0)).xyz;
	// One soft light for every card: mostly from above, partly towards the eye.
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(to_eye.x * 0.4, 0.8, to_eye.y * 0.4));
	shade = 1.0 + (h - 0.5) * 2.0 * tint_jitter;
	// By the height the tree stands at, so that the whole crown takes the same snow (the ridge trees only).
	snow = snow_cover(origin + vec3(0.0, 4.0, 0.0), vec3(0.0, 1.0, 0.0));
	up_tree = up.y;
}

void fragment() {
	vec4 t = texture(atlas, UV);
	vec3 albedo = leaf_green(t.rgb * tint * shade, green_amount);
	if (snow > 0.0) {
		// On the lit boughs and more towards the top; the needles' dark stays in between.
		float boughs = smoothstep(0.02, 0.2, dot(t.rgb, vec3(0.3333)));
		float dust = snow * snow_limits.w * (0.55 + 0.6 * boughs) * smoothstep(0.5, 6.0, up_tree);
		albedo = mix(albedo, snow_colour, clamp(dust, 0.0, 1.0));
	}
	EMISSION = far_fog(length(VERTEX), (INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).y,
			(INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 1.0, albedo);
	ALBEDO = albedo;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = 1.0;
	NORMAL = normalize(NORMAL * (FRONT_FACING ? 1.0 : -1.0));
}
