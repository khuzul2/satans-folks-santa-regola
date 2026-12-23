shader_type spatial;
// The grey wolf's body (MOOD-14): one dark tone nothing lights. It forms and goes by thinning grain by grain, so the far
// legs never show through the near flank as they would with a see-through body.
render_mode unshaded, fog_disabled;

uniform vec4 body_color : source_color;
uniform float fade : hint_range(0.0, 1.0) = 0.0;        // 0 solid .. 1 gone
const float GRAIN_PX = 1.5;                              // the film grain's cell and rate
const float GRAIN_HZ = 24.0;

float grain(uvec3 p) {
	uint h = p.x * 1597334673u ^ p.y * 3812015801u ^ p.z * 2798796415u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	return float(h >> 8u) / 16777216.0;
}

void fragment() {
	if (grain(uvec3(uvec2(FRAGCOORD.xy / GRAIN_PX), uint(TIME * GRAIN_HZ))) < fade) {
		discard;
	}
	ALBEDO = body_color.rgb;
}
