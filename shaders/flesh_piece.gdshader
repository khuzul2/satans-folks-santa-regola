// A thrown piece of flesh (gore Extreme, FleshPieces): dark red muscle with pale streaks of fat and sinew, matt and wet, in
// the manner of exact_cap. COLOR.r says what a face is: 0 muscle, 1/3 skin, 2/3 bone, 1 hair.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/woodcut.gdshaderinc"

uniform vec3 muscle_color : source_color = vec3(0.17, 0.028, 0.040);
uniform vec3 fat_color : source_color = vec3(0.37, 0.28, 0.29);
uniform vec3 skin_color : source_color = vec3(0.33, 0.24, 0.23);
uniform vec3 bone_color : source_color = vec3(0.60, 0.55, 0.49);
uniform vec3 hair_color : source_color = vec3(0.045, 0.028, 0.018);

varying vec3 v_at;
varying float v_kind;
varying flat float v_own;

void vertex() {
	v_at = VERTEX;
	v_kind = COLOR.r * 3.0;
	v_own = float(INSTANCE_ID % 17);
}

void fragment() {
	int kind = int(v_kind + 0.5);
	vec3 p = v_at * 7.0 + vec3(v_own);
	float grain = nz_fbm2(p.xz * 2.3 + p.y);
	float big = nz_fbm2(p.xy * 0.8 + p.z * 0.6 + 5.0);
	// streaks: drawn out along the piece
	float line = nz_fbm2(vec2(p.x * 1.1 + grain * 1.6, (p.z + p.y * 0.7) * 3.4 + big * 2.0) + 11.0);
	float fat = smoothstep(0.6, 0.66, line) * (1.0 - smoothstep(0.69, 0.74, line)) * smoothstep(0.35, 0.55, big);
	// a gobbet of pale fat or sinew here and there
	fat = max(fat, smoothstep(0.66, 0.74, nz_fbm2(p.zy * 1.4 + 31.0)));
	vec3 col = muscle_color * (0.3 + 1.2 * big * big + 0.4 * grain);
	col = mix(col, fat_color * (0.45 + 0.7 * grain), fat * 0.85);
	float rough = mix(0.62, 0.75, fat);
	float spec = mix(0.04, 0.02, fat);
	if (kind == 1) {
		col = skin_color * (0.55 + 0.6 * grain);
		rough = 0.65;
		spec = 0.04;
	} else if (kind == 2) {
		col = bone_color * (0.55 + 0.55 * grain);
		rough = 0.55;
		spec = 0.05;
	} else if (kind == 3) {
		col = hair_color * (0.4 + 1.6 * nz_value(vec2(p.x * 2.0, p.z * 22.0)));
		rough = 0.8;
		spec = 0.02;
	}
	// blood lying over all of it
	float smear = smoothstep(0.52, 0.72, nz_fbm2(p.zx * 1.1 + 21.0) + (grain - 0.5) * 0.25);
	col = mix(col, col * vec3(0.4, 0.06, 0.1) + vec3(0.02, 0.0, 0.001), smear * 0.85);
	rough = mix(rough, 0.5, smear * 0.5);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	v_hatch = vec4(0.0);
}

void light() {
	// a lamp or a torch is taken paler: in its own colour the pale streaks were orange bands, as of striped glass
	vec3 lamp = LIGHT_IS_DIRECTIONAL ? LIGHT_COLOR : mix(LIGHT_COLOR, vec3(dot(LIGHT_COLOR, vec3(0.2126, 0.7152, 0.0722))), 0.75);
	woodcut_light(NORMAL, LIGHT, VIEW, lamp, ATTENUATION, ALBEDO, ROUGHNESS, 0.0, 0.01,
			LIGHT_IS_DIRECTIONAL, v_hatch, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
