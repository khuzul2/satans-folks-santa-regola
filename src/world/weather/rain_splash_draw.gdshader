shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
// A thin expanding ring lying on the ground; COLOR.a (from the particle shader) fades it out.
uniform vec4 tint : source_color = vec4(0.8, 0.86, 0.92, 0.5);

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float ring = smoothstep(0.55, 0.8, d) * (1.0 - smoothstep(0.85, 1.0, d));
	ALBEDO = tint.rgb;
	ALPHA = ring * tint.a * COLOR.a;
}
