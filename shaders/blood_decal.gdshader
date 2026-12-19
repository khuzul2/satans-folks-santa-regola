// blood_decal: one pooled MultiMesh of quads laid on ground and walls (BloodFx). art-direction.md 10.
// Per instance custom data: x = dry 0..1 (0 wet red and glossy, 1 dried dark matte), y = wash 0..1 (rain erodes it away),
// z = seed 0..1 (pattern), w = 1 on walls (a run streaks down), 0 on the ground. Drawn blended, no depth write.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

#include "res://shaders/inc/noise.gdshaderinc"

uniform vec3 blood_wet_color : source_color = vec3(0.42, 0.045, 0.06);   // #8E0F14 darkened: wet pools are darker than a fresh arterial spurt
uniform vec3 blood_dry_color : source_color = vec3(0.239, 0.078, 0.071);   // #3D1412
uniform float night_dim : hint_range(0.0, 1.0) = 1.0;

varying vec4 v_data;

void vertex() {
	v_data = INSTANCE_CUSTOM;
}

// polar radius noise on a circle: continuous across the +-pi seam
float ring_noise(float a, float seed, float freq) {
	return nz_value(vec2(cos(a), sin(a)) * freq + vec2(seed * 31.0, seed * 17.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float seed = v_data.z;
	float r = length(p);
	float a = atan(p.y, p.x);

	// body of the splash: lobed core with fingers running outwards
	// three shapes by seed: 0 lobed with fingers, 1 round clot, 2 long-fingered splash. The quad itself is stretched along the
	// way the blood was flying (BloodFx), so the splashes point at their source.
	float variant = floor(clamp(seed, 0.0, 0.999) * 3.0);
	float finger_k = variant < 0.5 ? 0.5 : (variant < 1.5 ? 0.12 : 0.9);
	float dot_k = variant < 0.5 ? 0.55 : (variant < 1.5 ? 0.9 : 0.4);
	float lobe = ring_noise(a, seed, variant < 1.5 ? 1.5 : 2.4);
	float fing = pow(ring_noise(a, seed + 0.37, variant < 1.5 ? 3.4 : 2.6), 2.2);
	float edge_n = nz_fbm2(p * 9.0 + seed * 53.0) - 0.5;
	float core_r = 0.20 + 0.14 * lobe;
	float body_r = core_r + fing * finger_k * (1.0 - smoothstep(0.0, 0.9, r));
	float body = 1.0 - smoothstep(body_r - 0.025, body_r + 0.025, r + edge_n * 0.07);

	// satellite droplets flung outwards
	vec2 g = p * 4.5 + seed * 40.0;
	vec2 gi = floor(g);
	vec2 gf = fract(g) - 0.5;
	float h = nz_hash21(gi + 5.0);
	vec2 off = (vec2(nz_hash21(gi + 11.0), nz_hash21(gi + 23.0)) - 0.5) * 0.5;
	float dr = 0.06 + 0.12 * nz_hash21(gi + 31.0);
	float dots = (1.0 - smoothstep(dr * 0.75, dr, length(gf - off))) * step(dot_k, h) * smoothstep(body_r * 0.9, body_r + 0.12, r) * (1.0 - smoothstep(0.7, 0.98, r));

	float m = max(body, dots * 0.9);

	// walls: a run down from the middle
	if (v_data.w > 0.5) {
		float cx = (nz_hash21(vec2(seed * 91.0, 3.0)) - 0.5) * 0.35;
		float len = -0.25 - 0.65 * nz_hash21(vec2(seed * 53.0, 8.0));
		float wid = mix(0.07, 0.028, smoothstep(0.0, 1.0, (0.1 - p.y) / (0.1 - len)));
		float wob = (nz_value(vec2(p.y * 6.0, seed * 20.0)) - 0.5) * 0.06;
		float run = (1.0 - smoothstep(wid * 0.7, wid, abs(p.x - cx - wob))) * step(len, p.y) * (1.0 - step(0.1, p.y));
		float tip = smoothstep(len, len + 0.12, p.y);
		m = max(m, run * tip);
	}

	// rain eats the splash away from its thin parts first
	float wash = v_data.y;
	float nn = nz_fbm2(p * 6.0 + seed * 77.0);
	float erode = smoothstep(wash * 1.15 - 0.15, wash * 1.15 + 0.05, nn * 0.75 + m * 0.25);
	float alpha = m * erode * (1.0 - 0.4 * wash);

	float dry = v_data.x;
	vec3 col = mix(blood_wet_color, blood_dry_color, dry);
	col *= 0.75 + 0.5 * nz_fbm2(p * 5.0 + seed * 9.0);          // clotting: uneven density
	col *= mix(1.0, 0.55, smoothstep(0.35, 0.9, body) * (1.0 - dry) * (1.0 - smoothstep(0.0, 0.4, r)));  // thick middle
	ALBEDO = col;
	ALPHA = clamp(alpha * mix(0.94, 0.88, dry), 0.0, 1.0);
	ROUGHNESS = mix(0.10, 0.8, dry);
	SPECULAR = mix(0.9, 0.3, dry);
	METALLIC = 0.0;
}
