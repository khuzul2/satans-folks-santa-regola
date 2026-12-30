shader_type canvas_item;
// The land of the journal's map (JournalMap): one picture of all its ink, and beside it which region a stroke belongs to and when it is drawn.
// Nine looks per pixel, each with its own region: ink that isn't drawn yet never greys the paper beside a line that is.

#include "res://shaders/inc/journal_ink.gdshaderinc"

const int REGIONS = 128;

uniform sampler2D ink_map : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D reveal_map : filter_nearest, repeat_disable, hint_default_black;     // grey: the region, alpha: the moment
uniform float shown[REGIONS];                 // per region, as `ink_there` takes it; 0 is the bare paper
uniform vec4 part = vec4(0.0, 0.0, 1.0, 1.0); // the part of the double page this rectangle shows

varying float fade;

void vertex() {
	fade = COLOR.a;
}

void fragment() {
	vec2 at = mix(part.xy, part.zw, UV);
	vec2 dx = dFdx(at) / 3.0;
	vec2 dy = dFdy(at) / 3.0;
	float ink = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 p = at + dx * float(i) + dy * float(j);
			vec4 who = textureLod(reveal_map, p, 0.0);
			int region = clamp(int(who.r * 255.0 + 0.5), 0, REGIONS - 1);
			ink += textureLod(ink_map, p, 0.0).r * ink_there(who.a, shown[region]);
		}
	}
	vec4 c = ink_on_page(ink / 9.0);
	COLOR = vec4(c.rgb, c.a * fade);
}
