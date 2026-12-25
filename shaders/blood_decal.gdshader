// blood_decal: one pooled MultiMesh of quads laid on ground and walls (BloodFx). art-direction.md 10.
// Per instance custom data: x = dry 0..1 (0 wet red and glossy, 1 dried dark matte), y = wash 0..1 (rain erodes it away),
// z = seed 0..1 (pattern), w = 1 on walls (a run streaks down), 0.25 on turf, 0 on other ground. Drawn blended, no depth write.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

#include "res://shaders/inc/noise.gdshaderinc"

uniform vec3 blood_wet_color : source_color = vec3(0.245, 0.010, 0.030);  // wet: blood red, bright enough to stay red through the black and white grade
uniform vec3 blood_dry_color : source_color = vec3(0.21, 0.018, 0.032);   // dried: #3D1412 pushed darker and flat
uniform float night_dim : hint_range(0.0, 1.0) = 1.0;
// a damp sheen, not a mirror: glossier, the day sky reflected in the pool paints it purple
uniform float wet_roughness : hint_range(0.0, 1.0) = 0.3;
uniform float wet_specular : hint_range(0.0, 1.0) = 0.1;      // 0.3 washed the pool grey under the pale day sky
uniform float dry_roughness : hint_range(0.0, 1.0) = 0.95;
uniform float dry_specular : hint_range(0.0, 1.0) = 0.02;

// VIS-36: by day the flat turf cards lie up to 4 cm above the ground and covered pools. A splash on turf (w, set by BloodFx) is drawn this much
// nearer along the view ray: the same place on screen, over the turf, under the blades that stand in it. Nights as before.
global uniform float g_time_of_day;
uniform float turf_clear_m = 0.055;

varying vec4 v_data;

void vertex() {
	v_data = INSTANCE_CUSTOM;
	float day_k = smoothstep(5.2, 7.5, g_time_of_day) * (1.0 - smoothstep(18.0, 20.0, g_time_of_day));
	if (INSTANCE_CUSTOM.w > 0.1 && INSTANCE_CUSTOM.w < 0.5 && day_k > 0.0) {
		vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 to_eye = CAMERA_POSITION_WORLD - w;
		float d = length(to_eye);
		vec3 up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
		float off = min(turf_clear_m * day_k / max(abs(dot(to_eye / d, up)), 0.2), 0.2 * d);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(w + to_eye / d * off, 1.0)).xyz;
	}
}

// polar radius noise on a circle: continuous across the +-pi seam
float ring_noise(float a, float seed, float freq) {
	return nz_value(vec2(cos(a), sin(a)) * freq + vec2(seed * 31.0, seed * 17.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	if (dot(p, p) > 0.98) {
		discard;              // the corners of the quad: nothing is drawn there, and the light need not be worked out
	}
	float seed = v_data.z;
	float variant = floor(clamp(seed, 0.0, 0.999) * 4.0);
	vec2 q = p;
	if (variant > 2.5) {
		q.y *= 2.4;       // 3: a smear, long along the flight
	}
	float r = length(q);
	float a = atan(q.y, q.x);

	// body of the splash: lobed core with fingers running outwards
	// three shapes by seed: 0 lobed with fingers, 1 round clot, 2 long-fingered splash. The quad itself is stretched along the
	// way the blood was flying (BloodFx), so the splashes point at their source.
	float finger_k = variant < 0.5 ? 0.5 : (variant < 1.5 ? 0.12 : (variant < 2.5 ? 0.9 : 0.25));
	float dot_k = variant < 0.5 ? 0.5 : (variant < 1.5 ? 0.9 : (variant < 2.5 ? 0.4 : 0.7));
	float lobe = ring_noise(a, seed, variant < 1.5 ? 1.5 : 2.4);
	float fing = pow(ring_noise(a, seed + 0.37, variant < 1.5 ? 3.4 : 2.6), 2.2);
	float edge_n = nz_fbm2(p * 9.0 + seed * 53.0) - 0.5;
	float core_r = (variant > 0.5 && variant < 1.5) ? 0.52 + 0.2 * lobe : 0.14 + 0.16 * lobe;
	float body_r = min(core_r + fing * finger_k * (1.0 - smoothstep(0.0, 0.9, r)), 0.8);   // the clot ends inside the quad at any size
	float body = 1.0 - smoothstep(body_r - 0.025, body_r + 0.025, r + edge_n * 0.13);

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
	float box_fade = 1.0 - smoothstep(0.88, 0.99, length(p));      // never a hard cut at the quad's edge
	float alpha = m * erode * (1.0 - 0.4 * wash) * box_fade;
	if (alpha < 0.004) {
		discard;              // most of the quad
	}

	float dry = v_data.x;
	vec3 col = mix(blood_wet_color, blood_dry_color, dry);
	col *= 0.75 + 0.5 * nz_fbm2(p * 5.0 + seed * 9.0);          // clotting: uneven density
	col *= mix(1.0, 0.55, smoothstep(0.35, 0.9, body) * (1.0 - dry) * (1.0 - smoothstep(0.0, 0.4, r)));  // thick middle
	ALBEDO = col;
	ALPHA = clamp(alpha * mix(0.94, 0.88, dry), 0.0, 1.0);
	ROUGHNESS = mix(wet_roughness, dry_roughness, smoothstep(0.0, 0.5, dry));
	SPECULAR = mix(wet_specular, dry_specular, smoothstep(0.0, 0.5, dry));
	// a slightly uneven surface so a lantern glint breaks up across the pool instead of a flat sheet
	vec2 wp = p * 7.0 + seed * 13.0;
	float h0 = nz_fbm2(wp);
	vec2 grad = vec2(nz_fbm2(wp + vec2(0.07, 0.0)) - h0, nz_fbm2(wp + vec2(0.0, 0.07)) - h0) * 5.0;
	NORMAL_MAP = vec3(0.5 + grad.x * 0.5 * (1.0 - dry), 0.5 + grad.y * 0.5 * (1.0 - dry), 1.0);
	NORMAL_MAP_DEPTH = 0.6;
	METALLIC = 0.0;
}
