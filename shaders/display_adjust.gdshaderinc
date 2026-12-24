// The player's gamma and contrast (Settings.gamma, Settings.contrast), shared by the pass over the game's picture and
// the preview on the settings page. Contrast is an S-curve round mid grey and gamma a power curve: both keep black
// black and white white, so no shadow or light is cut off at any setting. 1 and 1 leave a colour as it is.

uniform float gamma_value = 1.0;              // above 1 lightens the mid tones and shadows
uniform float contrast_value = 1.0;           // above 1 pushes darks darker and lights lighter

vec3 display_adjust(vec3 c) {
	vec3 v = clamp(c, 0.0, 1.0);
	vec3 high = step(vec3(0.5), v);
	vec3 half_way = mix(v, 1.0 - v, high) * 2.0;             // distance from the nearer end, 0..1
	vec3 bent = 0.5 * pow(half_way, vec3(contrast_value));
	v = mix(bent, 1.0 - bent, high);
	return pow(v, vec3(1.0 / gamma_value));
}
