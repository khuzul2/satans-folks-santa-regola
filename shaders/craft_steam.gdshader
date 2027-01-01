// craft_steam: steam off the brewing pan (src/craft/brew_things.gd): puffs of a CPUParticles3D that face the eye and are torn into rising wisps by noise. It is
// lit: it shows where the lantern or the coals shine through it. INSTANCE_CUSTOM (of the particles): x a number of its own, y its age as a share of its life.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/inc/noise.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec3 steam_color : source_color = vec3(0.80, 0.80, 0.79);
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float light_base = 0.30;
uniform float light_through = 1.3;
uniform float soft_depth_m = 0.05;
uniform float near_from_m = 0.10;
uniform float near_full_m = 0.32;

varying flat vec2 own;

void vertex() {
	own = INSTANCE_CUSTOM.xy;
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	VERTEX *= size * mix(0.45, 1.0, sqrt(own.y)) * vec3(1.0, 1.35, 1.0);
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	at.x += 0.30 * sin(at.y * 2.6 + own.x * 9.0 + own.y * 5.0);                    // a wisp, not a ball
	float round_off = clamp(1.0 - dot(at * vec2(1.35, 1.0), at * vec2(1.35, 1.0)), 0.0, 1.0);
	vec2 p = vec2(at.x * 2.4 + own.x * 17.3, at.y * 1.1 + own.x * 41.7 + own.y * 2.2);
	p.x += 0.8 * (nz_fbm2(p * 0.9 + 5.0) - 0.5);
	float torn = smoothstep(0.36 + 0.22 * own.y, 0.80, nz_fbm2(p * 1.6));
	float life = smoothstep(0.0, 0.16, own.y) * pow(1.0 - own.y, 1.4);
	float a = round_off * round_off * torn * life * strength;

	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	a *= clamp((VERTEX.z - behind.z / behind.w) / soft_depth_m, 0.0, 1.0);
	a *= smoothstep(near_from_m, near_full_m, length(VERTEX));

	ALBEDO = steam_color;
	ALPHA = clamp(a, 0.0, 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * (light_base + light_through * pow(max(dot(-LIGHT, VIEW), 0.0), 3.0));
}
