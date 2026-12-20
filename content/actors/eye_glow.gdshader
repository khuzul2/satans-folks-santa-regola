shader_type spatial;
render_mode unshaded, cull_disabled;
// The glowing eyes of a forged shade or demon (surface "mat_*_eyes" of the body). One light per eye, switched by instance uniforms:
// eye_level 0 is dark (death, a blink), and a body without its head shows no eyes at all (severed_mask carries the head's bit).
uniform vec4 glow : source_color = vec4(1.0, 0.16, 0.08, 1.0);
uniform float energy = 2.0;
uniform int head_mask = 2;
instance uniform int severed_mask = 0;
instance uniform float eye_level = 1.0;

void fragment() {
	if (eye_level <= 0.0 || (severed_mask & head_mask) != 0) {
		discard;
	}
	ALBEDO = glow.rgb * energy * eye_level;
}
