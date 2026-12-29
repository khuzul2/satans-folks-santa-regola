// The share of the sky's flat light that reaches a place outdoors in the village, by direction: baked (tools/forge/sky) as an ambient cube
// in a grid that follows the ground. Under eaves and stalls, between houses and at the foot of a wall there is less of it.
// g_sky_share: x = world x, y = six slabs (+x -x +y -y +z -z) of the height over the ground, z = world z.
global uniform sampler3D g_sky_share : repeat_disable, filter_linear;
global uniform sampler2D g_sky_ground : repeat_disable, filter_linear;   // height of the ground, metres
global uniform vec4 g_sky_box;           // x, z of its corner and its size; size 0: none
global uniform vec3 g_sky_mix;           // how much of it counts, what an open wall's share is raised by, and the grid's top (m)

const float SKY_LOW = 2.0;               // bake_share.py: heights are SKY_LOW * ((1 + top / SKY_LOW)^k - 1), closer together near the ground

float sky_share(vec3 at, vec3 n) {
	if (g_sky_box.z < 1.0 || g_sky_mix.x <= 0.0) {
		return 1.0;
	}
	vec3 p = at + n * 0.7;               // a cell out, so that the dark inside a wall stays out of it
	vec2 uv = (p.xz - g_sky_box.xy) / g_sky_box.zw;
	vec2 rim = min(uv, 1.0 - uv) * g_sky_box.zw;
	float here = smoothstep(0.0, 12.0, min(rim.x, rim.y)) * g_sky_mix.x;
	if (here <= 0.0) {
		return 1.0;
	}
	vec3 cells = vec3(textureSize(g_sky_share, 0)) / vec3(1.0, 6.0, 1.0);
	uv = (uv * (cells.xz - 1.0) + 0.5) / cells.xz;
	float h = p.y - textureLod(g_sky_ground, uv, 0.0).r;
	here *= smoothstep(-4.0, -3.0, h);   // crypts, and the dream's village far below, are none of its business
	h = max(h, 0.0);
	float k = min(log(1.0 + h / SKY_LOW) / log(1.0 + g_sky_mix.z / SKY_LOW), 1.0);
	k = (k * (cells.y - 1.0) + 0.5) / cells.y;
	vec3 w = n * n;
	vec3 slab = vec3(n.x < 0.0 ? 1.0 : 0.0, n.y < 0.0 ? 3.0 : 2.0, n.z < 0.0 ? 5.0 : 4.0);
	float s = textureLod(g_sky_share, vec3(uv.x, (slab.x + k) / 6.0, uv.y), 0.0).r * w.x
			+ textureLod(g_sky_share, vec3(uv.x, (slab.y + k) / 6.0, uv.y), 0.0).r * w.y
			+ textureLod(g_sky_share, vec3(uv.x, (slab.z + k) / 6.0, uv.y), 0.0).r * w.z;
	return mix(1.0, min(s * g_sky_mix.y, 1.0), here);
}

// For what has an ambient occlusion of its own: that times the share, and its hold on the lamps' and the sun's light, which the share leaves alone
vec2 sky_share_ao(float share, float ao, float on_lights) {
	return vec2(ao * share, on_lights * (1.0 - ao) / max(1.0 - ao * share, 0.0001));
}
