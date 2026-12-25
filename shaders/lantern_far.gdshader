// lantern_far: the far point of the iron lanterns (VIS-24): a soft round card turned to the eye. It only adds its own
// light. The engine's fog would add the fog's colour over the whole quad (a pale oval in dawn fog), so the engine's fog
// is off and the card dims itself by the scene's depth fog and volumetric fog, which LanternFar hands it.
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.46, 0.14);
uniform float glow = 6.0;
uniform float level : hint_range(0.0, 1.0) = 1.0;    // NightLights' level: the lantern is lit
uniform vec2 fade_m = vec2(26.0, 50.0);              // fades in between these distances: the near look is the glass
uniform float fog_begin = 100.0;                     // the scene's depth fog (Environment), as the engine reckons it
uniform float fog_end = 200.0;
uniform float fog_curve = 1.0;
uniform float fog_density = 0.0;
uniform float air_density = 0.0;                     // the volumetric fog, per metre, over its length
uniform float air_length = 96.0;
uniform float fog_share = 1.0;                       // the glow that is left in fog weather (the gate's is lower there)

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float dist = length(VERTEX);
	float r = length(UV - 0.5) * 2.0;
	float disc = r < 0.55 ? mix(1.0, 0.8, r / 0.55) : mix(0.8, 0.0, clamp((r - 0.55) / 0.45, 0.0, 1.0));
	float depth_fog = fog_density * pow(smoothstep(fog_begin, fog_end, dist), fog_curve);
	float air = exp(-air_density * min(dist, air_length));
	float thick = 1.0 - smoothstep(1.2, 3.0, fog_begin);    // fog so near is fog weather; a clear dawn, rain at dusk and combat mist dim it a little too
	ALBEDO = color * glow * mix(1.0, fog_share, thick) * level * (1.0 - depth_fog) * air;
	ALPHA = disc * smoothstep(fade_m.x, fade_m.y, dist);
}
