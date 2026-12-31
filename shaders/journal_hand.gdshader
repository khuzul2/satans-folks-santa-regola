shader_type canvas_item;
// Words in the player's hand on a page of the journal: the glyphs' edges bite a little into the paper and the ink runs thin and is dipped again.
// Put it on any Label or on a control that draws strings in the colour of the ink; alpha stays the page's.

#include "res://shaders/inc/noise.gdshaderinc"

uniform float grain = 0.55;                   // how many pixels a speck of the paper takes

varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float wet = nz_value(at * vec2(0.021, 0.045) + 7.0);
	float tooth = nz_value(at * grain);
	float a = COLOR.a;
	a *= mix(0.86, 1.0, wet) * mix(1.0, 0.82 + 0.36 * tooth, 1.0 - smoothstep(0.75, 1.0, a) * 0.6);
	COLOR = vec4(mix(COLOR.rgb * 1.35, COLOR.rgb, wet), clamp(a, 0.0, 1.0));
}
