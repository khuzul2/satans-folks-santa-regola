shader_type spatial;
// The grey wolf's body (MOOD-14): one dark tone nothing lights. It forms and goes by thinning grain by grain, so the far
// legs never show through the near flank as they would with a see-through body.
render_mode unshaded, fog_disabled;

uniform vec4 body_color : source_color;
uniform float fade : hint_range(0.0, 1.0) = 0.0;        // 0 solid .. 1 gone

void fragment() {
	if (fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) < fade) {
		discard;
	}
	ALBEDO = body_color.rgb;
}
