shader_type spatial;
render_mode cull_back, shadows_disabled;
// Lit windows and the forge mouth (M1-10). A pane is dark glass by day and glows after dusk. The hour is not read
// here: NightLights (src/world/night_lights.gd, curve content/world/night_lights.tres) sets `night_level` on the
// place's Glow mesh, so each building lights up at its own moment. always_on = 1 keeps it burning (forge fire).

instance uniform float night_level : hint_range(0.0, 1.0) = 0.0;

uniform vec3 glow_color : source_color = vec3(1.0, 0.6, 0.24);
uniform float glow_energy = 2.6;
uniform float always_on = 0.0;
uniform float flicker = 0.12;

void fragment() {
	float on = max(night_level, always_on);
	float wob = 1.0 + flicker * (sin(TIME * 6.3 + UV.x * 9.0) * 0.5 + sin(TIME * 11.1 + UV.y * 7.0) * 0.5);
	float edge = smoothstep(0.0, 0.18, min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y)));
	vec3 dark = vec3(0.025, 0.035, 0.045);
	ALBEDO = mix(dark, glow_color * 0.25, on);
	ROUGHNESS = mix(0.08, 0.8, on);
	EMISSION = glow_color * glow_energy * on * wob * mix(0.55, 1.0, edge);
}
