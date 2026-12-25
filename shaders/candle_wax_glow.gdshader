// MOOD-17: the wax just under a candle's flame glows, as if the light came through it: a warm light added over the candle's
// own triangles, fading downward from the wick. LivingFlames cuts the mesh out of the place (its origin is the wick's top)
// and writes the flame's energy. Look only.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec3 glow_color : source_color = vec3(1.0, 0.66, 0.34);
uniform float strength = 0.16;
uniform float fade_m = 0.038;                     // how far down from the wick the wax glows
instance uniform float flame_energy = 1.0;
varying float below;

void vertex() {
	below = -VERTEX.y;
	VERTEX += NORMAL * 0.0006;                    // just proud of the wax it lies on
}

void fragment() {
	float near_flame = 1.0 - clamp(below / fade_m, 0.0, 1.0);
	ALBEDO = glow_color * strength * flame_energy * near_flame * near_flame;
}
