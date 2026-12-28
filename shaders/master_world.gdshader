// master_world: the one opaque world surface shader (art-direction.md 3). See shaders/README.md for the uniforms.
// Modes: UV or triplanar texturing (world or object space). The terrain has master_ground, the same body with its four ground layers.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "res://shaders/inc/master_world.gdshaderinc"
