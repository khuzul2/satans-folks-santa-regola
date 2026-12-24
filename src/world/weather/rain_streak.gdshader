shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, vertex_lighting;
// A falling drop's streak (MOOD-6). The quad is laid along its fall and turned to the eye by the particle system. It is
// never drawn thinner than min_px (thinner ones broke into dots over dark roofs): far off it fades instead.
uniform vec4 tint : source_color = vec4(0.72, 0.79, 0.86, 0.5);
uniform float min_px = 1.4;
uniform float far_alpha : hint_range(0.0, 1.0) = 0.45;       // share of the opacity left at the far distance
uniform vec2 far_dist = vec2(5.0, 22.0);
uniform vec2 near_fade = vec2(1.5, 6.0);                     // no wide see-through drop in front of the eye; full from here

varying float v_alpha;

void vertex() {
	float depth = max(-(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z, 0.1);
	float pixel = 2.0 * depth / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);    // metres a pixel covers there
	float wider = max(min_px * pixel * 0.5 / max(abs(VERTEX.x), 0.00001), 1.0);
	VERTEX.x *= wider;
	v_alpha = mix(1.0, far_alpha, smoothstep(far_dist.x, far_dist.y, depth)) * pow(1.0 / wider, 0.25)
			* smoothstep(near_fade.x, near_fade.y, depth);
}

void fragment() {
	ALBEDO = tint.rgb;
	ROUGHNESS = 1.0;
	ALPHA = tint.a * v_alpha;
}
