// craft_glass: the greenish forest glass of the vial on the brewing bench (tools/forge/craft, shapes.vial): dark at its edges, full of seeds, smeared by
// fingers, with the line scratched round it at `line_y` that says how far it is to be filled. Its inner wall is drawn first (it comes first in the mesh).
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, shadows_disabled;

#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
#include "res://shaders/inc/noise.gdshaderinc"

uniform vec3 glass_color : source_color = vec3(0.20, 0.25, 0.185);
uniform vec3 dirt_color : source_color = vec3(0.34, 0.32, 0.27);
uniform float body : hint_range(0.0, 1.0) = 0.16;              // how much it darkens what is behind it, looked at squarely
uniform float line_y = 0.0563;
uniform float line_w = 0.00042;

varying vec3 v_at;

void vertex() {
	v_at = VERTEX;
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}

void fragment() {
	float a = atan(v_at.x, v_at.z);
	vec2 on = vec2(a * 0.0195, v_at.y);
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge = pow(1.0 - face, 2.2);
	float big = nz_fbm2(on * 70.0);
	float fine = nz_fbm2(on * 420.0);
	// seeds: small bubbles drawn long by the blowing
	vec2 g = on * vec2(420.0, 190.0);
	vec2 cell = floor(g);
	vec2 q = g - cell - 0.5 - 0.5 * (vec2(nz_hash21(cell), nz_hash21(cell + 7.0)) - 0.5);
	float r = 0.10 + 0.20 * nz_hash21(cell + 13.0);
	float seed = step(0.72, nz_hash21(cell + 3.0)) * smoothstep(r, r * 0.7, length(q)) * smoothstep(r * 0.35, r * 0.75, length(q));
	// dirt: lime at the foot, fingers on the belly, dust on the shoulder
	float up = normalize((vec4(NORMAL, 0.0) * VIEW_MATRIX).xyz).y;
	float smear = smoothstep(0.50, 0.72, big) * 0.20 + smoothstep(0.55, 0.75, nz_fbm2(vec2(on.x * 260.0, on.y * 90.0) + 4.0)) * 0.10;
	float dust = clamp(smoothstep(0.010, 0.0, v_at.y) * 0.45 + smoothstep(0.25, 0.9, up) * 0.35 * (0.4 + fine) + smear, 0.0, 0.8);
	// the line: scratched with a nail, going round, its ends crossing, now and then a slip
	float w = v_at.y - line_y - 0.00055 * (nz_value(vec2(a * 2.3 + 9.0, 1.0)) - 0.5) - 0.00016 * a;
	float cut = smoothstep(line_w, line_w * 0.35, abs(w)) * (0.65 + 0.5 * nz_value(vec2(a * 60.0, 3.0)));
	cut = max(cut, 0.7 * smoothstep(line_w * 0.8, line_w * 0.2, abs(w - 0.0009 * smoothstep(0.35, 1.2, a))) * step(0.35, a) * step(a, 1.15));
	cut = max(cut, 0.55 * smoothstep(0.00030, 0.0001, abs(on.x - 0.0052)) * smoothstep(0.0028, 0.0016, abs(w)));                                      // the short stroke across it
	cut *= FRONT_FACING ? 1.0 : 0.6;
	vec3 c = mix(glass_color * (0.55 + 0.5 * big), dirt_color, dust);
	c = mix(c, glass_color * 0.35, 0.5 * seed);
	c = mix(c, vec3(0.34, 0.34, 0.30), 0.80 * clamp(cut, 0.0, 1.0));
	ALBEDO = c;
	ALPHA = clamp(body + 0.72 * edge + 0.55 * dust + 0.35 * seed + 0.60 * cut, 0.0, 0.94);
	ROUGHNESS = mix(0.14 + 0.10 * fine, 0.75, clamp(dust * 1.3 + cut, 0.0, 1.0));
	SPECULAR = 0.5;
	// it was blown, not cast: its skin waves
	vec3 n = normalize(NORMAL);
	float e = 0.0006;
	float h0 = nz_fbm2(on * 95.0);
	vec3 along = normalize(cross(n, vec3(0.0, 1.0, 0.01)));
	n += along * (nz_fbm2((on + vec2(e, 0.0)) * 95.0) - h0) * 0.55 + cross(n, along) * (nz_fbm2((on + vec2(0.0, e)) * 95.0) - h0) * 0.55;
	NORMAL = normalize(n);
}
