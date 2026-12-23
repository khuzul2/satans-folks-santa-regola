// exact_cap (trial exact cuts): the face of a cut through a body: a ragged rim of skin and cloth, a thin line of pale fat,
// dark red muscle in bundles, a bone disc (limbs) or the spine, rib ends and the dark of the body cavity (trunk).
// Mesh contract: CUSTOM0 = rest position, NORMAL = normal of the cut, UV = place on the cut plane (m, from the loop's
// centre), UV2.x = distance to the loop's outline (m), UV2.y = loop radius (m). Dark, never bright; a lantern a metre off
// must not glint pale on it.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/woodcut.gdshaderinc"

uniform vec3 muscle_color : source_color = vec3(0.30, 0.020, 0.040);
uniform vec3 septum_color : source_color = vec3(0.12, 0.006, 0.014);
uniform vec3 rim_color : source_color = vec3(0.20, 0.09, 0.075);
uniform vec3 fat_color : source_color = vec3(0.56, 0.45, 0.40);
uniform vec3 bone_color : source_color = vec3(0.64, 0.58, 0.50);
uniform vec3 marrow_color : source_color = vec3(0.17, 0.035, 0.035);
uniform float trunk_radius_m = 0.095;   // a loop wider than this is a cut through the trunk
uniform float wet_roughness : hint_range(0.0, 1.0) = 0.42;
uniform float wet_specular : hint_range(0.0, 1.0) = 0.10;
uniform bool reduced_gore = false;      // a flat dark face

varying vec3 v_rest;

void vertex() {
	v_rest = CUSTOM0.xyz;
}

// distance to the nearest and second nearest of jittered points: muscle bundles seen end on
vec2 cells(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(nz_hash21(i + g), nz_hash21(i + g + 17.3));
			float d = length(g + o - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec2(d1, d2);
}

void fragment() {
	vec2 at = UV;
	float radius = max(UV2.y, 0.005);
	float edge = UV2.x + (nz_value(at * 260.0) - 0.5) * 0.004 + (nz_value(at * 700.0) - 0.5) * 0.0015;
	float aa = max(length(dFdx(at)), length(dFdy(at))) * 0.75 + 0.00005;
	float warp = nz_fbm2(at * 55.0) - 0.5;
	vec2 cl = cells(at * vec2(95.0, 95.0) + warp * 2.0);
	float septa = 1.0 - smoothstep(0.02, 0.22, cl.y - cl.x);
	float grain = nz_fbm2(at * 320.0 + 3.0);
	float big = nz_fbm2(at * 28.0 + 9.0);

	// muscle
	vec3 col = muscle_color * (0.45 + 0.95 * big) * (0.75 + 0.5 * grain);
	col = mix(col, septum_color, septa * 0.85);
	float height = (1.0 - cl.x) * 0.0035 + big * 0.005;
	float rough = wet_roughness + 0.2 * septa;
	float spec = wet_specular * (0.4 + 0.6 * grain);
	float pool = smoothstep(0.55, 0.75, nz_fbm2(at * 40.0 + 21.0));
	col = mix(col, vec3(0.012, 0.0006, 0.0015), pool * 0.8);
	rough = mix(rough, 0.3, pool);

	if (radius < trunk_radius_m) {
		// one bone, a little off centre, about 22% of the loop's radius
		vec2 bc = at - vec2(0.10, -0.06) * radius;
		float br = radius * 0.22 * (1.0 + (nz_value(bc * 240.0) - 0.5) * 0.25);
		float d = length(bc);
		float bone = 1.0 - smoothstep(br - aa, br + aa, d);
		float shadow = (1.0 - smoothstep(br, br * 1.45, d)) * (1.0 - bone);
		col *= 1.0 - 0.7 * shadow;
		float marrow = 1.0 - smoothstep(br * 0.5 - aa, br * 0.62 + aa, d);
		vec3 bc_col = mix(bone_color * (0.7 + 0.5 * grain), marrow_color * (0.5 + grain), marrow);
		bc_col = mix(bc_col, muscle_color * 0.9, smoothstep(0.55, 0.8, nz_fbm2(at * 110.0 + 5.0)) * 0.6);
		col = mix(col, bc_col, bone);
		height = mix(height, 0.0075 - marrow * 0.003, bone);
		rough = mix(rough, 0.55, bone);
		spec = mix(spec, 0.04, bone);
	} else {
		// trunk: the cavity, coils in it, the spine at the back (rest space: the figure faces +z) and rib ends under the skin
		float cav = 1.0 - smoothstep(0.022, 0.036, edge - (big - 0.5) * 0.03 - 0.012);
		float inner = 1.0 - cav;
		float coil = cells(at * 34.0 + warp * 3.0).x;
		vec3 gut = mix(vec3(0.20, 0.035, 0.05), vec3(0.02, 0.001, 0.003), smoothstep(0.25, 0.75, coil)) * (0.55 + 0.8 * grain);
		col = mix(col, gut, inner);
		height = mix(height, (1.0 - coil) * 0.012 - 0.012, inner);
		rough = mix(rough, 0.34, inner);
		vec2 sp = v_rest.xz - vec2(0.0, -0.065);
		sp.x += v_rest.y * 0.0;
		float d = length(sp) * (1.0 + (nz_value(at * 200.0) - 0.5) * 0.3);
		float vert = 1.0 - smoothstep(0.026 - aa, 0.026 + aa, d);
		float canal = 1.0 - smoothstep(0.007, 0.010, length(sp + vec2(0.0, 0.012)));
		col *= 1.0 - 0.65 * (1.0 - smoothstep(0.026, 0.042, d)) * (1.0 - vert);
		col = mix(col, mix(bone_color * (0.6 + 0.55 * grain), marrow_color * 0.5, canal), vert);
		height = mix(height, 0.009 - canal * 0.006, vert);
		rough = mix(rough, 0.55, vert);
		spec = mix(spec, 0.04, max(vert, inner * 0.3));
		float ang = atan(at.y, at.x);
		float rib = smoothstep(0.62, 0.8, sin(ang * 13.0 + nz_value(vec2(ang * 3.0, 1.0)) * 2.0))
				* smoothstep(0.012, 0.015, edge) * (1.0 - smoothstep(0.020, 0.025, edge)) * (1.0 - vert);
		col = mix(col, bone_color * (0.55 + 0.6 * grain), rib * 0.9);
		height = mix(height, 0.008, rib);
	}

	// pale fat, then the rim of skin and soaked cloth
	float fat_w = 0.0036 + 0.0045 * nz_value(at * 150.0 + 4.0);
	float fat = (1.0 - smoothstep(0.0035 + fat_w - aa, 0.0035 + fat_w + aa, edge)) * smoothstep(0.18, 0.42, nz_value(at * 90.0 + 31.0) + 0.1);
	col = mix(col, fat_color * (0.65 + 0.55 * grain), fat);
	rough = mix(rough, 0.6, fat);
	spec = mix(spec, 0.04, fat);
	height = mix(height, 0.004 + nz_value(at * 300.0) * 0.002, fat);
	float rim = 1.0 - smoothstep(0.0036 - aa, 0.0036 + aa, edge);
	vec3 rim_c = mix(rim_color * (0.35 + 0.9 * grain), septum_color, smoothstep(0.35, 0.7, nz_value(at * 420.0)));
	col = mix(col, rim_c, rim);
	rough = mix(rough, 0.7, rim);
	height = mix(height, 0.005, rim);

	if (reduced_gore) {
		col = vec3(0.03, 0.008, 0.008);
		rough = 0.85;
		spec = 0.03;
		height = 0.0;
	}

	// bumps from the height field (Mikkelsen surface gradient)
	vec3 dv1 = dFdx(VERTEX);
	vec3 dv2 = dFdy(VERTEX);
	vec3 r1 = cross(dv2, NORMAL);
	vec3 r2 = cross(NORMAL, dv1);
	float det = dot(dv1, r1);
	vec3 sg = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(abs(det) * NORMAL - sg);

	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	v_hatch = vec4(0.0);
}

void light() {
	woodcut_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION, ALBEDO, ROUGHNESS, 0.0, wet_specular * 0.6,
			LIGHT_IS_DIRECTIONAL, v_hatch, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
