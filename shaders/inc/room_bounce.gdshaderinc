// Bounced light of the room the player is in, baked per place, direction and light source (an ambient cube in a grid).
// g_room_bounce: x = room x, y = six slabs (+x -x +y -y +z -z) of room y, z = room z; R hearth, G lamps, B windows, A openness.
global uniform sampler3D g_room_bounce : repeat_disable, filter_linear;
global uniform mat4 g_room_from_world;   // world -> 0..1 inside the box of the grid
global uniform vec3 g_room_size;         // metres; x 0: no room
global uniform vec3 g_room_hearth;       // colour times energy, now
global uniform vec3 g_room_lamps;
global uniform vec3 g_room_window;
global uniform vec2 g_room_ambient;      // share of the flat ambient light kept, and how much of that follows the openness
global uniform vec3 g_room_eye;          // metres the eye is outside the box, by axis and side; 0 within

#include "res://shaders/inc/sky_share.gdshaderinc"

// xyz: light to add to albedo; w: what to multiply the ambient occlusion with
vec4 room_bounce(vec3 at, vec3 n) {
	if (g_room_size.x < 0.5) {
		return vec4(0.0, 0.0, 0.0, sky_share(at, n));
	}
	vec3 box = (g_room_from_world * vec4(at, 1.0)).xyz;
	vec3 out_m = max(max(-box, box - 1.0), vec3(0.0)) * g_room_size;
	float inside = 1.0 - smoothstep(0.12, 0.22, max(out_m.x, max(out_m.y, out_m.z)));
	// Seen from outside, what stands in the thickness of that wall (window frames, reveals) belongs to the open air: the grid's
	// last cells hold the full light of the sky there.
	vec3 in_wall = smoothstep(vec3(-0.02), vec3(0.05), (sign(g_room_eye) * (box - 0.5) - 0.5) * g_room_size) * smoothstep(vec3(0.0), vec3(0.6), abs(g_room_eye));
	inside *= 1.0 - max(in_wall.x, max(in_wall.y, in_wall.z));
	float open = inside < 1.0 ? sky_share(at, n) : 1.0;
	if (inside <= 0.0) {
		return vec4(0.0, 0.0, 0.0, open);
	}
	vec3 dir = normalize((mat3(g_room_from_world) * n) * g_room_size);
	box = clamp(box + dir * 0.12 / g_room_size, 0.0, 1.0);
	vec3 cells = vec3(textureSize(g_room_bounce, 0)) / vec3(1.0, 6.0, 1.0);
	vec3 uvw = (box * (cells - 1.0) + 0.5) / cells;
	vec3 w = dir * dir;
	vec3 slab = vec3(dir.x < 0.0 ? 1.0 : 0.0, dir.y < 0.0 ? 3.0 : 2.0, dir.z < 0.0 ? 5.0 : 4.0);
	vec4 s = texture(g_room_bounce, vec3(uvw.x, (slab.x + uvw.y) / 6.0, uvw.z)) * w.x
			+ texture(g_room_bounce, vec3(uvw.x, (slab.y + uvw.y) / 6.0, uvw.z)) * w.y
			+ texture(g_room_bounce, vec3(uvw.x, (slab.z + uvw.y) / 6.0, uvw.z)) * w.z;
	// Fire keeps its hue only where its bounce is strong: weak bounce stays grey, so the far shadows can stay bluish.
	vec3 fire = s.r * g_room_hearth + s.g * g_room_lamps;
	float y = dot(fire, vec3(0.2126, 0.7152, 0.0722));
	vec3 light = mix(vec3(y), fire, smoothstep(0.12, 0.85, y)) + s.b * g_room_window;
	float flat_kept = min(g_room_ambient.x * mix(1.0, clamp(s.a * 2.6, 0.0, 1.6), g_room_ambient.y), 1.0);      // over 1 the AO's own maths breaks
	return vec4(light * inside, mix(open, flat_kept, inside));
}
