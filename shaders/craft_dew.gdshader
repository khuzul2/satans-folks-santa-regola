// craft_dew: beads of dew on the teeth of the dew herb's leaves (tools/forge/craft/herbs.py): clear, the sky upside down in them, a glint of any lamp.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, shadows_disabled;

global uniform vec3 g_wind;
uniform vec3 water_color : source_color = vec3(0.16, 0.17, 0.16);

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;               // it moves with its leaf (craft_plant)
	float ws = length(g_wind.xz);
	vec2 wdir = ws > 0.001 ? g_wind.xz / ws : vec2(1.0, 0.0);
	vec2 org = MODEL_MATRIX[3].xz;
	float gust = 0.5 + 0.5 * sin(dot(org, wdir) * 0.16 - TIME * (0.9 + 1.4 * ws));
	float flutter = sin(TIME * (3.0 + 3.0 * ws) + dot(org, vec2(1.7, 2.3)) + COLOR.g * 9.0);
	w.xz += wdir * (gust * 0.8 + 0.2 * flutter) * (0.012 + 0.08 * clamp(ws, 0.0, 1.4)) * COLOR.a;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	float edge = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 2.5);
	vec3 n = (INV_VIEW_MATRIX * vec4(normalize(NORMAL), 0.0)).xyz;
	ALBEDO = water_color * mix(0.35, 1.6, smoothstep(0.3, -0.7, n.y));
	ALPHA = clamp(0.30 + 0.60 * edge, 0.0, 0.92) * (1.0 - smoothstep(2.5, 6.0, length(VERTEX)));
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
}
