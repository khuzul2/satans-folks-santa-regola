// Woodcut look shared by every world shader (art-direction.md 3, architecture.md 11).
//  - charcoal hatching ONLY where direct light is weak: decided in light(), per light;
//  - strokes come from tex_hatch (RGBA = 4 nested densities, R sparsest .. A densest), projected in
//    world (or object) space, so they stay glued to the surface when the camera moves;
//  - crevice ink from the AO map, up close only. Both fade out with distance;
//  - VIS-8: a stroke never gets finer on screen than hatch_min_px allows: the tile doubles with distance and the two
//    sizes are blended. The size follows the distance alone, so turning the camera changes no stroke;
//  - "plain" surfaces (what the player holds, the tree cards) keep the faint look from before VIS-8.
// The including shader declares nothing of this; it only calls the functions below.

group_uniforms woodcut;
uniform sampler2D tex_hatch : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float hatch_strength : hint_range(0.0, 1.0) = 1.0;
uniform float hatch_scale : hint_range(0.2, 8.0) = 1.4; // metres per tile of tex_hatch
uniform float ink_crevice : hint_range(0.0, 1.0) = 0.65;
uniform float ink_fade_start = 26.0;
uniform float ink_fade_end = 65.0;
uniform vec3 ink_color : source_color = vec3(0.0145, 0.0134, 0.0153); // palette Ink #0E0D0F
uniform vec3 hatch_ambient : source_color = vec3(0.43, 0.48, 0.55); // hue of the light that fills sun/moon shadows (fog blue)
uniform float hatch_fill : hint_range(0.0, 2.0) = 0.45; // share of sun light a full stroke takes back: 55 to 75 % of the ambient in clear shade, never all of it
uniform float hatch_fill_cap = 0.9; // sun light counted up to this much: a noon sun must not black out every shaded wall
uniform float hatch_light_ref = 2.5; // light energy that counts as "full" light for the shadow test
uniform float hatch_min_px = 600.0;  // smallest size of a tex_hatch tile on screen, in pixels of a 900 line picture (about two thirds of it at the worst point of a blend); 0 = off
uniform float hatch_deep : hint_range(0.0, 1.0) = 0.35; // weight of the two densest layers: low = full shadow stays open line work, not solid ink
group_uniforms;

// Mirrored by src/render/woodcut_rules.gd (the tests hold both in step).
const float WOODCUT_REF_LINES = 900.0;       // picture height hatch_min_px is given for
const float WOODCUT_BLEND_FROM = 0.6;        // share of a doubling after which the next size fades in
// the look before VIS-8, for plain surfaces
const float WOODCUT_PLAIN_STRENGTH = 0.5;
const float WOODCUT_PLAIN_INK = 0.4;
const vec2 WOODCUT_PLAIN_FADE = vec2(14.0, 42.0);   // metres the ink reached
const float WOODCUT_PLAIN_FILL = 0.7;
const float WOODCUT_PLAIN_FILL_CAP = 0.3;

// Written in fragment(), read in light(): the weighted hatch sample (already faded) of this pixel.
varying vec4 v_hatch;
varying float v_hatch_plain;   // 1 = the look before VIS-8

float woodcut_fade(float dist) {
	return 1.0 - smoothstep(ink_fade_start, ink_fade_end, dist);
}

float woodcut_ink(float plain) {
	return mix(ink_crevice, min(ink_crevice, WOODCUT_PLAIN_INK), plain);
}

// How many times the hatch tile is doubled at this distance (0 = the material's own hatch_scale). proj_y:
// PROJECTION_MATRIX[1][1]. The picture's height drops out, so every resolution shows the same picture.
float woodcut_level(float dist, float proj_y) {
	float need = hatch_min_px * 2.0 * dist / (max(abs(proj_y), 0.0001) * WOODCUT_REF_LINES * hatch_scale);
	return log2(max(need, 1.0));
}

// Triplanar hatch sample at point p with s tiles per metre.
vec4 woodcut_planes(vec3 p, vec3 dx, vec3 dy, vec3 w, float s) {
	vec4 c = vec4(0.0);
	if (w.x > 0.0) {
		c += w.x * textureGrad(tex_hatch, p.zy * s, dx.zy * s, dy.zy * s);
	}
	if (w.y > 0.0) {
		c += w.y * textureGrad(tex_hatch, p.xz * s, dx.xz * s, dy.xz * s);
	}
	if (w.z > 0.0) {
		c += w.z * textureGrad(tex_hatch, p.xy * s, dx.xy * s, dy.xy * s);
	}
	return c;
}

// Triplanar hatch sample at point p (world or object space). dx, dy: derivatives of p taken by the caller in
// uniform control flow. w: normalised triplanar weights. level: woodcut_level(). The second size is read only inside
// the blend, and the sizes share their origin, so strokes fade but never slide.
vec4 woodcut_sample(vec3 p, vec3 dx, vec3 dy, vec3 w, float level) {
	float whole = floor(level);
	float s = exp2(-whole) / hatch_scale;
	float k = smoothstep(WOODCUT_BLEND_FROM, 1.0, level - whole);
	vec4 a = woodcut_planes(p, dx, dy, w, s);
	return k > 0.0 ? mix(a, woodcut_planes(p, dx, dy, w, s * 0.5), k) : a;
}

// Triplanar weights, sharpened, with tiny weights cut so the sample branches skip those planes.
vec3 woodcut_weights(vec3 n, float sharpness) {
	vec3 w = pow(abs(n), vec3(sharpness));
	w /= max(w.x + w.y + w.z, 0.0001);
	w = max(w - 0.04, vec3(0.0));
	return w / max(w.x + w.y + w.z, 0.0001);
}

// Which stroke density shows for a given need (0 = lit, 1 = black shadow). Densities are nested, so the denser
// channels only add strokes.
float woodcut_stroke(vec4 h, float need, float deep) {
	float s = h.r * smoothstep(0.05, 0.22, need);
	s = max(s, h.g * smoothstep(0.30, 0.48, need));
	s = max(s, h.b * smoothstep(0.55, 0.72, need) * deep);
	s = max(s, h.a * smoothstep(0.80, 0.96, need) * deep);
	return s;
}

// The whole per-light shading with hatching. Replaces Godot's default light model (Lambert + GGX).
// n, l, v: view-space normal, light and view vectors. lc: LIGHT_COLOR. att: ATTENUATION.
// Hatching engraves shadow: where this light is weak (shadowed, grazing, far) the strokes subtract part of what
// the light would have given. hatch, plain: v_hatch and v_hatch_plain of this pixel. sky_share: the share of the sky's
// ambient light this surface keeps (rooms), so that sun strokes never take more than there is.
void woodcut_light(vec3 n, vec3 l, vec3 v, vec3 lc, float att, vec3 albedo, float rough, float metal, float spec_amount,
		bool directional, vec4 hatch, float plain, float sky_share, inout vec3 diffuse_light, inout vec3 specular_light) {
	float ndl = clamp(dot(n, l), 0.0, 1.0);
	vec3 lit = lc * att * ndl;
	diffuse_light += lit * (1.0 - metal) / PI;
	if (ndl > 0.0 && att > 0.0) {
		vec3 h = normalize(l + v);
		float ndh = clamp(dot(n, h), 0.0, 1.0);
		float ndv = clamp(dot(n, v), 0.0001, 1.0);
		float vdh = clamp(dot(v, h), 0.0, 1.0);
		float a = max(rough * rough, 0.004);
		float a2 = a * a;
		float dd = ndh * ndh * (a2 - 1.0) + 1.0;
		float d_ggx = a2 / (PI * dd * dd);
		float k = a * 0.5;
		float g = (ndl / (ndl * (1.0 - k) + k)) * (ndv / (ndv * (1.0 - k) + k));
		vec3 f0 = mix(vec3(0.08 * spec_amount), albedo, metal);
		vec3 fres = f0 + (vec3(1.0) - f0) * pow(1.0 - vdh, 5.0);
		specular_light += lc * att * ndl * d_ggx * g * fres / max(4.0 * ndl * ndv, 0.001);
	}
	// Hatching. directness: 1 = fully lit by this light, small = shadow.
	float full = clamp(dot(lc, vec3(0.2126, 0.7152, 0.0722)) / hatch_light_ref, 0.0, 1.0);
	float directness = clamp(att * ndl, 0.0, 1.0) * full;
	float need = 1.0 - smoothstep(0.0, 0.35, directness);
	if (need > 0.01 && hatch_strength > 0.001) {
		float stroke = woodcut_stroke(hatch, need, mix(hatch_deep, 1.0, plain));
		float amount = mix(hatch_strength, min(hatch_strength, WOODCUT_PLAIN_STRENGTH), plain) * stroke * need;
		if (directional) {
			// Sun or moon: the shadow is filled by sky light, so the strokes take that hue and a share of the key light
			// that stands in for it (hatch_fill).
			float ll = min(dot(lc, vec3(0.2126, 0.7152, 0.0722)), mix(hatch_fill_cap, WOODCUT_PLAIN_FILL_CAP, plain));
			vec3 sky = hatch_ambient * (ll / max(dot(hatch_ambient, vec3(0.2126, 0.7152, 0.0722)), 0.0001));
			diffuse_light -= sky * (amount * mix(hatch_fill * sky_share, WOODCUT_PLAIN_FILL, plain) / PI);
		} else {
			// Local light: the strokes thin out its own weak light (never below zero, hue kept).
			diffuse_light -= lit * (min(amount * 2.5, 1.0) / PI);
		}
	}
}
