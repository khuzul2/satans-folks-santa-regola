// craft_stream: what runs out of the pan's lip, the honey pot or the flask at the brewing bench (src/craft/pour_stream.gd): a tube of 1 m by a radius of 1 whose
// rings are laid along the fall from `from` to `to` (the node's frame), thinner the faster it falls, with a shiver in it. `head` and `tail`: how far down
// it has come and how far it has run out, shares of the fall; a short piece between the two is a drop.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/inc/noise.gdshaderinc"

uniform vec3 from = vec3(0.0, 0.1, 0.0);
uniform vec3 to = vec3(0.0);
uniform float radius = 0.002;
uniform float head : hint_range(0.0, 1.0) = 0.0;
uniform float tail : hint_range(0.0, 1.0) = 0.0;
uniform float thick : hint_range(0.0, 1.0) = 0.0;              // 0 like water, 1 like honey: it folds and does not shiver
uniform vec3 tint : source_color = vec3(0.36, 0.30, 0.16);
uniform float value : hint_range(0.0, 2.0) = 0.5;
uniform float hue_keep : hint_range(0.0, 1.0) = 0.8;

varying float v_down;

void vertex() {
	float span = max(head - tail, 0.0);
	float s = tail + span * VERTEX.y;
	v_down = s;
	vec3 at = mix(from, to, vec3(s, 0.22 * s + 0.78 * s * s, s));
	float ends = smoothstep(0.0, 0.10, VERTEX.y + step(tail, 0.0)) * smoothstep(1.0, 0.94, VERTEX.y - step(1.0, head));
	float lively = 1.0 - thick;
	float beat = nz_value(vec2(s * 5.0 - TIME * 7.0, 3.0)) - 0.5;
	float r = radius * inversesqrt(mix(1.0, 2.6, s)) * (1.0 + 0.55 * lively * beat * s) * ends;
	r *= 1.0 + 1.1 * (1.0 - smoothstep(0.0, 0.09, s)) * step(tail, 0.0);                             // it leaves the lip broad
	at.xz += lively * 0.0011 * s * vec2(nz_value(vec2(s * 4.0 - TIME * 6.0, 11.0)) - 0.5, nz_value(vec2(s * 4.0 - TIME * 5.0, 23.0)) - 0.5);
	at.xz += thick * 0.0022 * smoothstep(0.75, 1.0, s) * vec2(sin(TIME * 5.0), cos(TIME * 5.0));       // honey coils where it lands
	VERTEX = at + vec3(VERTEX.x, 0.0, VERTEX.z) * (span > 0.0005 ? r : 0.0);
	NORMAL = normalize(vec3(NORMAL.x, 0.05, NORMAL.z));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec3 herb = mix(vec3(dot(tint, vec3(0.299, 0.587, 0.114))), tint, hue_keep) * value;
	float rim = 1.0 - abs(dot(n, normalize(VIEW)));
	ALBEDO = herb * mix(1.45, 0.65, rim * rim);
	ROUGHNESS = 0.10;
	SPECULAR = 0.55;
	BACKLIGHT = herb * 1.4;
	NORMAL = n;
}
