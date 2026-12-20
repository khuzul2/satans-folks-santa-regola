shader_type canvas_item;
// "Seeing red" while the Ire surge runs (P2-C): the world loses most of its colour, blood and anything red stays, a heavy red
// vignette closes in and pulses like a heart. `flash` is the red pulse from the screen edges at the moment of the Cede.
// The overlay fades with its parent's modulate; `intensity` and `pulse` shape it.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 blood_red = vec3(0.3, 0.01, 0.015);

void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	float redness = clamp((c.r - max(c.g, c.b)) * 3.5, 0.0, 1.0);
	vec3 grey = vec3(luma);
	vec3 seen = mix(c, grey, 0.65 * intensity * (1.0 - redness));
	seen *= mix(vec3(1.0), vec3(1.3, 0.6, 0.55), 0.45 * intensity);
	seen = mix(seen, seen * 0.8, 0.2 * intensity);
	vec2 d = (SCREEN_UV - vec2(0.5)) * vec2(1.0, 0.85);
	float edge = smoothstep(0.3, 0.85, length(d) * 1.5);
	float vig = edge * (0.5 + 0.3 * pulse) * intensity;
	vec3 o = mix(seen, blood_red, clamp(vig, 0.0, 1.0));
	float burst = flash * (0.1 + 0.9 * edge);
	o = mix(o, blood_red * 2.2, clamp(burst, 0.0, 1.0));
	COLOR = vec4(o, 1.0);
}
