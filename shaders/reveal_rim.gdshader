shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// LOOK-8, "The reveal": the thin cold rim of the moonshaft on the figure that stands in it (a material_overlay while it is held). Only the
// edges that turn toward the light get it (shoulder, crown, one hand); what faces the player stays black. A body's own albedo is far too
// dark for the light alone to draw that edge.

uniform vec3 light_pos = vec3(0.0, 5.0, 0.0);        // world
uniform vec3 rim_color : source_color = vec3(0.56, 0.68, 0.95);
uniform float level = 0.0;                           // 0..1, the reveal's fade
uniform float strength = 0.3;
uniform float rim_power = 2.5;                       // higher = a thinner edge

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_light = normalize(light_pos - world_pos);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	float lit = smoothstep(-0.15, 0.55, dot(world_normal, to_light));
	ALBEDO = rim_color * edge * lit * strength * level;
}
