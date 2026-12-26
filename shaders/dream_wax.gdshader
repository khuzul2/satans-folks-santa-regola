// Dream candle wax: lit like any surface, with the faint warmth of its own flame through it. MultiMesh custom
// data (DreamCandles): y = 1 burning .. 0 out (the warmth goes with the flame).
shader_type spatial;

uniform vec3 wax_color : source_color = vec3(0.80, 0.70, 0.55);
uniform vec3 warmth : source_color = vec3(1.0, 0.45, 0.15);
uniform float warmth_energy = 0.22;

varying float v_lit;

void vertex() {
	v_lit = INSTANCE_CUSTOM.y;
}

void fragment() {
	ALBEDO = wax_color;
	ROUGHNESS = 0.45;
	EMISSION = warmth * warmth_energy * v_lit;
}
