shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_disabled, skip_vertex_transform;
// A soft card of spray at the foot and on the steps of the Nardis Waterfall: it faces the camera, drifts and
// breathes slowly. The quad's size is the card's; the alpha of its MultiMesh colour is its strength.

#include "res://shaders/far_fog.gdshaderinc"

uniform vec3 mist_colour : source_color = vec3(0.70, 0.73, 0.77);
uniform float strength = 0.65;

varying float power;
varying float seed;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	seed = fract(sin(dot(origin, vec3(12.9898, 39.346, 78.233))) * 43758.5453);
	power = INSTANCE_CUSTOM.r;
	float size = length(MODEL_MATRIX[0].xyz);
	float t = TIME * 0.13 + seed * 6.28;
	origin += vec3(sin(t) * 0.14, sin(t * 1.7) * 0.07, cos(t * 0.8) * 0.14) * size;
	vec3 centre = (VIEW_MATRIX * vec4(origin, 1.0)).xyz;
	VERTEX = centre + vec3(VERTEX.xy * size * (1.0 + 0.08 * sin(t * 2.3)), 0.0);
	// Drawn a little in front of the rock it rises from.
	VERTEX *= max(length(VERTEX) - size * 0.35, 1.0) / max(length(VERTEX), 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.3, 0.9, 0.3, 0.0)).xyz);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float ragged = value(UV * 3.5 + vec2(seed * 17.0, -TIME * 0.22)) * 0.65 + value(UV * 7.0 + vec2(TIME * 0.11, seed * 5.0 - TIME * 0.4)) * 0.35;
	float body = 1.0 - smoothstep(0.15, 1.0, length(p) + (ragged - 0.5) * 0.9);
	vec3 albedo = mist_colour;
	vec3 view = normalize(VERTEX);
	EMISSION = far_fog(length(VERTEX), (INV_VIEW_MATRIX * vec4(view, 0.0)).y, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.6, albedo);
	ALBEDO = albedo;
	ALPHA = body * (0.5 + 0.5 * body) * power * strength;
	ROUGHNESS = 1.0;
}
