// VIS-27: the slight touch of green in the vegetation by day (art-direction.md 2.3). Leaf colour keeps the grey the film
// grade makes of it (grey_weights of content/light/mood_tuning.tres) and takes the leaf hue; LeafGreen sets the globals,
// g_leaf_green is 0 by night, so night renders bit for bit as without this.

global uniform float g_leaf_green;   // 0 night, 1 full day
global uniform vec3 g_leaf_hue;      // linear colour direction of a leaf

const vec3 LEAF_GREY_WEIGHTS = vec3(0.04, 0.56, 0.40);

vec3 leaf_green(vec3 c, float amount) {
	float grey = dot(c, LEAF_GREY_WEIGHTS);
	vec3 green = g_leaf_hue * (grey / max(dot(g_leaf_hue, LEAF_GREY_WEIGHTS), 0.0001));
	return mix(c, green, clamp(amount * g_leaf_green, 0.0, 1.0));
}
