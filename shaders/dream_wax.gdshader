// Dream candle wax: lit like any surface, with the faint warmth of its own flame through it. MultiMesh custom
// data (DreamCandles): y = 1 burning .. 0 out (the warmth goes with the flame).
shader_type spatial;

uniform vec3 wax_color : source_color = vec3(0.80, 0.70, 0.55);
uniform vec3 warmth : source_color = vec3(1.0, 0.45, 0.15);
uniform float warmth_energy = 0.22;

varying float v_lit;
varying float v_up;

void vertex() {
	v_lit = INSTANCE_CUSTOM.y;
	v_up = VERTEX.y;                            // the candle is built 1 m tall
	// a MultiMesh turns normals with the plain matrix, which is wrong for a thin tall scale (the lip came out dark)
	NORMAL /= vec3(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz),
			dot(MODEL_MATRIX[2].xyz, MODEL_MATRIX[2].xyz));
	NORMAL = normalize(NORMAL);
}

void fragment() {
	ALBEDO = wax_color;
	ROUGHNESS = 0.45;
	EMISSION = warmth * warmth_energy * v_lit * mix(0.5, 3.0, v_up * v_up);   // the wax glows under its flame
}
