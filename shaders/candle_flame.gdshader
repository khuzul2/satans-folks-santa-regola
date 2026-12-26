// MOOD-17: a candle's flame on a small upright card: a slim teardrop with a bright core, a dark wick at its foot and a thin
// blue base. Calm; its lean and height come from FlameMotion through the instance uniforms, so it agrees with its light.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 core_color : source_color = vec3(1.0, 0.86, 0.55);
uniform vec3 amber_color : source_color = vec3(0.85, 0.45, 0.10);
uniform vec3 edge_color : source_color = vec3(0.40, 0.12, 0.015);
uniform vec3 blue_color : source_color = vec3(0.10, 0.16, 0.34);
uniform float intensity : hint_range(0.0, 8.0) = 1.1;
uniform float card_height = 0.075;                  // the quad's height in metres: the flame grows upwards from its foot
instance uniform float flame_phase = 0.0;
instance uniform vec2 flame_lean = vec2(0.0);       // tip's sideways lean (x, z), share of the height
instance uniform float flame_stretch = 1.0;

void vertex() {
	VERTEX.y += (1.0 - UV.y) * (flame_stretch - 1.0) * card_height;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), MODEL_MATRIX[1],
			vec4(normalize(cross(right, MODEL_MATRIX[1].xyz)), 0.0), MODEL_MATRIX[3]);
	VERTEX.x += dot(vec3(flame_lean.x, 0.0, flame_lean.y), right) * card_height * (1.0 - UV.y) * (1.0 - UV.y);
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float y = 1.0 - UV.y;                           // 0 at the foot, 1 at the tip
	// teardrop: round below, drawn out to a point above
	float h = clamp((y - 0.10) / 0.88, 0.0, 1.0);
	float width = 1.55 * pow(h, 0.45) * (1.0 - h) + 0.02;
	float d = abs(x) / max(width * 0.92, 0.001);
	float shape = (1.0 - smoothstep(0.55, 1.0, d)) * step(0.10, y) * (1.0 - smoothstep(0.92, 1.0, y));
	float heat = clamp((1.0 - d) * (1.0 - abs(h - 0.34) * 1.3), 0.0, 1.0);
	vec3 col = mix(edge_color, amber_color, smoothstep(0.0, 0.4, heat));
	col = mix(col, core_color, smoothstep(0.45, 0.85, heat));
	float blue = (1.0 - smoothstep(0.10, 0.27, y)) * smoothstep(0.2, 0.7, d);
	col = mix(col, blue_color, blue);
	// the wick: a dark thread from the foot into the flame, bent a little as it burns
	float wick = (1.0 - smoothstep(0.07, 0.11, abs(x - 0.05 * sin(y * 9.0 + flame_phase * 6.0)))) * (1.0 - smoothstep(0.22, 0.27, y));
	ALBEDO = mix(col * intensity, vec3(0.004), wick);
	ALPHA = clamp(max(shape * 0.96, wick), 0.0, 1.0);
}
