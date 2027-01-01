// craft_grist: what lies in the mortar of the brewing bench (tools/forge/craft, shapes.grist): a bed that fits the bowl and crumbs on it, from the
// herb as it was cut (`fineness` 0) to a damp meal (1). Vertex colour: the middle of its crumb as shares of 0.1 m; UV.x: the crumb's own number
// (on the bed the share of its radius); UV.y: 1 on crumbs. Drawn through the viewmodel projection if the arms carry it.
shader_type spatial;
render_mode cull_back;

#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
#include "res://shaders/inc/noise.gdshaderinc"

uniform float fineness : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(0.36, 0.34, 0.20);
uniform float value : hint_range(0.0, 2.0) = 0.62;             // how light the whole lies in the bowl
uniform float hue_keep : hint_range(0.0, 1.0) = 0.60;          // how much of the tint's colour is left in dried herbs
uniform float damp : hint_range(0.0, 1.0) = 0.35;              // juice pressed out by the pestle

varying vec3 v_at;
varying vec2 v_own;

void vertex() {
	v_own = UV;
	if (UV.y > 0.5) {
		vec3 middle = (COLOR.rgb - 0.5) * 0.1 + vec3(0.0, 0.05, 0.0);
		float gone = smoothstep(UV.x * 0.92 - 0.10, UV.x * 0.92 + 0.08, fineness);       // each is crushed in its turn
		float size = mix(1.0, 0.0, gone);
		VERTEX = middle + (VERTEX - middle) * size - vec3(0.0, 0.0030 * fineness + 0.0025 * gone, 0.0);
	} else {
		VERTEX.y -= 0.0030 * fineness * (1.0 - UV.x * UV.x);
	}
	v_at = VERTEX;
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}

// Broken bits: x their height, y their own number, z the seam between them.
vec3 bits(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	float d1 = 9.0;
	float d2 = 9.0;
	float own = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			float h = nz_hash21(cell + g);
			vec2 at = g + 0.15 + 0.7 * vec2(h, nz_hash21(cell + g + 31.7)) - f;
			float lie = h * 6.28;
			at = vec2(at.x * cos(lie) + at.y * sin(lie), at.y * cos(lie) - at.x * sin(lie)) * vec2(0.8, 1.35);          // splinters rather than balls
			float d = dot(at, at);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				own = h;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec3(1.0 - sqrt(d1), own, sqrt(d2) - sqrt(d1));
}

void fragment() {
	vec2 p = v_at.xz;
	float crumb = step(0.5, v_own.y);
	float big = nz_fbm2(p * 90.0 + v_own.x * 9.0 * crumb);
	vec3 coarse = bits(p * 330.0 + big);
	vec3 fine = bits(p * 1150.0 + big * 2.0);
	vec3 b = mix(coarse, fine, smoothstep(0.15, 0.85, fineness));
	float own = mix(b.y, v_own.x, crumb);
	float lift = mix(b.x, 0.75, crumb) * mix(0.0016, 0.0006, fineness);
	// dry stalk, leaf, a dark seed: one herb, three colours
	vec3 herb = mix(vec3(dot(tint, vec3(0.299, 0.587, 0.114))), tint, hue_keep);
	vec3 c = herb * mix(0.45, 1.25, own);
	c = mix(c, herb * vec3(1.55, 1.42, 1.18) + 0.02, smoothstep(0.80, 0.86, fract(own * 7.3)) * (1.0 - 0.6 * fineness));
	c = mix(c, vec3(0.020, 0.017, 0.012), smoothstep(0.86, 0.90, fract(own * 13.7)) * (1.0 - 0.5 * fineness));
	c *= mix(0.55, 1.0, smoothstep(0.0, 0.30, mix(b.z, 0.3, crumb)));
	c *= 0.7 + 0.6 * nz_value(p * 2600.0);
	float wet = damp * smoothstep(0.25, 1.0, fineness) * smoothstep(0.35, 0.65, big);
	c *= mix(1.0, 0.55, wet);
	float shade = mix(mix(0.80, 0.42, smoothstep(0.78, 1.0, v_own.x)), 1.0, crumb);
	ALBEDO = c * value * shade;
	ROUGHNESS = mix(0.95, 0.52, wet);
	SPECULAR = mix(0.15, 0.35, wet);
	// its relief from the slope of `lift` on the screen
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 n = normalize(NORMAL);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 slope = sign(det) * (dFdx(lift) * r1 + dFdy(lift) * r2);
	NORMAL = normalize(abs(det) * n - clamp(slope, -abs(det) * 0.9, abs(det) * 0.9));
	AO = mix(0.75, 1.0, crumb);
	AO_LIGHT_AFFECT = 0.35;
}
