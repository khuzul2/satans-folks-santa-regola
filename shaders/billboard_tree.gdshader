// billboard_tree: far-LOD tree impostor (art-direction.md 9: billboard at 110 m). Alpha-scissor, opaque pass,
// faces the camera around Y only. Without a texture it draws a procedural conifer silhouette, so a bare QuadMesh works.
// Hatching is anchored to the card (UV), so it does not crawl as the card turns.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/woodcut.gdshaderinc"

group_uniforms tree;
uniform bool use_texture = false;
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 foliage_color : source_color = vec3(0.0168, 0.0242, 0.0185);  // pine black-green #232B25
uniform vec3 trunk_color : source_color = vec3(0.0130, 0.0116, 0.0122);
uniform vec2 card_size = vec2(7.0, 13.0);   // metres the card covers, for the hatch scale
uniform float tiers : hint_range(3.0, 8.0) = 5.0;
uniform float scissor : hint_range(0.05, 0.95) = 0.5;
uniform float tree_seed = 0.0;
group_uniforms;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], MODEL_MATRIX[1],
			vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, MODEL_MATRIX[1].xyz)), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

// 0 = background, 1 = foliage, 2 = trunk. x in -1..1, y in 0..1 from the ground.
vec2 silhouette(float x, float y, float seed) {
	float ax = abs(x);
	if (ax < 0.07 * (1.0 - y * 0.5) && y < 0.3) {
		return vec2(1.0, 2.0);
	}
	float best = 0.0;
	for (int k = 0; k < 8; k++) {
		float kf = float(k);
		if (kf >= tiers) {
			break;
		}
		float b = 0.14 + kf * (0.74 / tiers);
		float h = 0.42 - kf * 0.025;
		float f = (y - b) / h;
		if (f > 0.0 && f < 1.0) {
			float jag = (nz_value(vec2(y * 46.0 + kf * 3.1, seed + kf)) - 0.5) * 0.12 + sin(y * 90.0 + kf) * 0.02;
			float w = (1.0 - f) * (0.78 - kf * 0.07) + jag * (1.0 - f);
			if (ax < w) {
				best = 1.0;
			}
		}
	}
	return vec2(best, 1.0);
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float y = 1.0 - UV.y;
	vec3 col;
	float a;
	if (use_texture) {
		vec4 t = texture(albedo_tex, UV);
		col = t.rgb;
		a = t.a;
	} else {
		vec2 s = silhouette(x, y, tree_seed);
		a = s.x;
		float shade = 0.75 + 0.5 * nz_fbm2(vec2(x * 6.0, y * 9.0) + tree_seed);
		shade *= 0.55 + 0.6 * y;     // darker at the skirt
		col = (s.y > 1.5 ? trunk_color : foliage_color) * shade;
	}
	if (a < scissor) {
		discard;
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// A rounded normal that turns with the card: right, toward the camera, and up.
	vec3 right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 front = normalize(vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z));
	vec3 n_world = normalize(right * x * 0.9 + front * 0.55 + vec3(0.0, 0.5, 0.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	// hatch: card-anchored plane sample
	v_hatch = vec4(0.0);
	v_hatch_plain = 1.0;      // the far pines keep their approved green (VIS-8)
	float fade = 1.0 - smoothstep(150.0, 400.0, length(VERTEX)); // impostors are far: the mips already grey the strokes
	if (hatch_strength > 0.001 && fade > 0.01) {
		vec3 p = vec3(UV * card_size, 0.0);
		v_hatch = woodcut_sample(p, dFdx(p), dFdy(p), vec3(0.0, 0.0, 1.0), 0.0) * fade;
	}
}

void light() {
	woodcut_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION, ALBEDO, ROUGHNESS, METALLIC, SPECULAR_AMOUNT,
			LIGHT_IS_DIRECTIONAL, v_hatch, v_hatch_plain, 1.0, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
