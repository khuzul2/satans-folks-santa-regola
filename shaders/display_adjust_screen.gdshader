// DisplayAdjust: gamma and contrast over the finished 3D picture, under the film texture and the interface.
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/display_adjust.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;

void fragment() {
	COLOR = vec4(display_adjust(textureLod(screen_tex, SCREEN_UV, 0.0).rgb), 1.0);
}
