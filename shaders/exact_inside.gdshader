// exact_inside (trial exact cuts): the dark inside of cloth and skin, seen into a cut. A next_pass of exact_skin on meshes
// that have really been sliced, and on nothing else: it draws the back faces only. No textures.
// The hiding rules are exact_skin's (severed_mask / keep_only, a cap only where its partner is gone): keep them the same.
shader_type spatial;
render_mode cull_front, depth_draw_opaque, specular_disabled, diffuse_lambert, skip_vertex_transform;

// same names and slots as in exact_skin, so both passes read the same values of the instance: the includes of exact_skin
// take slots 0 to 2 (blood_amount, blood_dry, vm_params), then these two (as content/actors/eye_glow says)
instance uniform int severed_mask : instance_index(3) = 0;
instance uniform int keep_only : instance_index(4) = 0;

instance uniform vec4 settle_plane : instance_index(10) = vec4(0.0, 1.0, 0.0, 0.0);   // the ground: unit normal, dot(normal, a point of it)
instance uniform vec4 settle_hip : instance_index(11) = vec4(0.0);                    // the hips; w: how far it has settled, 0..1
instance uniform vec4 settle_leg : instance_index(12) = vec4(0.0);                    // unit, hips to feet along the ground; w: untouched below this height
instance uniform vec4 settle_shape : instance_index(13) = vec4(0.24, -0.1, 0.2, 0.2); // cap height; ramp from, to (m past the hips); widening
#include "res://shaders/inc/skirt_settle.gdshaderinc"

uniform vec3 inside_color : source_color = vec3(0.045, 0.012, 0.012);
uniform float inside_depth_m = 0.02;

bool seg_hidden(int seg, int sev, int keep) {
	bool gone = ((sev >> seg) & 1) == 1;
	if (keep != 0 && ((keep >> seg) & 1) == 0) {
		gone = true;
	}
	return gone;
}

void vertex() {
	int sev = severed_mask;
	int keep = keep_only;
	int seg = clamp(int(floor(UV2.x * 16.0)), 0, 15);
	bool hide = seg_hidden(seg, sev, keep);
	if (UV2.y > 0.95 && !hide) {
		int partner = clamp(int(floor((UV2.y - 1.0) * 16.0)), 0, 15);
		hide = !seg_hidden(partner, sev, keep);
	}
	if (hide) {
		VERTEX = vec3(0.0);
	}
	if (settle_hip.w > 0.0 && !hide) {   // as exact_skin, so the inside stays behind the settled cloth
		vec3 t = TANGENT;
		vec3 b = BINORMAL;
		skirt_settle(MODEL_MATRIX, seg, VERTEX, NORMAL, t, b);
	}
	// Sheets of the forged bodies lie back to back: the back face is put a little deeper along the eye's ray, so that it
	// never fights a front one. Done here: a DEPTH write would cost early depth rejection.
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX *= 1.0 + inside_depth_m / max(length(VERTEX), 0.05);
	NORMAL = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
}

void fragment() {
	NORMAL = -NORMAL;   // lit from the side that is seen
	ALBEDO = inside_color;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;   // or the bright sky lies on it as a grey sheen at grazing angles
}
