// viewmodel_cord: a plain lit colour for the thin things the hands hold that have no kit material (a bowstring), drawn through the viewmodel
// projection like everything else the arms carry (inc/viewmodel.gdshaderinc). FpRig swaps a held StandardMaterial3D for it.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// P3-V: one mesh can carry this shader and master_world (the bow's arrow), and both read one set of instance values by slot, which goes by the order of
// declaration. These two are declared only to hold the slots master_world gives them (the blood include comes first there), so that vm_params lands in its slot.
instance uniform float blood_amount : hint_range(0.0, 1.0) = 0.0;
instance uniform float blood_dry : hint_range(0.0, 1.0) = 0.0;
#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"

uniform vec4 color : source_color = vec4(0.78, 0.72, 0.58, 1.0);

void vertex() {
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}

void fragment() {
	ALBEDO = color.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
