// craft_liquid: what stands in the pan, the vial and the paste pot of the brewing bench (tools/forge/craft, shapes.fluid). The mesh is a skin as high as
// the vessel's inside with a lid of rings on it; `fill` lowers it, `profile` is the vessel's inside radius at 16 heights, so it always meets the wall. Its
// top stays level when the vessel is tipped. UV.x: height as a share of the whole; UV.y: 1 on the skin, on the lid the share of the radius.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
#include "res://shaders/inc/noise.gdshaderinc"

uniform float fill : hint_range(0.0, 1.0) = 0.5;
uniform float simmer : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(0.36, 0.30, 0.16);
uniform float paste : hint_range(0.0, 1.0) = 0.0;              // 0 thin, 1 stiff: heaped, dull, marked by the spatula
uniform float value : hint_range(0.0, 2.0) = 0.40;
uniform float hue_keep : hint_range(0.0, 1.0) = 0.60;
uniform float in_glass : hint_range(0.0, 1.0) = 0.0;           // seen through a wall of glass: light comes through its edge
uniform float profile[16];
uniform float foot = 0.0;
uniform float height = 0.05;

varying vec3 v_at;
varying float v_out;          // 0 middle .. 1 at the wall
varying float v_top;          // 1 on the lid

float wall(float share) {
	float s = clamp(share, 0.0, 1.0) * 15.0;
	int i = int(min(floor(s), 14.0));
	return mix(profile[i], profile[i + 1], s - float(i));
}

void vertex() {
	vec3 up = normalize((vec4(0.0, 1.0, 0.0, 0.0) * MODEL_MATRIX).xyz);         // the world's up in the vessel's frame (it is never scaled unevenly)
	up.y = max(up.y, 0.25);
	vec2 lean = -up.xz / up.y;
	float level = clamp(fill, 0.0, 1.0);
	vec2 way = length(VERTEX.xz) > 0.00001 ? normalize(VERTEX.xz) : vec2(1.0, 0.0);
	v_top = step(0.9999, UV.x);
	v_out = UV.y;
	// where the level surface meets the wall in this direction
	float at = level;
	for (int k = 0; k < 4; k++) {
		at = clamp(level + dot(lean, way) * wall(at) / height, 0.0, 1.0);
	}
	float share = v_top > 0.5 ? at : min(UV.x, at);
	float r = wall(share) * UV.y;
	vec3 p = vec3(way.x * r, foot + height * share, way.y * r);
	if (v_top > 0.5) {
		float flat_y = foot + height * clamp(level + dot(lean, way * r) / height, 0.0, 1.0);
		p.y = mix(flat_y, p.y, smoothstep(0.85, 1.0, UV.y));
		p.y += 0.0011 * smoothstep(0.90, 1.0, UV.y) * (1.0 - paste);                 // it climbs the wall a little
		p.y += paste * (0.0060 * (1.0 - UV.y * UV.y) + 0.0035 * (nz_fbm2(p.xz * 130.0) - 0.5)) * smoothstep(0.02, 0.25, level);
		p.y += simmer * 0.0016 * (nz_fbm2(p.xz * 95.0 + vec2(TIME * 1.9, -TIME * 1.3)) - 0.5) * (1.0 - UV.y);
	}
	VERTEX = level < 0.004 ? vec3(0.0, foot, 0.0) : p;
	v_at = VERTEX;
	NORMAL = v_top > 0.5 ? normalize(vec3(-lean.x, 1.0, -lean.y)) : vec3(way.x, 0.0, way.y);
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}

// Bubbles that rise, swell and break, each in its own time: x the height, y the rim's light, z the hole.
vec3 bubbles(vec2 p, float much, float seed) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	vec3 out_ = vec3(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = cell + vec2(float(i), float(j));
			float h = nz_hash21(g + seed);
			float life = TIME * (0.9 + 1.4 * h) + h * 9.0;
			float n = floor(life);
			float t = life - n;
			float born = step(1.0 - much, nz_hash21(g * 1.7 + n + seed));
			vec2 c = vec2(float(i), float(j)) + 0.5 + 0.35 * (vec2(nz_hash21(g + n * 3.1), nz_hash21(g - n * 1.9)) - 0.5) - f;
			float r = (0.12 + 0.30 * h) * smoothstep(0.0, 0.55, t);
			float d = length(c);
			float dome = sqrt(max(r * r - d * d, 0.0)) * born * step(t, 0.86);
			out_.x = max(out_.x, dome);
			out_.y = max(out_.y, born * step(t, 0.86) * smoothstep(0.055, 0.0, abs(d - r)) * step(0.04, r));
			out_.z = max(out_.z, born * step(0.86, t) * smoothstep(r, r * 0.6, d));
		}
	}
	return out_;
}

void fragment() {
	vec3 grey = vec3(dot(tint, vec3(0.299, 0.587, 0.114)));
	vec3 c = mix(grey, tint, hue_keep) * value;
	float big = nz_fbm2(v_at.xz * 60.0 + v_at.y * 40.0);
	float lift = 0.0;
	float rough = 0.16;
	float spec = 0.45;
	if (v_top > 0.5) {
		float skin = smoothstep(0.52, 0.62, nz_fbm2(v_at.xz * 75.0 + 0.4 * vec2(sin(TIME * 0.21), cos(TIME * 0.17)))) * (1.0 - paste);       // fat and crumbs of the herb drift on it
		float bits = smoothstep(0.80, 0.90, nz_value(v_at.xz * 900.0 + 3.0 * big)) * (1.0 - paste);
		c *= mix(0.60, 1.0, smoothstep(0.75, 1.0, v_out));                               // deep in the middle
		c = mix(c, c * 1.5 + 0.006, 0.55 * skin);
		c = mix(c, c * 0.35, 0.8 * bits);
		rough = mix(rough, 0.34, skin);
		vec3 b = bubbles(v_at.xz * 150.0, 0.65 * simmer, 3.0);
		vec3 s = bubbles(v_at.xz * 340.0 + 9.0, 0.85 * smoothstep(0.35, 1.0, simmer), 17.0);
		float ring = smoothstep(0.80, 0.97, v_out + 0.12 * (big - 0.5)) * smoothstep(0.12, 0.6, simmer);         // froth goes to the wall
		vec3 r = bubbles(v_at.xz * 420.0 + 21.0, 0.95 * ring, 29.0);
		lift = 0.0050 * b.x + 0.0022 * s.x + 0.0020 * r.x + 0.0006 * bits;
		c = mix(c, c * 1.7 + 0.010, clamp(0.55 * b.y + 0.40 * s.y + 0.6 * r.y, 0.0, 1.0));
		c *= 1.0 - 0.35 * b.z;
		// stiff stuff: ridges the spatula left, going round
		float a = atan(v_at.x, v_at.z);
		float ridge = sin(v_out * 26.0 + a * 1.0 + 4.0 * big) * 0.5 + 0.5;
		float lump = nz_fbm2(v_at.xz * 420.0);
		lift += paste * (0.0009 * ridge + 0.0010 * lump);
		c *= mix(1.0, 0.55 + 0.75 * lump + 0.15 * ridge, paste);
		c = mix(c, c * 0.4, paste * smoothstep(0.72, 0.80, nz_value(v_at.xz * 1100.0)));             // bits of leaf in it
		rough = mix(rough, 0.58 + 0.15 * lump, paste);
		spec = mix(spec, 0.28, paste);
	} else {
		float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
		c *= mix(1.0, mix(0.55, 1.35, big) * mix(1.0, 1.8, rim), in_glass);
		float dregs = smoothstep(0.30, 0.0, (v_at.y - foot) / max(height * fill, 0.001) + 0.15 * (big - 0.5));
		c *= mix(1.0, 0.45, dregs * in_glass);
		rough = 0.35;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 n = normalize(NORMAL);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 slope = sign(det) * (dFdx(lift) * r1 + dFdy(lift) * r2);
	NORMAL = normalize(abs(det) * n - clamp(slope, -abs(det) * 1.2, abs(det) * 1.2));
}
