shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// The far forest: the crossed pine cards of the tree atlas, fogged like the backdrop behind them. A tree of the
// slice grows out of the ground as the camera draws away (grow_from to grow_to), so nothing pops into view.

#include "res://shaders/far_fog.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform float alpha_cut = 0.2;                    // low: mipmaps thin a distant card
uniform vec3 tint : source_color = vec3(0.62, 0.68, 0.62);
uniform float tint_jitter = 0.25;
uniform float grow_from = -2.0;                   // metres from the camera; below zero: always full size
uniform float grow_to = -1.0;

varying float shade;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float d = distance(origin.xz, CAMERA_POSITION_WORLD.xz);
	VERTEX *= smoothstep(grow_from, grow_to, d);
	float h = fract(sin(dot(floor(origin.xz), vec2(12.9898, 78.233))) * 43758.5453);
	shade = 1.0 + (h - 0.5) * 2.0 * tint_jitter;
}

void fragment() {
	vec4 t = texture(atlas, UV);
	vec3 albedo = t.rgb * tint * shade;
	EMISSION = far_fog(length(VERTEX), (INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).y, albedo);
	ALBEDO = albedo;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = 1.0;
	// One soft light for both cards: their true normals would make one dark and one bright.
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0) * 0.8 + vec3(0.0, 0.0, 0.4));
}
