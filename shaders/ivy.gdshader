shader_type spatial;
render_mode cull_disabled;
// Old ivy on the houses' walls (tools/forge/build_ivy.py): bark, shoots, leaves and, from afar, sprigs, all from one picture (tex_ivy).
// Leaves are dark and a little glossy and take the day's leaf green; what hangs behind others lies in their shade. No light comes through
// them: behind them is the wall.
// The wood keeps its brown grey. A wind only stirs the outer leaves: the plant holds on to its wall.
// Vertex colour: r the shade inside the plant, g the leaf's own number, b how freely it moves (0 = wood).

global uniform vec3 g_wind;
global uniform float g_wetness;
#include "res://shaders/inc/leaf_green.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float leaf_value : hint_range(0.0, 2.0) = 1.10;       // how bright leaves are beside their picture
uniform float by_night : hint_range(0.0, 2.0) = 0.75;         // ... and by night beside the day: against moonlit plaster they stay dark
uniform float wood_value : hint_range(0.0, 2.0) = 0.80;
uniform float green_amount : hint_range(0.0, 1.0) = 0.85;
uniform float spec : hint_range(0.0, 1.0) = 0.18;
uniform float normal_depth : hint_range(0.0, 2.0) = 0.9;
uniform float mip_gain : hint_range(0.0, 1.0) = 0.10;         // a touch more alpha per mip level, so that a far plant keeps its cover
const float WOOD_EDGE = 0.128;                                // bark and shoots lie left of this in the picture

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ws = length(g_wind.xz);
	float flutter = sin(TIME * (2.2 + 2.6 * ws) + dot(w, vec3(2.1, 1.3, 1.7)) + COLOR.g * 17.0);
	float gust = 0.5 + 0.5 * sin(TIME * (0.8 + ws) - dot(w.xz, vec2(0.31, 0.23)));
	VERTEX += NORMAL * flutter * gust * COLOR.b * (0.0015 + 0.007 * clamp(ws, 0.0, 1.4));
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	float wood = step(UV.x, WOOD_EDGE);
	ALPHA = clamp(t.a * (1.0 + max(textureQueryLod(albedo_tex, UV).y, 0.0) * mip_gain), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	float dry = smoothstep(1.05, 1.35, t.r / max(t.g, 0.001));   // withered leaves and rims stay brown
	vec3 leaf = t.rgb * leaf_value * mix(by_night, 1.0, g_leaf_green) * (0.82 + 0.36 * COLOR.g);
	leaf = mix(leaf_green(leaf, green_amount), leaf, dry);
	vec3 c = mix(leaf, t.rgb * wood_value, wood) * COLOR.r;
	float wet = clamp(g_wetness, 0.0, 1.0);
	ALBEDO = c * mix(1.0, 0.66, wet);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	ROUGHNESS = mix(mix(0.52, 0.88, max(wood, dry)), 0.30, wet * 0.8);
	SPECULAR = spec * mix(1.0, 0.4, wood) * COLOR.r;
}
