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


## The mouth round the coals is soot: black, unlit by the lamp before it, a ragged edge onto the stones.
func test_the_mouth_round_the_coals_is_soot() -> void:
	var code: String = (load(FORGE) as ShaderMaterial).shader.code
	assert_true(code.contains("SPECULAR = 0.0;") and code.contains("ALBEDO = vec3(0.0015);"), "nothing for the lamp to light")
	assert_true(code.contains("soot_width") and code.contains("discard;"), "a ragged edge")

