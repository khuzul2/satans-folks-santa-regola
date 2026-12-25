// LOOK-9, "one pale thing" (art-direction.md 2.2): at night, beyond lantern light, one part of certain enemies catches the faint light of the
// sky: a hand, a shoulder, a pair of horns. A material_overlay on the body (src/render/pale_detail.gd); the skin materials are not touched.
// It is light on the body, not emission: shaped by the normal against the sky and moon, under the fog like the body, below the veil of
// Red Eyes in the Night (render_priority), and `level` is 0 by day and in lamp light (the overlay is then taken off, so nothing is drawn).
// The part is the body segments in `segments` (UV2.x, the mesh contract at the top of master_skin.gdshader), and, where a segment is
// too large, only what lies inside (or outside) a sphere in the space of one bone.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform float level = 0.0;                          // 0..1: strength x night x out of lamp light
uniform vec3 pale_color : source_color = vec3(0.3, 0.33, 0.36);
uniform vec3 sky_dir = vec3(0.0, 1.0, 0.0);         // world, toward the light
uniform float form_floor : hint_range(0.0, 1.0) = 0.25;   // share left on the side turned away from it
uniform vec3 dark_color : source_color = vec3(0.04, 0.045, 0.055);
uniform float body_dim : hint_range(0.0, 1.0) = 0.0;      // the rest of the body goes this far toward dark_color (bodies forged too light)
uniform int segments = 0;                           // bit n = segment n
uniform bool use_sphere = false;
uniform bool outside = false;                       // only what lies outside the sphere (horns on a head)
uniform mat4 bone_inv = mat4(1.0);                  // mesh space -> the anchor bone's space
uniform vec3 sphere_centre = vec3(0.0);             // in bone space
uniform float sphere_radius = 0.2;
uniform float softness : hint_range(0.01, 0.9) = 0.3;

// the same names in the same slots as master_skin (blood_amount 0, blood_dry 1, vm_params 2), so a cut hides this with the body
instance uniform int severed_mask : instance_index(3) = 0;
instance uniform int keep_only : instance_index(4) = 0;

varying float v_part;
varying vec3 v_local;
varying vec3 v_world_n;

void vertex() {
	int seg = clamp(int(floor(UV2.x * 16.0)), 0, 15);
	bool cap = UV2.y > 0.95;
	// the cut face of an exact cut (MeshSlicer.build marks it by COLOR.a): its UV2 is not a segment
	bool exact_cap = COLOR.a > 0.1 && COLOR.a < 0.4;
	bool gone = ((severed_mask >> seg) & 1) == 1 || (keep_only != 0 && ((keep_only >> seg) & 1) == 0);
	v_part = (!cap && !exact_cap && ((segments >> seg) & 1) == 1) ? 1.0 : 0.0;
	v_local = (bone_inv * vec4(VERTEX, 1.0)).xyz;
	v_world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	if (!exact_cap && (gone || cap)) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	float mask = smoothstep(0.5, 1.0, v_part);
	if (use_sphere) {
		float d = length(v_local - sphere_centre);
		mask *= outside ? smoothstep(sphere_radius, sphere_radius * (1.0 + softness), d)
				: 1.0 - smoothstep(sphere_radius * (1.0 - softness), sphere_radius, d);
	}
	float cover = mix(body_dim, 0.9, mask) * level;    // a tenth of the skin stays on the part: its wet shine and blood
	if (cover <= 0.002) {
		discard;
	}
	float facing = smoothstep(-0.4, 0.9, dot(normalize(v_world_n), sky_dir));
	ALBEDO = mix(dark_color, mix(dark_color, pale_color, mix(form_floor, 1.0, facing)), mask);
	ALPHA = cover;
}
