// exact_cap (trial exact cuts): the face of a cut through a body: a ragged rim of skin and cloth, a thin line of pale fat,
// dark red muscle in bundles, a bone disc (limbs) or the spine, rib ends and the dark of the body cavity (trunk).
// Mesh contract: CUSTOM0 = rest position, NORMAL = normal of the cut, UV = place on the cut plane (m, from the loop's
// centre), UV2.x = distance to the loop's outline (m), UV2.y = loop radius (m). Dark, never bright; a lantern a metre off
// must not glint pale on it.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://shaders/inc/noise.gdshaderinc"
#include "res://shaders/inc/woodcut.gdshaderinc"

uniform vec3 muscle_color : source_color = vec3(0.19, 0.012, 0.030);
uniform vec3 septum_color : source_color = vec3(0.075, 0.003, 0.010);
uniform vec3 rim_color : source_color = vec3(0.14, 0.055, 0.050);
uniform vec3 fat_color : source_color = vec3(0.40, 0.31, 0.28);
uniform vec3 bone_color : source_color = vec3(0.50, 0.44, 0.38);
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
	vec2 cl = cells(at * 170.0 + warp * 3.5);
	float septa = 1.0 - smoothstep(0.02, 0.22, cl.y - cl.x);
	float grain = nz_fbm2(at * 320.0 + 3.0);
	float big = nz_fbm2(at * 28.0 + 9.0);

	// muscle: fine bundles inside a few larger compartments, never one even red
	vec2 comp = cells(at * 42.0 + warp * 2.5 + 11.0);
	float fascia = (1.0 - smoothstep(0.0, 0.09, comp.y - comp.x)) * smoothstep(0.3, 0.6, grain);
	vec3 col = muscle_color * (0.2 + 1.35 * big * big + 0.25 * big) * (0.7 + 0.6 * grain);
	col = mix(col, septum_color, septa * 0.6);
	col = mix(col, fat_color * 0.45, fascia * 0.45);
	float height = (1.0 - cl.x) * 0.0013 + big * 0.007 - fascia * 0.001;
	float rough = wet_roughness + 0.2 * septa;
	float spec = wet_specular * 0.2 + wet_specular * smoothstep(0.72, 0.9, grain);
	float bone_mask = 0.0;

	if (radius < trunk_radius_m) {
		// one bone, a little off centre, about 22% of the loop's radius
		vec2 bc = at - vec2(0.10, -0.06) * radius;
		float br = radius * 0.22 * (1.0 + (nz_value(bc * 230.0) - 0.5) * 0.55);
		float d = length(bc);
		float bone = 1.0 - smoothstep(br - aa, br + aa, d);
		float shadow = (1.0 - smoothstep(br, br * 1.6, d)) * (1.0 - bone);
		col *= 1.0 - 0.75 * shadow;
		float marrow = 1.0 - smoothstep(br * 0.46 - aa, br * 0.7 + aa, d + (grain - 0.5) * br * 0.6);
		col = mix(col, mix(bone_color * (0.45 + 0.75 * grain), marrow_color * (0.4 + 1.2 * grain), marrow), bone);
		height = mix(height, 0.0085 - marrow * 0.004, bone);
		bone_mask = bone * (1.0 - marrow);
	} else {
		// trunk: the cavity, coils in it, the spine at the back (rest space: the figure faces +z) and rib ends under the skin
		float inner = smoothstep(0.022, 0.040, edge + (big - 0.5) * 0.035);
		vec2 cc = cells(at * 31.0 + warp * 1.6);
		float dome = 1.0 - smoothstep(0.15, 0.85, cc.x);
		float crease = 1.0 - smoothstep(0.02, 0.3, cc.y - cc.x);
		vec3 gut = mix(vec3(0.13, 0.028, 0.038), vec3(0.20, 0.060, 0.065), grain * dome) * (0.35 + 0.65 * dome);
		gut = mix(gut, vec3(0.012, 0.001, 0.002), crease * 0.85);
		gut = mix(gut, vec3(0.025, 0.002, 0.004), smoothstep(0.45, 0.7, big));    // blood standing in the cavity
		col = mix(col, gut, inner);
		height = mix(height, dome * 0.010 - 0.012 + big * 0.003, inner);
		rough = mix(rough, 0.36, inner);
		spec *= 1.0 - 0.5 * inner;
		vec2 sp = v_rest.xz - vec2(0.0, -0.065);
		float d = length(sp * vec2(1.0, 1.15)) * (1.0 + (nz_value(at * 170.0) - 0.5) * 0.55);
		float vert = 1.0 - smoothstep(0.022 - aa, 0.022 + aa, d);
		float canal = 1.0 - smoothstep(0.005, 0.009, length(sp + vec2(0.0, 0.011)));
		col *= 1.0 - 0.7 * (1.0 - smoothstep(0.022, 0.040, d)) * (1.0 - vert);
		col = mix(col, mix(bone_color * (0.15 + 0.9 * grain * big + 0.3 * grain), marrow_color * 0.4, canal), vert);
		height = mix(height, 0.009 - canal * 0.006, vert);
		float ang = atan(at.y, at.x);
		float rn = nz_value(vec2(ang * 4.0, 3.0));
		float rib = smoothstep(0.55, 0.85, sin(ang * 11.0 + rn * 3.5)) * smoothstep(0.35, 0.55, nz_value(vec2(ang * 7.0, 9.0)))
				* smoothstep(0.011, 0.014 + rn * 0.002, edge) * (1.0 - smoothstep(0.018, 0.022 + rn * 0.006, edge)) * (1.0 - vert);
		col = mix(col, bone_color * (0.35 + 0.6 * grain), rib * 0.85);
		height = mix(height, 0.008, rib);
		bone_mask = max(vert * (1.0 - canal), rib);
	}
	rough = mix(rough, 0.55, bone_mask);
	spec = mix(spec, 0.02, bone_mask);

	// pale fat under the skin: a thin, broken, stained line
	float fat_w = 0.0014 + 0.0042 * nz_value(at * 150.0 + 4.0);
	float fat = (1.0 - smoothstep(0.0034 + fat_w - aa, 0.0034 + fat_w + aa, edge)) * smoothstep(0.25, 0.6, nz_value(at * 90.0 + 31.0));
	col = mix(col, fat_color * (0.45 + 0.75 * grain), fat);
	rough = mix(rough, 0.6, fat);
	spec = mix(spec, 0.02, fat);
	height = mix(height, 0.004 + nz_value(at * 300.0) * 0.002, fat);

	// blood lying over all of it: smears and clots, so that neither fat nor bone reads clean
	float smear = smoothstep(0.48, 0.72, nz_fbm2(at * 47.0 + 21.0) + (grain - 0.5) * 0.25);
	col = mix(col, col * vec3(0.4, 0.06, 0.1) + vec3(0.016, 0.0, 0.001), smear * 0.85);
	float pool = smoothstep(0.60, 0.74, nz_fbm2(at * 36.0 + 51.0)) * (1.0 - bone_mask);
	col = mix(col, vec3(0.010, 0.0004, 0.0012), pool * 0.8);
	rough = mix(rough, 0.32, max(pool, smear * 0.5));

	// the rim of skin and soaked cloth
	float rim = 1.0 - smoothstep(0.0034 - aa, 0.0034 + aa, edge);
	vec3 rim_c = mix(rim_color * (0.25 + 1.0 * grain), septum_color, smoothstep(0.35, 0.65, nz_value(at * 420.0)));
	col = mix(col, rim_c, rim);
	rough = mix(rough, 0.75, rim);
	spec = mix(spec, 0.02, rim);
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
	woodcut_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION, ALBEDO, ROUGHNESS, 0.0, wet_specular * 0.35,
			LIGHT_IS_DIRECTIONAL, v_hatch, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
