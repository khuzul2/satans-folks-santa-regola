shader_type sky;
render_mode use_debanding;
// The valley's sky: ProceduralSkyMaterial's two gradients as the engine draws them (no sun disc: the lights do not reach
// the sky), so that with nothing added the picture is that material's. On it: by day soft, heavy, pale clouds without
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
uniform float cloud_drift = 0.0;                                             // how far the clouds have moved, in noise cells
uniform float cloud_scale = 1.6;                                             // noise cells across the dome
uniform float cloud_depth = 0.3;                                             // brightness of a cloud over a gap, as a share
uniform float cloud_mean = 0.5;                                              // the pattern's mean, so the sky's stays as it was

float cloud_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float cloud_value(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cloud_hash(i), cloud_hash(i + vec2(1.0, 0.0)), f.x),
			mix(cloud_hash(i + vec2(0.0, 1.0)), cloud_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 0..1 over the dome: flat heaps that crowd together towards the horizon.
float cloud_pattern(vec3 dir) {
	vec2 p = dir.xz / (max(dir.y, 0.0) + 0.3) * cloud_scale + vec2(cloud_drift, cloud_drift * 0.4);
	float n = 0.0;
	float a = 0.54;
	for (int i = 0; i < 4; i++) {
		n += a * cloud_value(p);
		p = p * 2.13 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return smoothstep(0.32, 0.7, n);
}

void sky() {
	float y = clamp(EYEDIR.y, -1.0, 1.0);
	vec3 sky = mix(sky_top_color.rgb, sky_horizon_color.rgb, clamp(pow(1.0 - y, inv_sky_curve), 0.0, 1.0));
	if (cloud_weight > 0.0 && EYEDIR.y > 0.0) {
		// no blue under clouds: the gradient turns to its own grey, then brighter in a cloud and darker between
		vec3 grey = vec3(dot(sky, vec3(0.2126, 0.7152, 0.0722)));
		float shade = 1.0 + cloud_depth * (cloud_pattern(EYEDIR) - cloud_mean);
		sky = mix(sky, grey * shade, cloud_weight);
	}
	// Not in the reflections: the moonlit night puts no light on anything.
	if (!AT_CUBEMAP_PASS && moon_glow > 0.0) {
		float low = 1.0 - smoothstep(moon_glow_height.x, moon_glow_height.y, y);
		sky = mix(sky, max(sky, moon_glow_color.rgb), moon_glow * low);
	}
	vec3 ground = mix(ground_bottom_color.rgb, ground_horizon_color.rgb, clamp(pow(1.0 + y, inv_ground_curve), 0.0, 1.0));
	COLOR = mix(ground, sky, step(0.0, EYEDIR.y));
}
