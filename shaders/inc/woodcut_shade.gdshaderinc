// VIS-8, the woodcut's open strokes in shade: by day, surfaces turned away from the sun (and hollows the AO map names) are
// ruled with thin strokes that darken their own colour, so sky light and the houses' day fill are darkened alike and no
// stroke is ever black. The older hatching of inc/woodcut.gdshaderinc (in light()) is untouched by this.
//  - the strokes are computed, not read from a texture: their width and spacing are given in screen pixels, their places
//    are fixed on the surface (one of three world or object planes), and farther away every other line fades out, so none
//    ever slides or shimmers;
//  - the size follows the distance alone: turning the camera changes no stroke.
// Mirrored by src/render/woodcut_rules.gd (the tests hold both in step).

group_uniforms woodcut_shade;
uniform float hatch_shade : hint_range(0.0, 1.0) = 0.55; // share of the surface's colour inside a stroke; about 30 % darker on screen. 0 = off
group_uniforms;

global uniform vec3 g_sun_dir;   // towards the sun (WorldEnvironmentController)

const float SHADE_REF_LINES = 1080.0;            // picture height the pixel sizes are given for
const float SHADE_BASE_M = 0.012;                // spacing of the finest lines
const float SHADE_GAP_PX = 12.0;                 // spacing on screen: 12 px, down to 6 just before every other line has gone
const float SHADE_WIDTH_PX = 3.0;
const float SHADE_DASH = 14.0;                   // length of a stroke and its gap, in spacings of its own line
const float SHADE_DUTY = 0.7;                    // the drawn share of that
const float SHADE_MAX_RANK = 8.0;
const vec2 SHADE_FADE_M = vec2(10.0, 16.0);      // metres: gone before they could shimmer
const vec2 SHADE_TURNED = vec2(0.05, 0.3);       // N.L of the sun: full strokes below x, none above y
const vec2 SHADE_HOLLOW = vec2(0.35, 0.65);      // AO: full strokes below x, none above y
const vec2 SHADE_HOLLOW_LIT = vec2(0.5, 0.8);    // N.L: a hollow facing the sun this squarely takes none

// How much of a pixel at q (metres on its plane) a stroke covers. aa: metres of u one pixel spans. px: metres of the
// surface one pixel of a 1080 line picture spans at this distance.
float woodcut_shade_strokes(vec2 q, float aa, float px) {
	float u = dot(q, vec2(0.5, 0.866));          // across the strokes, which run at -30 degrees as in tex_hatch
	float v = dot(q, vec2(0.866, -0.5));         // along them
	float level = log2(max(SHADE_GAP_PX * px / SHADE_BASE_M, 1.0));
	float whole = min(floor(level), SHADE_MAX_RANK);
	float gap = SHADE_BASE_M * exp2(whole);
	float index = floor(u / gap + 0.5);
	int line = int(index) * (1 << int(whole));   // the line's number among the finest ones: the same at every level
	float rank = line == 0 ? SHADE_MAX_RANK : min(float(findLSB(abs(line))), SHADE_MAX_RANK);
	float weight = rank > whole ? 1.0 : 1.0 - smoothstep(0.3, 1.0, level - whole);
	float cover = clamp((0.5 * SHADE_WIDTH_PX * px - abs(u - index * gap)) / max(aa, 0.000001) + 0.5, 0.0, 1.0);
	float t = fract(v / (SHADE_DASH * SHADE_BASE_M * exp2(rank)) + fract(float(line) * 0.6180339887));
	float dash = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(SHADE_DUTY - 0.08, SHADE_DUTY, t));
	return cover * dash * weight * (1.0 - smoothstep(0.25, 0.5, aa / gap));
}

// The factor on the albedo (1 = no stroke). p, dx, dy: point and its derivatives (world or object space) taken in uniform
// control flow; n: the geometry normal in the same space; n_world: in world space. proj_y: PROJECTION_MATRIX[1][1].
// amount: 0-1, the day and every exclusion together.
float woodcut_shade(vec3 p, vec3 dx, vec3 dy, vec3 n, vec3 n_world, float ao, float dist, float proj_y, float amount) {
	float ndl = dot(n_world, g_sun_dir);
	float turned = max(1.0 - smoothstep(SHADE_TURNED.x, SHADE_TURNED.y, ndl),
			(1.0 - smoothstep(SHADE_HOLLOW.x, SHADE_HOLLOW.y, ao)) * (1.0 - smoothstep(SHADE_HOLLOW_LIT.x, SHADE_HOLLOW_LIT.y, ndl)));
	float k = hatch_shade * amount * turned * (1.0 - smoothstep(SHADE_FADE_M.x, SHADE_FADE_M.y, dist));
	if (k <= 0.001) {
		return 1.0;
	}
	vec3 a = abs(n);
	bool along_x = a.x >= a.y && a.x >= a.z;
	bool along_y = !along_x && a.y >= a.z;
	vec2 q = along_x ? p.zy : (along_y ? p.xz : p.xy);
	vec2 qx = along_x ? dx.zy : (along_y ? dx.xz : dx.xy);
	vec2 qy = along_x ? dy.zy : (along_y ? dy.xz : dy.xy);
	float aa = abs(dot(qx, vec2(0.5, 0.866))) + abs(dot(qy, vec2(0.5, 0.866)));
	float px = 2.0 * dist / (max(abs(proj_y), 0.0001) * SHADE_REF_LINES);
	return 1.0 - k * woodcut_shade_strokes(q, aa, px);
}
