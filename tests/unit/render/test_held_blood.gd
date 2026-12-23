extends TestCase
## VIS-26: blood on held steel must read red through the black-and-white grade, never grey, black, copper or bright paint.
## Capture-free: the shader's held colours, lit by the light measured on a held blade, then graded.

const INC: String = "res://shaders/inc/blood.gdshaderinc"
## Light on a held blade, linear, per condition: the colour of the light times the exposure measured on the axe head
## (screen red over the stain's own red, captures of 2026-12-23).
const LIGHTS: Dictionary = {
	"overcast day": Color(0.28, 0.30, 0.30), "night": Color(0.16, 0.17, 0.19),
	"lantern": Color(2.8, 1.75, 0.9), "inn hearth": Color(0.14, 0.12, 0.10),
}
const NIGHT: Array[String] = ["night", "lantern", "inn hearth"]
const GLOSS: float = 0.04      # the share of the light that a dielectric of specular 0.5 sends straight back to the eye


func test_fresh_blood_on_held_steel_is_dark_red_in_every_light() -> void:
	var code: String = FileAccess.get_file_as_string(INC)
	var spec: float = _float(code, "blood_held_specular")
	for key: String in ["blood_held_color", "blood_held_deep_color"]:
		var albedo: Color = _colour(code, key)
		for light: String in LIGHTS:
			var out: Color = _on_screen(albedo, spec, light)
			var hue: float = out.h * 360.0
			assert_true(hue <= 12.0 or hue >= 348.0, "%s, %s: red, hue %.0f (%s)" % [key, light, hue, out.to_html(false)])
			assert_true(out.s >= 0.7, "%s, %s: not grey, saturation %.2f" % [key, light, out.s])
			assert_true(out.v >= 0.06, "%s, %s: not a black hole, value %.2f" % [key, light, out.v])
			assert_true(out.v <= (0.62 if light == "lantern" else 0.3), "%s, %s: not bright paint, value %.2f" % [key, light, out.v])


func test_dried_blood_on_held_steel_is_darker_and_still_not_dirt() -> void:
	var code: String = FileAccess.get_file_as_string(INC)
	var spec: float = _float(code, "blood_held_specular_dry")
	for pair: Array in [["blood_held_dry_color", "blood_held_color"], ["blood_held_dry_deep_color", "blood_held_deep_color"]]:
		var dry_key: String = pair[0]
		var wet_key: String = pair[1]
		var dry: Color = _colour(code, dry_key)
		var wet: Color = _colour(code, wet_key)
		for light: String in LIGHTS:
			var out: Color = _on_screen(dry, spec, light)
			assert_true(out.v < _on_screen(wet, _float(code, "blood_held_specular"), light).v, "%s, %s: darker than fresh" % [dry_key, light])
			if out.v < 0.05:
				continue          # brown-black in the dark: no hue left to judge
			var hue: float = out.h * 360.0
			assert_true(hue <= 16.0 or hue >= 340.0, "%s, %s: maroon, hue %.0f (%s)" % [dry_key, light, hue, out.to_html(false)])
			assert_true(out.s >= 0.4, "%s, %s: told from dirt, saturation %.2f" % [dry_key, light, out.s])


## The held branch puts the colour in place of the steel: what stays of the steel under a stain is what turned it grey.
func test_the_stain_replaces_the_steel_under_it() -> void:
	var code: String = FileAccess.get_file_as_string(INC)
	assert_true(code.contains("mix(blood_held_dry_color, blood_held_dry_deep_color, deep), dd), held_cov);"), "full cover")


## The world shader's light() takes the engine's specular and part of a lamp away from held blood (the first showed as copper).
func test_the_world_shader_dulls_lamps_on_held_blood() -> void:
	var code: String = FileAccess.get_file_as_string("res://shaders/master_world.gdshader")
	assert_true(code.contains("v_held_blood = blood_cov * step(0.0001, blood_zone.y);"), "held pieces only")
	assert_true(code.contains("LIGHT_COLOR * mix(1.0, blood_held_lamp, v_held_blood)"), "a lamp is dulled")
	assert_true(code.contains("SPECULAR_AMOUNT * (1.0 - v_held_blood)"), "no engine sheen")


func _on_screen(albedo: Color, spec: float, light: String) -> Color:
	var lamp: Color = LIGHTS[light]
	var a: Color = albedo.srgb_to_linear()
	var gloss: float = GLOSS * spec * 2.0
	if light == "lantern":
		lamp *= _float(FileAccess.get_file_as_string(INC), "blood_held_lamp")
	var lin: Color = Color(minf((a.r + gloss) * lamp.r, 1.0), minf((a.g + gloss) * lamp.g, 1.0), minf((a.b + gloss) * lamp.b, 1.0))
	var t: MoodTuning = load(MoodTuning.PATH) as MoodTuning
	return MoodGrade.grade(lin.linear_to_srgb(), 1.0 if NIGHT.has(light) else 0.0, t)


func _colour(code: String, key: String) -> Color:
	var m: RegExMatch = RegEx.create_from_string("uniform vec3 " + key + "\\b[^=;]*=\\s*vec3\\(([^)]*)\\)").search(code)
	assert_not_null(m, key + " in the shader")
	if m == null:
		return Color.BLACK
	var n: PackedStringArray = m.get_string(1).split(",")
	return Color(n[0].to_float(), n[1].to_float(), n[2].to_float())


func _float(code: String, key: String) -> float:
	var m: RegExMatch = RegEx.create_from_string("uniform float " + key + "\\b[^=;]*=\\s*([0-9.]+)").search(code)
	assert_not_null(m, key + " in the shader")
	return 1.0 if m == null else m.get_string(1).to_float()
