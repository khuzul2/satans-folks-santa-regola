shader_type spatial;
render_mode cull_back, shadows_disabled;

// The amber glass of an iron lantern in a baked place, as the inn's and the gate's (tools/world/build_inn.gd, _lantern_material): smoked glass
// by day, by night a flame's spot low in the middle of each pane, never white. NightLights gives the level, on slot 5 as in glow.gdshader.
instance uniform float night_level : hint_range(0.0, 1.0), instance_index(5) = 0.0;

uniform vec3 glow_color : source_color = vec3(1.0, 0.46, 0.14);
uniform float glow_energy = 2.4;    // a post's lantern asks for less: one stands close under it
uniform vec3 spot_mid : source_color = vec3(0.72, 0.68, 0.62);
uniform vec3 spot_rim : source_color = vec3(0.3, 0.25, 0.2);

// MOOD-17: the lamps burning near the eye, written by LivingFlames every frame: where each stands (xyz) and how strongly it
// burns now (w, 1 = steady). A pane moves with the lamp within a metre of it; every other lantern holds still.
const int FLAMES = 32;
uniform vec4 flames[FLAMES];
uniform int flame_count = 0;
varying vec3 pane_at;

void vertex() {
	pane_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float away = clamp(distance(UV, vec2(0.5, 0.68)) / 0.63, 0.0, 1.0);
	vec3 spot = away < 0.4 ? mix(vec3(1.0), spot_mid, away / 0.4) : mix(spot_mid, spot_rim, (away - 0.4) / 0.6);
	ALBEDO = vec3(0.0100, 0.0072, 0.0048);
	ROUGHNESS = 0.65;
	float flame = 1.0;
	for (int i = 0; i < flame_count; i++) {
		if (distance(pane_at, flames[i].xyz) < 1.0) {
			flame = flames[i].w;
			break;
		}
	}
	EMISSION = glow_color * spot * glow_energy * night_level * flame;
}
