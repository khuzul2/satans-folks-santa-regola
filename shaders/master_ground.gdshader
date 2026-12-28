// master_ground: master_world for the terrain, with its four splat layers (inc/master_world.gdshaderinc). See shaders/README.md for the uniforms.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#define GROUND
#include "res://shaders/inc/master_world.gdshaderinc"
