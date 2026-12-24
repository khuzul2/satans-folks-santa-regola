shader_type sky;
render_mode use_debanding;
// The valley's sky: ProceduralSkyMaterial's two gradients as the engine draws them (no sun disc: the lights do not reach
// the sky), so that with nothing added the picture is that material's. On it, on a moonlit night only, a faint glow at the
// foot of the sky (LOOK-6). SkyDome (src/render/sky_dome.gd) copies the values from controller.sky_material. No TIME here:
// the reflection radiance is built again only when a value changes.

uniform vec4 sky_top_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);        // sky energy included
uniform vec4 sky_horizon_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);    // sky energy included
uniform float inv_sky_curve = 4.0;
uniform vec4 ground_bottom_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 ground_horizon_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float inv_ground_curve = 30.0;
uniform float moon_glow = 0.0;                                               // 0..1
uniform vec4 moon_glow_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec2 moon_glow_height = vec2(0.2, 0.95);                             // y of the view: full below, none above

void sky() {
	float y = clamp(EYEDIR.y, -1.0, 1.0);
	vec3 sky = mix(sky_top_color.rgb, sky_horizon_color.rgb, clamp(pow(1.0 - y, inv_sky_curve), 0.0, 1.0));
	// Not in the reflections: the moonlit night puts no light on anything.
	if (!AT_CUBEMAP_PASS && moon_glow > 0.0) {
		float low = 1.0 - smoothstep(moon_glow_height.x, moon_glow_height.y, y);
		sky = mix(sky, max(sky, moon_glow_color.rgb), moon_glow * low);
	}
	vec3 ground = mix(ground_bottom_color.rgb, ground_horizon_color.rgb, clamp(pow(1.0 + y, inv_ground_curve), 0.0, 1.0));
	COLOR = mix(ground, sky, step(0.0, EYEDIR.y));
}
