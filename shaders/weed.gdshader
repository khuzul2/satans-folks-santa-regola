shader_type spatial;
render_mode cull_disabled;
// Weeds of the vegetation field (P3-155, tools/forge/build_weeds.py) and its bushes (P3-157, tools/forge/build_bushes.py): dock, burdock, a balm and dry flower stalks, their leaves cut out of
// pictures of real ones. The pictures' light and dark come closer together, green leaves take the day's leaf green, withered ones and dry
// stalks keep their brown; a gentle sway from g_wind and light through the leaf. Applied by GrassField to the kit's low plants, so the
// vegetation recipe is untouched. Vertex colour: r the tone of the leaf, g its own number, b how far out it is.

global uniform vec3 g_wind;
global uniform float g_wetness;
#include "res://shaders/inc/leaf_green.gdshaderinc"
uniform float green_amount : hint_range(0.0, 1.0) = 1.0;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float value = 0.035;                                  // grey a leaf of middling brightness comes to (linear)
uniform float evening : hint_range(0.0, 1.0) = 0.75;          // how far pale and dark leaves are drawn together
uniform float dry_value : hint_range(0.0, 2.0) = 1.1;         // withered leaves and stalks beside the green ones
uniform float translucency : hint_range(0.0, 3.0) = 1.0;
uniform float mesh_height = 0.5;
uniform bool hangs = false;                                   // a bundle tied head down: its lower end sways, not what is high up
uniform bool planted = false;                                 // grown by hand in a garden: it stands in a mown field too
uniform bool round_shape = false;                             // bushes: the light goes by the shape of the whole, not by the side of a leaf one sees

varying vec3 v_leaf;
varying float v_sky;

#include "res://shaders/inc/autumn.gdshaderinc"
#include "res://shaders/inc/sky_share.gdshaderinc"

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ws = length(g_wind.xz);
	vec2 wdir = ws > 0.001 ? g_wind.xz / ws : vec2(1.0, 0.0);
	float k = hangs ? COLOR.b * 0.9 : clamp(VERTEX.y / max(mesh_height, 0.01), 0.0, 1.4);
	vec2 org = MODEL_MATRIX[3].xz;
	float travel = dot(org, wdir);
	float gust = 0.5 + 0.5 * sin(travel * 0.16 - TIME * (0.9 + 1.4 * ws));
	float flutter = sin(TIME * (3.0 + 3.0 * ws) + dot(org, vec2(1.7, 2.3)) + COLOR.g * 9.0);
	w.xz += wdir * (gust * 0.8 + 0.2 * flutter) * (0.012 + 0.08 * clamp(ws, 0.0, 1.4)) * k * k;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	v_leaf = COLOR.rgb;
	v_sky = sky_share(w, vec3(0.0, 1.0, 0.0));
	// LORE-5: a stubble field was mown: no weed stands in it
	if (!planted && au_field(MODEL_MATRIX[3].xz).x > 0.4) {
		VERTEX *= 0.0;
	}
}

void fragment() {
	if (round_shape && !FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec4 t = texture(leaf_tex, UV);
	ALPHA = clamp(t.a * (1.0 + max(textureQueryLod(leaf_tex, UV).y, 0.0) * 0.12), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	float grey = max(dot(t.rgb, vec3(0.299, 0.587, 0.114)), 0.001);
	float dry = smoothstep(0.95, 1.30, t.r / max(t.g, 0.001));
	vec3 c = t.rgb / grey * value * pow(grey / 0.10, 1.0 - evening);
	c = mix(leaf_green(c, green_amount), c * dry_value, dry);
	c *= 0.45 + 0.8 * v_leaf.r;
	c *= mix(0.45, 1.0, smoothstep(0.0, 0.45, v_leaf.b));     // the crown of the plant lies in its own shade
	c *= mix(1.0, 0.62, clamp(g_wetness, 0.0, 1.0));
	ALBEDO = c;
	ROUGHNESS = 0.7;
	SPECULAR = 0.25;
	AO = v_sky;
	AO_LIGHT_AFFECT = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float diff = max(ndl, 0.0) * 0.6 + 0.4 * abs(ndl);
	float through = pow(clamp(dot(LIGHT, -VIEW), 0.0, 1.0), 2.0) * translucency;
	DIFFUSE_LIGHT += (diff + through) * ATTENUATION * LIGHT_COLOR / PI;
}
