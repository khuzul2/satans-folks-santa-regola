// The open graves (src/world/burial/pit_cuts.gd): up to four rectangles in which the ground is not drawn.
global uniform mat4 g_pit_box;      // a column each: centre x, z, half width x, z (world metres)
global uniform mat4 g_pit_turn;     // a column each: cos and sin of the turn about Y
global uniform float g_pit_count;

// True where `at` (world x, z) lies in an open grave, `margin` metres round it included.
bool au_in_pit(vec2 at, float margin) {
	int n = int(g_pit_count);
	for (int i = 0; i < n; i++) {
		vec4 box = g_pit_box[i];
		vec2 turn = g_pit_turn[i].xy;
		vec2 d = at - box.xy;
		vec2 local = vec2(turn.x * d.x - turn.y * d.y, turn.y * d.x + turn.x * d.y);
		if (abs(local.x) < box.z + margin && abs(local.y) < box.w + margin) {
			return true;
		}
	}
	return false;
}
