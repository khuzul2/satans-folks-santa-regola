shader_type canvas_item;
// The places of the journal's map (JournalMap): drawings out of map_places.png (grey: when a stroke is drawn, alpha: its ink). What the
// canvas gives as colour says how the drawing stands: red how far it is drawn (times 1 + DRY), green how strong, alpha the page's own fade.

#include "res://shaders/inc/journal_ink.gdshaderinc"

varying vec4 say;

void vertex() {
	say = COLOR;
}

void fragment() {
	vec2 dx = dFdx(UV) / 3.0;
	vec2 dy = dFdy(UV) / 3.0;
	float ink = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec4 mark = textureLod(TEXTURE, UV + dx * float(i) + dy * float(j), 0.0);
			ink += mark.a * ink_there(mark.r, say.r * (1.0 + DRY));
		}
	}
	vec4 c = ink_on_page(ink / 9.0);
	COLOR = vec4(c.rgb, c.a * say.g * say.a);
}
