// craft_coat: what the hand spreads on a blade or an arrow (src/craft/use_gesture.gd): an overlay on the weapon's own meshes, between `from_m` and `to_m`
// along `axis` from `fist` (world). `wet` 0 a paste that lies in smears, 1 a liquid that runs in drops and threads.
shader_type spatial;
render_mode blend_mix, depth_draw_never;

#include "res://shaders/inc/noise.gdshaderinc"

uniform vec3 fist = vec3(0.0);
uniform vec3 axis = vec3(0.0, 1.0, 0.0);                       // unit
uniform vec3 across = vec3(1.0, 0.0, 0.0);                     // unit
uniform float radius = 1.0;                                    // no farther than this from the axis
uniform float from_m = 0.1;
uniform float to_m = 0.1;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform vec3 tint : source_color = vec3(0.6, 0.58, 0.5);

void fragment() {
	vec3 d = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - fist;
	float s = dot(d, axis);
	float q = dot(d, across);
	if (length(d - axis * s) > radius) {
		discard;
	}
	float ragged = 0.022 * (nz_fbm2(vec2(q * 420.0, 3.0)) - 0.5);
	float there = smoothstep(from_m - 0.012, from_m + 0.010, s + ragged) * (1.0 - smoothstep(to_m - 0.012, to_m + 0.006, s + ragged));
	if (there < 0.01 || strength < 0.01) {
		discard;
	}
	float smear = nz_fbm2(vec2(s * 36.0, q * 520.0));                  // drawn out along the blade
	float lump = nz_fbm2(vec2(s * 210.0, q * 260.0) + 9.0);
	float paste = 0.40 + 0.60 * smoothstep(0.30, 0.68, 0.6 * smear + 0.4 * lump);
	float drops = smoothstep(0.50, 0.66, 0.35 * smear + 0.65 * lump);
	ALPHA = there * strength * mix(paste * 0.80, 0.30 + 0.62 * drops, wet);
	ALBEDO = tint * (0.75 + 0.5 * lump);
	ROUGHNESS = mix(0.52, 0.10, wet);
	SPECULAR = mix(0.35, 0.6, wet);
	float hx = nz_fbm2(vec2(s * 36.0 + 0.2, q * 520.0)) - smear;
	float hy = nz_fbm2(vec2(s * 36.0, q * 520.0 + 0.4)) - smear;
	vec3 n = mat3(VIEW_MATRIX) * (axis * hx + across * hy);
	NORMAL = normalize(NORMAL - 0.8 * n);
}
