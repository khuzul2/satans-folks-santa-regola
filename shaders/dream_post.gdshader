// Dream post-process (Dream only; the node that owns it is freed on waking). One full-screen pass over the 3D
// scene: slow breathing/warp of the image, soft blur and fringing towards the edges, a faint ghost of the bright
// lights (cheap stand-in for frame feedback: the bright parts are sampled again from a slowly drifting offset), a
// slight desaturation everywhere except the amber, a dark vignette and film grain. Amplitudes are small and are
// scaled by `motion` (0 = reduced motion: no warp, no breathing).
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float motion : hint_range(0.0, 1.0) = 1.0;
uniform float warp = 0.0022;
uniform float breathe = 0.006;
uniform float vignette = 0.45;
uniform float edge_blur = 1.2;                  // mip levels at the very edge
uniform float fringe = 0.0006;
uniform float ghost = 0.22;
uniform float grain = 0.045;
uniform float desat = 0.12;
uniform vec3 amber : source_color = vec3(1.0, 0.62, 0.26);
uniform vec3 shadow_tint : source_color = vec3(0.92, 0.95, 1.05);
uniform float intensity : hint_range(0.0, 1.0) = 1.0;   // fades the whole effect in and out

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float asp = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 ca = vec2(c.x * asp, c.y);
	float r = length(ca);
	// breathing: the picture swells and settles; warp: a slow wobble, strongest at the edges
	float br = sin(TIME * 0.45) * 0.6 + sin(TIME * 0.17 + 1.3) * 0.4;
	vec2 w = vec2(sin(uv.y * 5.0 + TIME * 0.6) + sin(uv.y * 11.0 - TIME * 0.35) * 0.5,
			sin(uv.x * 4.0 - TIME * 0.5) + sin(uv.x * 9.0 + TIME * 0.4) * 0.5);
	float edge = smoothstep(0.15, 0.75, r);
	vec2 tuv = 0.5 + c * (1.0 - br * breathe * motion * intensity) + w * warp * motion * intensity * (0.35 + 0.65 * edge);
	float vig = smoothstep(0.18, 0.95, r) * intensity;
	float lod = vig * edge_blur;
	vec2 fr = normalize(c + 1e-5) * fringe * (0.3 + 1.2 * r * r) * intensity;
	vec3 col;
	col.r = textureLod(screen_tex, tuv + fr, lod).r;
	col.g = textureLod(screen_tex, tuv, lod).g;
	col.b = textureLod(screen_tex, tuv - fr, lod).b;
	// ghost of the bright lights
	vec2 gd = vec2(sin(TIME * 0.21), cos(TIME * 0.17)) * 0.006 * (0.4 + 0.6 * motion) + c * 0.004;
	vec3 g1 = textureLod(screen_tex, tuv - gd, 2.0 + lod).rgb;
	vec3 g2 = textureLod(screen_tex, tuv + gd * 2.1, 3.0 + lod).rgb;
	vec3 gh = (g1 + g2) * 0.5;
	col += gh * smoothstep(0.35, 0.9, luma(gh)) * ghost * intensity;
	// desaturate except the amber
	float l = luma(col);
	vec3 n = normalize(col + 1e-4);
	float amberness = smoothstep(0.55, 0.92, dot(n, normalize(amber)));
	float keep = clamp(amberness * smoothstep(0.02, 0.2, l), 0.0, 1.0);
	vec3 grey = vec3(l) * mix(vec3(1.0), shadow_tint, 0.7);
	col = mix(col, mix(grey, col, keep), desat * intensity);
	// vignette and grain
	col *= 1.0 - vig * vignette * (0.6 + 0.4 * edge);
	float gr = hash(FRAGCOORD.xy + floor(TIME * 24.0) * 17.0) - 0.5;
	col += gr * grain * intensity * (0.4 + 0.6 * (1.0 - l));
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
