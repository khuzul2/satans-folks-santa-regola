extends TestCase
## VIS-29: the people's day look. Which body gets what, what the baked masks mark, and that the shader can only act by
## day, on people that are not the player, and never on a material without the switches.

const LIVING: Array[String] = ["en_villager", "en_villager_b", "en_villager_c", "en_villager_f", "en_villager_f_b", "en_watchman",
		"en_brigand", "en_brigand_b", "en_brigand_c", "en_elite_brigand", "en_penitent", "en_cross_bearer", "en_sister", "en_thrall"]
const DEAD: Array[String] = ["en_struck", "en_struck_b", "en_struck_c", "en_elite_struck", "en_revived", "en_revived_b", "en_revived_c",
		"en_elite_revived"]
const UNTOUCHED: Array[String] = ["en_demon", "en_demon_b", "en_shade", "en_shade_b"]


func _mat(id: String) -> ShaderMaterial:
	return load("res://assets/forged/materials/characters/mat_%s_skin.tres" % id) as ShaderMaterial


func _value(mat: ShaderMaterial, key: StringName) -> float:
	var v: Variant = mat.get_shader_parameter(key)
	if v == null:
		return 0.0
	var number: float = v
	return number


func _mask(id: String) -> Image:
	var v: Variant = _mat(id).get_shader_parameter(&"mask_tex")
	if not v is Texture2D:
		return null
	var tex: Texture2D = v
	var img: Image = tex.get_image()
	if img.is_compressed():
		img.decompress()
	return img


func test_the_living_are_warm_the_dead_cold_the_rest_as_painted() -> void:
	for id: String in LIVING:
		assert_almost(_value(_mat(id), &"day_warmth"), 1.0, 0.001, "%s lives" % id)
		assert_almost(_value(_mat(id), &"day_cloth"), 1.0, 0.001, "%s cloth" % id)
	for id: String in DEAD:
		assert_almost(_value(_mat(id), &"day_warmth"), -1.0, 0.001, "%s is cold" % id)
		assert_almost(_value(_mat(id), &"day_cloth"), 1.0, 0.001, "%s cloth" % id)
	for id: String in UNTOUCHED:
		assert_almost(_value(_mat(id), &"day_warmth"), 0.0, 0.001, "%s skin" % id)
		assert_almost(_value(_mat(id), &"day_cloth"), 0.0, 0.001, "%s cloth" % id)
	assert_almost(_value(_mat("en_straw_man"), &"day_warmth"), 0.0, 0.001, "straw has no warmth")


## The skin colour is a warm one and the leather a brown one, and both stay outside the red window: nothing of a person
## may compete with blood.
func test_the_chromas_are_warm_and_not_red() -> void:
	var mood: MoodTuning = load(MoodTuning.PATH) as MoodTuning
	for id: String in LIVING:
		for key: StringName in [&"day_skin_chroma", &"day_leather_chroma", &"day_brass_chroma"]:
			var v: Variant = _mat(id).get_shader_parameter(key)
			assert_not_null(v, "%s %s" % [id, key])
			if v == null:
				continue
			var c: Color = v
			assert_true(c.r > c.g and c.g > c.b, "%s %s is warm" % [id, key])
			assert_true(c.h * 360.0 > 18.0 and c.h * 360.0 < 50.0, "%s %s hue %.0f" % [id, key, c.h * 360.0])
			assert_almost(MoodGrade.red_mask(c, mood), 0.0, 0.0001, "%s %s is no red" % [id, key])


func test_the_masks_mark_skin_and_cloth_apart() -> void:
	for id: String in LIVING + DEAD:
		var img: Image = _mask(id)
		assert_not_null(img, "%s has a mask" % id)
		if img == null:
			continue
		assert_true(img.has_mipmaps(), "%s: the weave fades with distance" % id)
		var skin: int = 0
		var cloth: int = 0
		var both: int = 0
		for y: int in range(0, img.get_height(), 8):
			for x: int in range(0, img.get_width(), 8):
				var c: Color = img.get_pixel(x, y)
				skin += int(c.g > 0.75)
				cloth += int(c.r > 0.2)
				both += int(c.g > 0.75 and c.r > 0.2)
		assert_true(skin > 200, "%s skin texels %d" % [id, skin])
		assert_true(cloth > 1000, "%s cloth texels %d" % [id, cloth])
		assert_true(both < skin / 20, "%s: cloth and skin overlap in %d" % [id, both])


## Night, lantern light at night, the player's arms and every other material look as before: the whole of the new paint
## is weighted by the day clock, and the switches are off unless a material sets them.
func test_the_shader_acts_by_day_only_and_only_where_switched_on() -> void:
	var code: String = (load(SkinMaterial.SHADER_PATH) as Shader).code
	assert_true(code.contains("people_day(texture(mask_tex, UV), day_k * own,"), "weighted by the day clock")
	assert_true(code.contains("float own = float(v_cap < 0.5 && vm_params.x <= 0.0);"), "never the player's arms or a cut")
	assert_true(code.contains("uniform float day_cloth : hint_range(0.0, 1.0) = 0.0;"), "cloth off by default")
	assert_true(code.contains("uniform float day_warmth : hint_range(-1.0, 1.0) = 0.0;"), "warmth off by default")
	for file: String in DirAccess.get_files_at("res://assets/forged/materials/creatures"):
		if file.ends_with(".tres"):
			var mat: ShaderMaterial = load("res://assets/forged/materials/creatures/" + file) as ShaderMaterial
			assert_almost(_value(mat, &"day_cloth") + absf(_value(mat, &"day_warmth")), 0.0, 0.001, "%s is no person" % file)


func _image(mat: ShaderMaterial, key: StringName) -> Image:
	var v: Variant = mat.get_shader_parameter(key)
	if not v is Texture2D:
		return null
	var tex: Texture2D = v
	var img: Image = tex.get_image()
	if img.is_compressed():
		img.decompress()
	return img


## The wool is a step or two lighter than it was painted (the reference's mid grey): the middle cloth texel of a villager,
## times its tone step, against the same texel as painted. The pale linen and the dark undersleeve are steps of 1.
func test_the_cloth_is_raised_from_its_soot() -> void:
	for id: String in ["en_villager", "en_villager_b", "en_villager_c", "en_watchman", "en_brigand"]:
		var mask: Image = _image(_mat(id), &"mask_tex")
		var albedo: Image = _image(_mat(id), &"albedo_tex")
		assert_not_null(mask, "%s mask" % id)
		if mask == null or albedo == null:
			continue
		var painted: Array[float] = []
		var shown: Array[float] = []
		for y: int in range(0, albedo.get_height(), 8):
			for x: int in range(0, albedo.get_width(), 8):
				var m: Color = mask.get_pixel(x, y)
				if m.r < 0.1:
					continue
				var lum: float = albedo.get_pixel(x, y).srgb_to_linear().get_luminance()
				painted.append(lum)
				shown.append(lum * m.r * 4.0)
		painted.sort()
		shown.sort()
		var was: float = painted[painted.size() / 2]
		var now: float = shown[shown.size() / 2]
		assert_true(now > was * 1.25, "%s: cloth %.3f from %.3f" % [id, now, was])
		assert_true(now > 0.035 and now < 0.16, "%s: mid wool, neither soot nor linen: %.3f" % [id, now])
