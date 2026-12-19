shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// The far mountain ring (PM1-R2-T). Vertex colour carries masks baked by content_src/world/height_base.py:
// R forest, G snow, B steep rock. The shader breaks the mask edges with noise (ragged conifer treeline,
// snow in patches that follow the slope), adds rock strata and scree, and roughens the normal. Dark and
// desaturated on purpose: the engine fog does the rest (art-direction.md, far = grey-green, low contrast).

uniform vec3 forest_dark : source_color = vec3(0.0040, 0.0070, 0.0040);
uniform vec3 forest_light : source_color = vec3(0.0100, 0.0130, 0.0070);
uniform vec3 scree_col : source_color = vec3(0.026, 0.025, 0.023);
uniform vec3 rock_col : source_color = vec3(0.040, 0.038, 0.037);
uniform vec3 snow_col : source_color = vec3(0.42, 0.45, 0.50);
uniform float normal_roughen = 0.55;

varying vec3 wpos;
varying vec3 vmask;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm2(vec2 p) {
	return 0.6 * vnoise(p) + 0.3 * vnoise(p * 2.13 + 7.1) + 0.1 * vnoise(p * 4.7 + 3.3);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vmask = COLOR.rgb;
}

void fragment() {
	vec2 p = wpos.xz;
	float n_big = fbm2(p * 0.004);
	float n_mid = fbm2(p * 0.021 + 11.0);
	float n_fine = vnoise(p * 0.11 + wpos.y * 0.05);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Ragged conifer treeline: the mask edge is torn by noise and by a saw of tree tops along the contour.
	float tops = abs(fract(p.x * 0.045 + p.y * 0.031 + n_mid * 2.0) * 2.0 - 1.0);
	float edge = vmask.r + (n_mid - 0.5) * 0.55 + (tops - 0.5) * 0.22 + (n_fine - 0.5) * 0.18;
	float forest = smoothstep(0.44, 0.54, edge);
	// Rock and scree: steepness from the mask and from the smoothed normal; strata bands on the rock.
	float steep = smoothstep(0.18, 0.62, vmask.b + (n_mid - 0.5) * 0.5 + (0.78 - wn.y) * 0.9);
	float strata = 0.82 + 0.18 * sin(wpos.y * 0.21 + n_mid * 9.0) * (0.5 + 0.5 * n_fine);
	vec3 rock = mix(scree_col, rock_col * strata, steep);
	rock *= 0.75 + 0.5 * n_fine;
	vec3 canopy = mix(forest_dark, forest_light, n_mid * (0.5 + 0.5 * n_fine));
	vec3 col = mix(rock, canopy, forest);
	// Snow settles on the gentle ground above the rock line and clings in streaks to steeper rock.
	float snow = smoothstep(0.42, 0.56, vmask.g + (n_mid - 0.5) * 0.45 + (n_fine - 0.5) * 0.15 + (wn.y - 0.6) * 0.25);
	col = mix(col, snow_col * (0.85 + 0.3 * n_fine), snow * (1.0 - forest));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	// Rough, rocky shading instead of smooth slabs.
	float e = 6.0;
	float hx = vnoise((p + vec2(e, 0.0)) * 0.09) - vnoise((p - vec2(e, 0.0)) * 0.09);
	float hz = vnoise((p + vec2(0.0, e)) * 0.09) - vnoise((p - vec2(0.0, e)) * 0.09);
	vec3 pert = normalize(wn + normal_roughen * (1.0 - forest * 0.6) * vec3(hx, 0.0, hz));
	NORMAL = normalize((VIEW_MATRIX * vec4(pert, 0.0)).xyz);
}
