shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
// The billboard level of the slice's own trees (110 m and beyond, VegetationField): mat_billboard_tree as before, plus
// the mist at the foot of the far wood (LOOK-1). FarHaze copies the material's colour into `tint` every frame, so the
// day's green (LeafGreen) reaches it. With no mist the picture is the plain material's.

#include "res://shaders/far_fog.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(1.0);
uniform float specular_share : hint_range(0.0, 1.0) = 0.5;
uniform float bark_stays : hint_range(0.0, 1.0) = 0.0;     // 1: `tint` colours the leaves alone (tall pines show their trunk)
uniform float alpha_cut = 0.5;
uniform float surface_roughness = 1.0;

void fragment() {
	vec4 own = texture(atlas, UV);
	float bark = bark_stays * smoothstep(0.0, 0.12, (own.r - own.g) / max(own.r, 0.001));   // bark is brown in the atlas, leaves green
	vec4 t = own * mix(tint, vec4(1.0), bark);
	vec3 albedo = t.rgb;
	float mist = far_mist_amount(length(VERTEX), (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	EMISSION = far_mist_over(length(VERTEX), mist, albedo);
	ALBEDO = albedo;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = surface_roughness;
	SPECULAR = specular_share * (1.0 - mist);
}
