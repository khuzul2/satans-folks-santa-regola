// craft_soil: wet earth on the player's hands after digging (src/craft/craft_hands.gd): an overlay on the arms' own mesh, thick on the fingertips and in the
// creases, thin on the palm, none on the wrist. Where the hands are it is told each frame: a wrist and, from it, the way to the fingers. The pattern sticks
// to the skin (UV).
shader_type spatial;
render_mode blend_mix, depth_draw_never;

#include "res://shaders/inc/noise.gdshaderinc"

uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 wrist_r = vec3(0.0);
uniform vec3 fingers_r = vec3(0.0, 0.0, -1.0);                 // unit
uniform vec3 wrist_l = vec3(0.0);
uniform vec3 fingers_l = vec3(0.0, 0.0, -1.0);
uniform float hand_m = 0.17;                                   // from the wrist to the tips
uniform float uv_scale = 150.0;
uniform vec3 mud : source_color = vec3(0.175, 0.135, 0.100);
uniform vec3 wet_mud : source_color = vec3(0.095, 0.072, 0.054);

// 0 at the wrist .. 1 at the tips of the hand with this wrist; negative on the arm.
float along(vec3 at, vec3 wrist, vec3 fingers) {
	vec3 d = at - wrist;
	return length(d) / hand_m * step(0.0, dot(d, fingers)) - 1.0 + step(0.0, dot(d, fingers));
}

void fragment() {
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = distance(at, wrist_r) < distance(at, wrist_l) ? along(at, wrist_r, fingers_r) : along(at, wrist_l, fingers_l);
	vec2 p = UV * uv_scale;
	float coarse = nz_fbm2(p * 0.30);
	float fine = nz_fbm2(p * 1.7 + 5.0);
	float much = amount * smoothstep(0.22, 0.95, t);
	float cover = smoothstep(0.92 - 0.95 * much, 1.10 - 0.75 * much, 0.62 * coarse + 0.38 * fine + 0.12 * much);
	float film = 0.45 * much * (0.5 + 0.5 * coarse);                          // rubbed in, between the clods
	ALPHA = clamp(max(cover * 0.94, film), 0.0, 0.96);
	if (ALPHA < 0.01) {
		discard;
	}
	ALBEDO = mix(wet_mud, mud, fine) * (0.7 + 0.6 * coarse);
	ROUGHNESS = mix(0.72, 0.95, fine);
	SPECULAR = 0.2;
	float e = 0.35;
	float hx = nz_fbm2((p + vec2(e, 0.0)) * 1.7 + 5.0) - fine;
	float hy = nz_fbm2((p + vec2(0.0, e)) * 1.7 + 5.0) - fine;
	NORMAL = normalize(NORMAL - 0.55 * cover * (TANGENT * hx + BINORMAL * hy));
}
