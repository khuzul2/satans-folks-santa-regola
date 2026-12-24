// The preview pictures and grey bands of the gamma and contrast page: the same curve as the game's picture gets.
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/display_adjust.gdshaderinc"

void fragment() {
	COLOR.rgb = display_adjust(COLOR.rgb);
}
