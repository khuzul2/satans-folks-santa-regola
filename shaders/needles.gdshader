shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
// Bough cards of the tall pines (MOOD-10), of the firs (tools/forge/build_firs.py) and the bare trees' twigs (tools/forge/build_bare_trees.py);
// the vertex colour red of the last two is the shade inside the crown. Three things a plain material cannot do: the needles keep the same cover in
// every mip level in use, both sides of a card take the light of the crown they belong to (the mesh carries those normals), and
// a little light comes through from above, so that a crown seen from below is dark but not a black plate.

#include "res://shaders/far_fog.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);              // LeafGreen paints the day's green here
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.42;
uniform float mip_gain : hint_range(0.0, 1.0) = 0.02;      // a touch more alpha per mip level: the sixth, the last before the far card, keeps its cover
uniform float underside : hint_range(0.0, 1.0) = 0.80;     // what is left of the light seen from below
uniform bool takes_far_mist = false;                       // trees that are drawn far off as they are, without a card (FarHaze.misted_mesh)
uniform float through : hint_range(0.0, 1.0) = 0.60;       // light that comes through the needles

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	float below = smoothstep(0.0, 0.7, -(INV_VIEW_MATRIX * vec4(VIEW, 0.0)).y);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;                                   // the engine turned it: take the crown's normal back
	}
	ALBEDO = t.rgb * tint.rgb * mix(1.0, underside, below) * COLOR.r;
	BACKLIGHT = ALBEDO * through;
	ROUGHNESS = 0.95;
	SPECULAR = 0.08;
	if (takes_far_mist) {
		float mist = far_mist_amount(length(VERTEX), (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
		EMISSION = far_mist_over(length(VERTEX), mist, ALBEDO);
		BACKLIGHT *= 1.0 - mist;
		SPECULAR *= 1.0 - mist;
	}
	ALPHA = clamp(t.a * (1.0 + max(textureQueryLod(albedo_tex, UV).y, 0.0) * mip_gain), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
}
