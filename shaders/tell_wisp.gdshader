shader_type spatial;
// One of the Sisters' lights (TellLights): a small hard heart in a soft pale breath that trails upward and never holds still.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.78, 0.86, 1.0);
uniform float level = 1.0;
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	// faces the camera, stays upright
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = INV_VIEW_MATRIX[3].xyz - at;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to));
	vec3 front = normalize(cross(right, vec3(0.0, 1.0, 0.0)));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(front, 0.0), vec4(at, 1.0));
}

void fragment() {
	// the heart sits low in the card: the breath goes up from it
	vec2 p = (UV - vec2(0.5, 0.64)) * vec2(2.0, 2.8);
	float t = TIME + seed;
	float rise = clamp(-p.y, 0.0, 1.0);
	p.x += (noise(vec2(p.y * 2.3 + t * 1.3, seed)) - 0.5) * 0.7 * rise;
	float smoke = noise(p * vec2(3.2, 2.0) + vec2(0.0, t * 1.1)) * 0.65 + noise(p * 6.5 + vec2(t * 0.4, t * 1.9)) * 0.35;
	float d = length(p * vec2(1.0, mix(1.0, 0.5, step(p.y, 0.0))));
	float heart = exp(-d * d * 95.0);
	float body = exp(-d * d * 13.0) * (0.45 + 0.75 * smoke);
	float halo = exp(-d * d * 3.2) * 0.14 * smoke;
	float beat = 0.9 + 0.1 * sin(t * 5.0) * sin(t * 1.7 + 1.0);
	float edge = smoothstep(1.0, 0.7, max(abs(UV.x - 0.5) * 2.0, abs(UV.y - 0.5) * 2.0));
	ALBEDO = tint * (heart * 4.0 + body * 0.9 + halo) * beat * level * edge;
	ALPHA = 1.0;
}
