// craft_tallow: the tallow of the corpse candle (tools/forge/craft, shapes.corpse_candle): held_candle_wax with a skin of its own. The light of its flame
// comes through the upper tallow (`lit`), amber, or blue when the rite is done (`warmth`).
shader_type spatial;
render_mode cull_back;

#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.80, 0.79, 0.76);
uniform vec3 warmth : source_color = vec3(1.0, 0.44, 0.14);
uniform float warmth_energy = 0.55;
uniform float lit : hint_range(0.0, 1.5) = 0.0;                // the flame above: 1 burning .. 0 out
uniform float top = 0.1846;                                    // where the tallow ends under the wick
uniform float reach_m = 0.016;                                 // how far down the light comes through

varying float v_depth;

void vertex() {
	v_depth = max(top - VERTEX.y, 0.0);
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}

void fragment() {
	vec3 a = texture(albedo_tex, UV).rgb;
	ALBEDO = a * tint;
	NORMAL_MAP = texture(normal_tex, UV).xyz;
	ROUGHNESS = texture(roughness_tex, UV).r;
	SPECULAR = 0.30;
	AO = texture(ao_tex, UV).r;
	AO_LIGHT_AFFECT = 0.3;
	float grey = dot(a, vec3(0.299, 0.587, 0.114));
	EMISSION = warmth * warmth_energy * lit * (0.006 + exp(-v_depth / reach_m)) * smoothstep(0.02, 0.35, grey);
}
