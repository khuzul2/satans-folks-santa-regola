shader_type sky;
render_mode use_debanding;
// The valley's sky: ProceduralSkyMaterial's two gradients as the engine draws them (no sun disc: the lights do not reach
// the sky), so that with nothing added the picture is that material's. On it: by day a heavy, torn cloud cover without
// colour (LOOK-7), fainter at dawn and dusk; on a moonlit night a faint glow at the foot of the sky
// and the moon behind torn clouds (LOOK-6). SkyDome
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
global uniform vec4 g_sky_moon;                                              // xyz where the moon stands, w 0..1 how much of it is seen; a global, so that its path builds no new radiance
uniform sampler2D moon_tex : filter_linear_mipmap, repeat_disable;           // tools/forge/sky/moon.py: its face
uniform float moon_radius = 0.016;                                           // of the disc, radians
uniform float moon_disc = 90.0;                                              // its brightness: far over white, the night's grade holds pale things down
uniform vec4 moon_light_color : source_color = vec4(0.42, 0.47, 0.56, 1.0);
uniform float moon_halo = 0.6;                                               // brightness of the clouds it lights ...
uniform float moon_reach = 0.22;                                             // ... how far round it, radians ...
uniform float moon_torn = 2.6;                                               // ... and how hard their edges stand out
uniform float moon_thin_max = 7.0;                                           // even the widest gap counts as less thin than this
uniform float moon_cover = 0.55;                                             // the part of the cover the moon stands before at due south, whole turns ...
uniform float moon_follow = 0.75;                                            // ... and the share of its way the clouds go with it
uniform float cloud_weight = 0.0;                                            // 0..1: none at night
uniform float cloud_drift = 0.0;                                             // how far the clouds have turned round the valley, in whole turns
uniform float cloud_depth = 1.0;                                             // how strongly the clouds stand out: 1 as they were photographed
uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable;           // tools/forge/sky/clouds.py: once round the sky, from the zenith down to the horizon

const float CLOUD_MAX = 4.0;                                                 // the picture holds the square root of brightness / CLOUD_MAX

// How much brighter than the mean at its height the overcast is there: 1 on average, so that the light in the valley stays.
float cloud_shade(vec3 dir, float drift) {
	vec2 at = vec2(atan(dir.x, dir.z) / TAU + drift, 1.0 - asin(clamp(dir.y, 0.0, 1.0)) / (0.5 * PI));
	float c = textureLod(cloud_tex, vec2(at.x, clamp(at.y, 0.001, 0.999)), AT_CUBEMAP_PASS ? 3.0 : 0.0).r;
	return max(1.0 + cloud_depth * (c * c * CLOUD_MAX - 1.0), 0.1);
}

// The moon behind the clouds: they glow round it, bright where they are thin, and veil its disc where they are thick.
vec3 moon_seen(vec3 dir) {
	float away = acos(clamp(dot(dir, g_sky_moon.xyz), -1.0, 1.0));
	// The cover goes with the moon, a little slower than it, so that the moon crosses its torn part in the course of the night.
	float thin = cloud_shade(dir, moon_cover - moon_follow * atan(g_sky_moon.x, g_sky_moon.z) / TAU);
	thin /= 1.0 + thin / moon_thin_max;
	float lit = moon_halo * (exp(-away / moon_reach) + 1.6 * exp(-away / (0.22 * moon_reach))) * pow(thin, moon_torn);
	if (away < 2.0 * moon_radius) {
		vec3 side = normalize(cross(g_sky_moon.xyz, vec3(0.0, 1.0, 0.0)));
		vec2 at = vec2(dot(dir, side), dot(dir, cross(g_sky_moon.xyz, side))) / sin(moon_radius);
		float face = textureLod(moon_tex, at * 0.5 + 0.5, 1.0).r;
		lit += moon_disc * face * face * (1.0 - smoothstep(0.94, 1.0, length(at))) * mix(0.05, 1.0, smoothstep(0.45, 1.1, thin));
	}
	return moon_light_color.rgb * lit;
}

void sky() {
	float y = clamp(EYEDIR.y, -1.0, 1.0);
	vec3 sky = mix(sky_top_color.rgb, sky_horizon_color.rgb, clamp(pow(1.0 - y, inv_sky_curve), 0.0, 1.0));
	if (cloud_weight > 0.0 && EYEDIR.y > 0.0) {
		// no blue under clouds: the gradient turns to its own grey, then darker under a thick cloud and brighter where it is thin
		vec3 grey = vec3(dot(sky, vec3(0.2126, 0.7152, 0.0722)));
		sky = mix(sky, grey * cloud_shade(EYEDIR, cloud_drift), cloud_weight);
	}
	// Not in the reflections: the moonlit night puts no light on anything.
	if (!AT_CUBEMAP_PASS && moon_glow > 0.0) {
		float low = 1.0 - smoothstep(moon_glow_height.x, moon_glow_height.y, y);
		sky = mix(sky, max(sky, moon_glow_color.rgb), moon_glow * low);
	}
	if (!AT_CUBEMAP_PASS && g_sky_moon.w > 0.0 && EYEDIR.y > 0.0) {
		sky += moon_seen(EYEDIR) * g_sky_moon.w;
	}
	vec3 ground = mix(ground_bottom_color.rgb, ground_horizon_color.rgb, clamp(pow(1.0 + y, inv_ground_curve), 0.0, 1.0));
	COLOR = mix(ground, sky, step(0.0, EYEDIR.y));
}
