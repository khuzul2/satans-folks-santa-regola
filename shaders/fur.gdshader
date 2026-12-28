shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// Hides with their hair on (tools/forge/furs): a draped sheet with short under-fur, and locks as cards lying on it, all from one
// picture (tex_fur): under-fur on the left half, locks on the right with their hairs running along u.
// Vertex colour: rgb the square root of the hide's own colour at this place, a 0 on the sheet, 0.1 (root) to 1 (tip) along a lock.
// Hair has no single face: light wraps round it, glances off across the hairs, and shows through the tips from behind.

#include "res://shaders/inc/room_bounce.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float value : hint_range(0.0, 3.0) = 1.40;
uniform vec3 leather : source_color = vec3(0.30, 0.22, 0.15);     // the bare side of the sheet
uniform float normal_depth : hint_range(0.0, 2.0) = 0.9;
uniform float mip_gain : hint_range(0.0, 1.0) = 0.08;             // thin hairs keep their cover from afar
uniform float cut : hint_range(0.0, 1.0) = 0.42;
uniform float under_shade : hint_range(0.0, 1.0) = 0.42;          // how much light still reaches the wool under the locks
uniform float wrap : hint_range(0.0, 1.0) = 0.35;
uniform float sheen : hint_range(0.0, 1.0) = 0.10;
uniform float sheen_power : hint_range(1.0, 128.0) = 26.0;
uniform float through : hint_range(0.0, 2.0) = 0.55;

varying vec3 v_hair;                                              // the way the hairs run, view space
varying float v_tip;
varying float v_open;

void fragment() {
	float lock = step(0.05, COLOR.a);
	float along = clamp((COLOR.a - 0.1) / 0.9, 0.0, 1.0);
	vec2 uv = vec2(mix(fract(UV.x * 2.0) * 0.5, UV.x, lock), UV.y);
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec4 t = textureGrad(albedo_tex, uv, dx, dy);
	float far = max(textureQueryLod(albedo_tex, UV).y, 0.0);
	ALPHA = mix(1.0, clamp(t.a * (1.0 + far * mip_gain), 0.0, 1.0), lock);
	ALPHA_SCISSOR_THRESHOLD = cut;
	bool bare = lock < 0.5 && !FRONT_FACING;
	vec3 own = COLOR.rgb * COLOR.rgb;
	float open = mix(under_shade, mix(0.55, 1.0, smoothstep(0.0, 0.55, along)), lock);
	ALBEDO = bare ? leather * (0.6 + 0.8 * t.g) : t.rgb * own * value * open;
	if (lock > 0.5 && !FRONT_FACING) {
		NORMAL = -NORMAL;                                         // a lock's normal is the hide's, seen from either side
	}
	NORMAL_MAP = textureGrad(normal_tex, uv, dx, dy).rgb;
	NORMAL_MAP_DEPTH = bare ? 0.3 : normal_depth;
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
	AO = open;
	AO_LIGHT_AFFECT = 0.0;
	v_hair = bare ? vec3(0.0) : normalize(mix(BINORMAL, TANGENT, lock));
	v_tip = lock * along * along;
	v_open = open;

	{       // the room's bounced light in place of a part of the flat ambient light, as on people (film_skin)
		vec4 room = room_bounce((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, mat3(INV_VIEW_MATRIX) * NORMAL);
		if (room != vec4(0.0, 0.0, 0.0, 1.0)) {
			EMISSION += ALBEDO * AO * room.rgb;
			AO *= room.w;
		}
	}
}

void light() {
	vec3 lit = LIGHT_COLOR / PI * ATTENUATION;
	float round_ = clamp((dot(NORMAL, LIGHT) + wrap) / (1.0 + wrap), 0.0, 1.0);
	DIFFUSE_LIGHT += lit * round_ * round_;
	DIFFUSE_LIGHT += lit * through * v_tip * pow(max(dot(-LIGHT, VIEW), 0.0), 4.0);
	vec3 half_way = normalize(LIGHT + VIEW);
	float across = dot(v_hair, half_way);
	float glance = pow(sqrt(max(1.0 - across * across, 0.0)), sheen_power) * step(0.5, dot(v_hair, v_hair));
	SPECULAR_LIGHT += lit * sheen * glance * round_ * v_open * (0.3 + 0.7 * ALBEDO);
}
