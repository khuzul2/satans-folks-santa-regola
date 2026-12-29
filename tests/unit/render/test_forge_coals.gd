extends TestCase
## VIS-24: the forge mouth is a bed of coals. A guard against the white rectangle coming back: the coals are switched on
## and weak enough to stay orange (the grade greys whatever passes orange), and it burns day and night without a dawn.

const FORGE: String = "res://scenes/world/buildings/forge_glow.tres"


static func _value(mat: ShaderMaterial, name: StringName) -> float:
	var v: Variant = mat.get_shader_parameter(name)
	return v if v is float else -1.0


func test_the_forge_mouth_is_coals_not_a_white_pane() -> void:
	var mat: ShaderMaterial = load(FORGE) as ShaderMaterial
	assert_almost(_value(mat, &"coals"), 1.0, 0.001, "a bed of coals")
	var energy: float = _value(mat, &"glow_energy")
	assert_true(energy > 1.0 and energy <= 4.0, "glowing, never burnt out: %.1f" % energy)
	assert_almost(_value(mat, &"always_on"), 1.0, 0.001, "it burns day and night")
	assert_almost(_value(mat, &"dawn_boost"), 0.0, 0.001, "and takes no dawn")


## Between the glowing seams the charcoal is black, whatever lamp hangs over the bed, and it takes its glow from how the pieces lie.
func test_the_charcoal_is_black_and_glows_between_its_pieces() -> void:
	var code: String = (load(FORGE) as ShaderMaterial).shader.code
	assert_true(code.contains("SPECULAR = 0.0;") and code.contains("ALBEDO = vec3(0.0015);"), "nothing for the lamp to light")
	var bed: Mesh = VillageProps.mesh_for_name("forge_coals")
	assert_eq(bed.surface_get_material(0).resource_path, FORGE, "the bed wears the glow")
	var seams: PackedColorArray = bed.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var dark: int = 0
	var deep: int = 0
	for c: Color in seams:
		dark += int(c.r < 0.2)
		deep += int(c.r > 0.6)
	assert_true(dark > seams.size() / 10 and deep > seams.size() / 10, "tops and seams: %d dark, %d deep of %d" % [dark, deep, seams.size()])
