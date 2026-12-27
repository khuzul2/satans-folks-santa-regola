// The Dream's sky: nothing but the haze, the same colour the water and the depth fog end in, so water and sky
// join without a band at the horizon. The village hanging overhead is real geometry (DreamVillage).
shader_type sky;

uniform vec3 haze_color : source_color = vec3(0.33, 0.37, 0.41);

void sky() {
	COLOR = haze_color;
}
