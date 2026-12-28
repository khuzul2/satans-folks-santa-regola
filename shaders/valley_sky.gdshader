shader_type sky;
render_mode use_debanding;
// The valley's sky: ProceduralSkyMaterial's two gradients as the engine draws them (no sun disc: the lights do not reach
// the sky), so that with nothing added the picture is that material's. On it: by day a heavy, torn cloud cover without
// colour (LOOK-7), fainter at dawn and dusk; on a moonlit night a faint glow at the foot of the sky (LOOK-6). SkyDome
// (src/render/sky_dome.gd) copies the values from controller.sky_material. No TIME here: the clouds drift with the
// clock's hour, and the reflection radiance is built again only when a value changes.

uniform vec4 sky_top_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);        // sky energy included
uniform vec4 sky_horizon_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);    // sky energy included
uniform float inv_sky_curve = 4.0;
uniform vec4 ground_bottom_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 ground_horizon_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float inv_ground_curve = 30.0;
uniform float moon_glow = 0.0;                                               // 0..1
uniform vec4 moon_glow_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec2 moon_glow_height = vec2(0.2, 0.95);                             // y of the view: full below, none above
uniform float cloud_weight = 0.0;                                            // 0..1: none at night
uniform float cloud_drift = 0.0;                                             // how far the clouds have turned round the valley, in whole turns
uniform float cloud_depth = 1.0;                                             // how strongly the clouds stand out: 1 as they were photographed
uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable;           // tools/forge/sky/clouds.py: once round the sky, from the zenith down to the horizon

const float CLOUD_MAX = 4.0;                                                 // the picture holds the square root of brightness / CLOUD_MAX

// How much brighter than the mean at its height the overcast is there: 1 on average, so that the light in the valley stays.
float cloud_shade(vec3 dir) {
	vec2 at = vec2(atan(dir.x, dir.z) / TAU + cloud_drift, 1.0 - asin(clamp(dir.y, 0.0, 1.0)) / (0.5 * PI));
	float c = textureLod(cloud_tex, vec2(at.x, clamp(at.y, 0.001, 0.999)), AT_CUBEMAP_PASS ? 3.0 : 0.0).r;
	return max(1.0 + cloud_depth * (c * c * CLOUD_MAX - 1.0), 0.1);
}

void sky() {
	float y = clamp(EYEDIR.y, -1.0, 1.0);
	vec3 sky = mix(sky_top_color.rgb, sky_horizon_color.rgb, clamp(pow(1.0 - y, inv_sky_curve), 0.0, 1.0));
	if (cloud_weight > 0.0 && EYEDIR.y > 0.0) {
		// no blue under clouds: the gradient turns to its own grey, then darker under a thick cloud and brighter where it is thin
		vec3 grey = vec3(dot(sky, vec3(0.2126, 0.7152, 0.0722)));
		sky = mix(sky, grey * cloud_shade(EYEDIR), cloud_weight);
	}
	// Not in the reflections: the moonlit night puts no light on anything.
	if (!AT_CUBEMAP_PASS && moon_glow > 0.0) {
		float low = 1.0 - smoothstep(moon_glow_height.x, moon_glow_height.y, y);
		sky = mix(sky, max(sky, moon_glow_color.rgb), moon_glow * low);
	}
	vec3 ground = mix(ground_bottom_color.rgb, ground_horizon_color.rgb, clamp(pow(1.0 + y, inv_ground_curve), 0.0, 1.0));
	COLOR = mix(ground, sky, step(0.0, EYEDIR.y));
}
