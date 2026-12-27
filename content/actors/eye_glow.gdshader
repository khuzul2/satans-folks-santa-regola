shader_type spatial;
render_mode unshaded, cull_disabled;
// The glowing eyes of a forged shade or demon (surface "mat_*_eyes" of the body). One light per eye, switched by instance uniforms:
// eye_level 0 is dark (death, a blink), and a body without its head shows no eyes at all (severed_mask carries the head's bit).
uniform vec4 glow : source_color = vec4(1.0, 0.16, 0.08, 1.0);
uniform float energy = 2.0;
uniform int head_mask = 2;
// P3-Q: the body's other surface (master_skin) exports severed_mask at instance index 3 (blood_amount, blood_dry, vm_params come first); a mesh whose
// surfaces export one name at two indices warns once per spawn and shows only the first. eye_level takes the last slot, above master_skin's fourteen.
instance uniform int severed_mask : instance_index(3) = 0;
instance uniform float eye_level : instance_index(15) = 1.0;

void fragment() {
	if (eye_level <= 0.0 || (severed_mask & head_mask) != 0) {
		discard;
	}
	ALBEDO = glow.rgb * energy * eye_level * COLOR.rgb;     // the surface may be painted: iris bright, pupil dark (tools/forge/people/lit_eyes.py)
}
