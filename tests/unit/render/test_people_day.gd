extends TestCase
## VIS-29: the people's day look. Which body gets what, what the baked masks mark, and what reaches the screen: `_paint`
## is master_skin's people_day line for line (a headless run draws nothing), and its result goes through the real grade.
## The light on a figure is taken from captures: a lit or shaded surface shows a display value V, its channel ratios a
## little closer together than the albedo's (LIGHT_RATIO, the tonemap).

const LIGHT_RATIO: float = 0.9
const BRASS: float = 0.5
## Leather as the captures show it: the lit picture spreads its channels wider than LIGHT_RATIO says (a brigand's sash
## measured 0.53 before the grade, from a chroma of 0.43), so its test takes the measured ratio.
const LEATHER_RATIO: float = 1.35
## Linear light on the lit side of a face at noon (the captures show the median face at about half of it).
const NOON_LIGHT: float = 0.4
const BELT_PAINT: Color = Color(0.009, 0.006, 0.004)
const BRIGAND_BELT: String = "#3A2A1B"   # skin_materials.json, the brigands' leather

const LIVING: Array[String] = ["en_villager", "en_villager_b", "en_villager_c", "en_villager_f", "en_villager_f_b", "en_watchman",
		"en_brigand", "en_brigand_b", "en_brigand_c", "en_elite_brigand", "en_penitent", "en_cross_bearer", "en_thrall"]
const PALE: String = "en_sister"        # alive, and far less warm: she is pale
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
	var pale: float = _value(_mat(PALE), &"day_warmth")
	assert_true(pale > 0.0 and pale <= 0.3, "the Sister is pale: %.2f" % pale)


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
		var albedo: Image = _image(_mat(id), &"albedo_tex")
		assert_eq(img.get_width() * 2, albedo.get_width(), "%s: half the albedo's size" % id)
		var stride: int = img.get_width() / 128
		var skin: int = 0
		var cloth: int = 0
		var both: int = 0
		for y: int in range(0, img.get_height(), stride):
			for x: int in range(0, img.get_width(), stride):
				var c: Color = img.get_pixel(x, y)
				skin += int(c.g > 0.75)
				cloth += int(c.r > 0.12)
				both += int(c.g > 0.75 and c.r > 0.12)
		assert_true(skin > 200, "%s skin texels %d" % [id, skin])
		assert_true(cloth > 1000, "%s cloth texels %d" % [id, cloth])
		assert_true(both < skin / 20, "%s: cloth and skin overlap in %d" % [id, both])


## Night, lantern light at night, the player's arms and every other material look as before: the whole of the new paint
## is weighted by the day clock, and the switches are off unless a material sets them.
func test_the_shader_acts_by_day_only_and_only_where_switched_on() -> void:
	var code: String = (load(SkinMaterial.SHADER_PATH) as Shader).code
	assert_true(code.contains("if ((vm_params.x <= 0.0 || own_arms) && (day_cloth > 0.0 || day_warmth != 0.0) && people_day_factor(g_time_of_day) > 0.0) {"),
			"no mask read where it is off: things held in the hand, a body without a switch, the night")
	assert_true(code.contains("uniform bool own_arms = false;"), "only the player's arms say that they are a person though they are held up close")
	assert_true(code.contains("float day = people_day_factor(g_time_of_day) * float(v_cap < 0.5);"), "weighted by its own day fade")
	# two reads, each behind its own gate: the day branch, and the skin sheen of the living up close (test_skin_sheen)
	assert_eq(code.count("texture(mask_tex"), 2, "the mask is read in those two branches only")
	assert_true(code.contains("if (face_near > 0.0) {\n\t\tvec4 kind = texture(mask_tex, UV);"), "the sheen's read is gated")
	assert_true(code.find("texture(mask_tex") > code.find("people_day_factor(g_time_of_day) > 0.0) {"), "read in that branch only")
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
## The art review's band (screen value by day .13-.22, the darkest person still 1.3 times the dark grass) and one grey per
## person: in one shared mid grey six people read as one, and the faces no longer led.
func test_the_cloth_is_raised_from_its_soot() -> void:
	var tones: Dictionary = {}
	for id: String in ["en_villager", "en_villager_b", "en_villager_c", "en_villager_f", "en_villager_f_b", "en_watchman",
			"en_brigand", "en_brigand_b", "en_brigand_c"]:
		var mat: ShaderMaterial = _mat(id)                 # held: unreferenced, it would load again for every sample
		var gain: float = _value(mat, &"day_cloth_gain")
		var mask: Image = _image(mat, &"mask_tex")
		var albedo: Image = _image(mat, &"albedo_tex")
		assert_not_null(mask, "%s mask" % id)
		if mask == null or albedo == null:
			continue
		var ratio: int = albedo.get_width() / mask.get_width()
		var painted: Array[float] = []
		var shown: Array[float] = []
		for y: int in range(0, albedo.get_height(), 8):
			for x: int in range(0, albedo.get_width(), 8):
				var m: Color = mask.get_pixel(x / ratio, y / ratio)
				if m.r < 0.15:
					continue
				var lum: float = albedo.get_pixel(x, y).srgb_to_linear().get_luminance()
				painted.append(lum)
				shown.append(lum * m.r * 6.0 * gain)
		painted.sort()
		shown.sort()
		var was: float = painted[painted.size() / 2]
		var now: float = shown[shown.size() / 2]
		tones[id] = now
		assert_true(now > was * 1.25, "%s: cloth %.3f from %.3f" % [id, now, was])
		assert_true(now > 0.04 and now < 0.11, "%s: wool, neither soot nor linen: %.3f" % [id, now])
		for light: float in [0.25, 0.4]:
			var screen: Color = MoodGrade.grade_outside(Color(now * light, now * light, now * light).linear_to_srgb(), 0.0, _mood())
			assert_true(screen.v > (0.1 if light < 0.3 else 0.13) and screen.v < (0.17 if light < 0.3 else 0.22),
					"%s: wool on screen %.3f at %.2f" % [id, screen.v, light])
			assert_true(screen.s > 0.06 and screen.s < 0.1, "%s: cool grey %.3f" % [id, screen.s])
	if tones.size() == 9:
		var darkest: float = tones["en_watchman"]
		var palest: float = tones["en_villager_c"]
		assert_true(palest > darkest * 1.2, "own greys, the watchman the darkest: %s" % tones)
		for id: String in tones:                        # nobody clearly darker than the watchman, the brigands included
			var mine: float = tones[id]
			assert_true(mine >= darkest * 0.95, "%s: %.4f against the watchman's %.4f" % [id, mine, darkest])


## A lamp by day takes a smaller share of a stain (blood_day_lamp), or the blood reads as flat red paint. Outside the day
## window there is no day blood, so the share stays exactly 1.
func test_a_lamp_by_day_is_damped_on_a_stain_and_nowhere_else() -> void:
	var code: String = _code()
	assert_true(code.contains("uniform float blood_day_lamp : hint_range(0.0, 1.0) = 0.3;"), "a share under one")
	assert_true(code.contains("float day_blood = 0.0;"), "no day blood unless the day branch sets it")
	assert_true(code.contains("float red_here = blood_cov * day_blood;"), "only a stain in day colours")
	assert_true(code.contains("v_blood_lamp = 1.0;\n\tif (red_here > 0.0) {"), "exactly 1 wherever there is none")
	assert_true(code.contains("v_blood_lamp = mix(1.0, blood_day_lamp * weave * weave * (1.0 + grain * 1.6), red_here);"), "the share")
	assert_true(code.contains("skin_day_lamp_grey) * v_blood_lamp;"), "taken from the lamp's light")
	assert_eq(code.count("* v_blood_lamp"), 1, "lamps only, not sun or moon")
	for hour: float in [19.0, 21.0, 0.0, 3.0, 5.2]:             # people_day_factor, the shader's
		assert_eq(smoothstep(5.2, 7.5, hour) * (1.0 - smoothstep(17.5, 19.0, hour)), 0.0, "no day blood at %.1f" % hour)


## The skin is the brightest thing of a living person: lifted well over the wool, the hands without any cloth paint.
func test_living_skin_is_lifted_over_the_wool() -> void:
	var mat: ShaderMaterial = _mat("en_villager")
	var skin: Color = _paint(mat, SKIN_PAINT, SKIN_CLS, 1.0, 1)
	assert_true(_grade_grey(skin) > _grade_grey(SKIN_PAINT) * 1.6, "face %.3f" % _grade_grey(skin))
	var wool: float = 0.135 * _value(mat, &"day_cloth_gain")
	assert_true(_grade_grey(skin) > wool * 1.15, "face %.3f over wool %.3f" % [_grade_grey(skin), wool])
	var fleck: Color = Color(0.05, 0.05, 0.05)
	assert_true(_paint(mat, fleck, CLOTH_CLS, 1.0, 5).r > _paint(mat, fleck, CLOTH_CLS, 1.0, 5).b, "a fleck on a hand is skin")


func _mood() -> MoodTuning:
	return load(MoodTuning.PATH) as MoodTuning


func _code() -> String:
	return (load(SkinMaterial.SHADER_PATH) as Shader).code


## A colour parameter as the shader gets it: source_color, so linear.
func _linear(mat: ShaderMaterial, key: StringName) -> Color:
	var v: Variant = mat.get_shader_parameter(key)
	var c: Color = v
	return c.srgb_to_linear()


func _grade_grey(c: Color) -> float:
	var w: Vector3 = _mood().grey_weights
	return c.r * w.x + c.g * w.y + c.b * w.z


func _hued(c: Color, chroma: Color) -> Color:
	var k: float = _grade_grey(c) / maxf(_grade_grey(chroma), 0.0001)
	return Color(chroma.r * k, chroma.g * k, chroma.b * k)


## GLSL's step(), which GDScript has not.
func _step(edge: float, x: float) -> float:
	return 1.0 if x >= edge else 0.0


func _red_paint(c: Color) -> float:
	var hi: float = maxf(c.r, maxf(c.g, c.b))
	var span: float = hi - minf(c.r, minf(c.g, c.b))
	return _step(hi, c.r) * smoothstep(0.62, 0.75, span / maxf(hi, 0.0001)) * _step(c.g, c.b * 1.6 + 0.004)


## A parameter the material may leave at the shader's default.
func _value_or(mat: ShaderMaterial, key: StringName, fallback: float) -> float:
	return fallback if mat.get_shader_parameter(key) == null else _value(mat, key)


func _day(hour: float) -> float:
	return smoothstep(5.2, 7.5, hour) * (1.0 - smoothstep(17.5, 19.0, hour))


## master_skin's skin_like, for the older day lift of bare skin.
func _skin_like(linear: Color) -> float:
	var c: Vector3 = Vector3(pow(linear.r, 1.0 / 2.2), pow(linear.g, 1.0 / 2.2), pow(linear.b, 1.0 / 2.2))
	var hi: float = maxf(c.x, maxf(c.y, c.z))
	var span: float = hi - minf(c.x, minf(c.y, c.z))
	if hi <= 0.0 or c.x < c.y or c.y < c.z:
		return 0.0
	var hue: float = 60.0 * (c.y - c.z) / maxf(span, 0.0001)
	var sat: float = span / hi
	return smoothstep(8.0, 14.0, hue) * (1.0 - smoothstep(36.0, 42.0, hue)) \
			* smoothstep(0.17, 0.23, sat) * (1.0 - smoothstep(0.58, 0.64, sat))


## master_skin's fragment for a person: the x1.7 lift of bare skin, then people_day. `cls` is a mask texel, `albedo`
## linear; `turn` 1 - |N.V| and `calm` the blotch correction, as the shader has them.
func _paint(mat: ShaderMaterial, albedo: Color, cls: Color, day: float, part: int, turn: float = 0.0,
		calm: float = 1.0) -> Color:
	if part == 1 or part == 5 or part == 8:
		var more: float = lerpf(1.0, _value_or(mat, &"skin_day_gain", 1.7), day * _skin_like(albedo))
		albedo = Color(albedo.r * more, albedo.g * more, albedo.b * more)
	var tint_v: Variant = mat.get_shader_parameter(&"tint")
	var tint: Color = Color.WHITE
	if tint_v != null:
		tint = tint_v
	var given: float = _value(mat, &"day_warmth")
	var warmth: float = given if (tint.r > 0.99 and tint.g > 0.99 and tint.b > 0.99) else -absf(given)
	var living: bool = warmth >= 0.001
	var keep: float = 1.0 - _red_paint(albedo)
	var grey: float = _grade_grey(albedo)
	var hand: bool = part == 5 or part == 8
	var cloth: float = 0.0 if hand else smoothstep(0.02, 0.12, cls.r) * _value(mat, &"day_cloth") * day * keep
	if cloth > 0.0:
		var felt: float = grey * maxf(cls.r * 6.0, 0.7) * _value(mat, &"day_cloth_gain") * (cls.a * 2.0) \
				* (1.0 + _value(mat, &"day_nap_rim") * turn * turn * turn) * calm
		albedo = albedo.lerp(Color(felt, felt, felt), cloth)
	var flecks: float = 1.0 if hand and warmth > 0.0 and cls.r >= 0.02 else 0.0
	var skin: float = smoothstep(0.25, 0.75, maxf(cls.g, flecks)) * day * keep * absf(warmth)
	if warmth > 0.0 and (part == 5 or part == 8):
		skin *= 0.75
	var flat: float = _grade_grey(albedo)
	var goal: Color = Color(flat, flat, flat)
	if warmth > 0.0:
		goal = _hued(albedo, _linear(mat, &"day_skin_chroma"))
		var lift: float = _value_or(mat, &"day_skin_gain", 1.0)
		var top: float = _value_or(mat, &"day_skin_top", 0.62)
		var x: float = maxf(maxf(goal.r, maxf(goal.g, goal.b)) * lift, 0.0001)
		var eased: float = x / pow(1.0 + pow(x / top, 4.0), 0.25)
		var k: float = lift * maxf(eased, minf(x / lift, 1.0)) / x
		goal = Color(goal.r * k, goal.g * k, goal.b * k)
	albedo = albedo.lerp(Color(minf(goal.r, 1.0), minf(goal.g, 1.0), minf(goal.b, 1.0)), skin)
	var brass: float = smoothstep(0.25, 0.45, cls.b) * (1.0 - smoothstep(0.55, 0.75, cls.b))
	var leather: float = smoothstep(0.55, 0.85, cls.b)
	if leather > 0.0 and living:
		var dull: float = maxf(_grade_grey(albedo), 0.0001)
		var up: float = dull * _value_or(mat, &"day_leather_gain", 6.0)
		var tone: float = maxf(up / sqrt(1.0 + pow(up / _value_or(mat, &"day_leather_top", 0.055), 2.0)), dull)
		var hide: Color = _hued(albedo, _linear(mat, &"day_leather_chroma"))
		var k: float = tone / dull
		albedo = albedo.lerp(Color(hide.r * k, hide.g * k, hide.b * k), leather * _value(mat, &"day_cloth") * day * keep)
	if brass > 0.0 and living and not (hand or part == 4 or part == 7):
		albedo = albedo.lerp(_hued(albedo, _linear(mat, &"day_brass_chroma")), brass * day)
	return albedo


## What the screen shows of a surface of this albedo at display value `value`.
func _screen(albedo: Color, value: float, ratio: float = LIGHT_RATIO) -> Color:
	var hi: float = maxf(albedo.r, maxf(albedo.g, albedo.b))
	var top: float = Color(value, value, value).srgb_to_linear().r
	var lit: Color = Color(pow(albedo.r / hi, ratio) * top, pow(albedo.g / hi, ratio) * top, pow(albedo.b / hi, ratio) * top)
	return MoodGrade.grade_outside(lit.linear_to_srgb(), 0.0, _mood())


const SKIN_PAINT: Color = Color(0.15, 0.09, 0.06)
const SKIN_CLS: Color = Color(0.0, 1.0, 0.0, 0.5)
const CLOTH_CLS: Color = Color(0.3, 0.0, 0.0, 0.5)
const LEATHER_CLS: Color = Color(0.0, 0.0, 1.0, 0.5)
const BRASS_CLS: Color = Color(0.0, 0.0, BRASS, 0.5)


func test_day_zero_gives_exactly_the_old_albedo() -> void:
	for hour: float in [19.0, 20.0, 23.0, 0.0, 3.0, 5.2]:
		assert_eq(_day(hour), 0.0, "no day at %.1f" % hour)
	assert_almost(_day(12.0), 1.0, 0.0001, "noon")
	for id: String in ["en_villager", "en_struck", "en_sister", "en_straw_man"]:
		for cls: Color in [SKIN_CLS, CLOTH_CLS, LEATHER_CLS, BRASS_CLS]:
			assert_eq(_paint(_mat(id), SKIN_PAINT, cls, 0.0, 1), SKIN_PAINT, "%s %s" % [id, cls])


## Living skin: hue 30 to 45 and saturation 0.10 to 0.15 from the shaded to the fully lit side; the hands less.
func test_living_skin_on_screen() -> void:
	for id: String in ["en_villager", "en_watchman", "en_brigand"]:
		var face: Color = _paint(_mat(id), SKIN_PAINT, SKIN_CLS, 1.0, 1)
		for value: float in [0.28, 0.32, 0.38, 0.5, 0.55]:
			var out: Color = _screen(face, value)
			assert_true(out.h * 360.0 >= 30.0 and out.h * 360.0 <= 45.0, "%s face hue %.0f at %.2f" % [id, out.h * 360.0, value])
			assert_true(out.s >= 0.1 and out.s <= 0.15, "%s face saturation %.3f at %.2f" % [id, out.s, value])
		var hand: Color = _paint(_mat(id), SKIN_PAINT, SKIN_CLS, 1.0, 5)
		assert_true(_screen(hand, 0.34).s < _screen(face, 0.34).s, "%s: hands less than the face" % id)


func test_leather_and_brass_on_screen() -> void:
	var mat: ShaderMaterial = _mat("en_villager")
	# below about 0.25 the grade takes a dim warm colour away whatever the paint, so only the upper bound holds there
	for id: String in ["en_villager", "en_brigand", "en_brigand_b", "en_elite_brigand"]:
		for paint: Color in [BELT_PAINT, Color(BRIGAND_BELT).srgb_to_linear()]:
			var belt: Color = _paint(_mat(id), paint, LEATHER_CLS, 1.0, 0)
			# the middle wool texel of a body lies at 0.07 to 0.09
			assert_true(_grade_grey(belt) > _grade_grey(paint) and _grade_grey(belt) < 0.06,
					"%s: belt %.3f under the wool" % [id, _grade_grey(belt)])
			for value: float in [0.18, 0.2, 0.24, 0.28, 0.3, 0.32, 0.38, 0.4]:
				var out: Color = _screen(belt, value, LEATHER_RATIO)
				assert_true(out.s <= 0.19, "%s leather saturation %.3f at %.2f" % [id, out.s, value])
				if value >= 0.28:
					assert_true(out.s >= 0.11, "%s leather saturation %.3f at %.2f" % [id, out.s, value])
					assert_true(out.h * 360.0 >= 35.0 and out.h * 360.0 <= 50.0, "%s leather hue %.0f at %.2f" % [id, out.h * 360.0, value])
	# the dead and the straw man keep their straps as painted
	for id: String in DEAD + ["en_straw_man"]:
		for paint: Color in [BELT_PAINT, Color(BRIGAND_BELT).srgb_to_linear()]:
			assert_eq(_paint(_mat(id), paint, LEATHER_CLS, 1.0, 0), paint, "%s strap" % id)
	var buckle: Color = _paint(mat, Color(0.04, 0.04, 0.035), BRASS_CLS, 1.0, 0)
	for value: float in [0.3, 0.4]:
		var out: Color = _screen(buckle, value)
		assert_true(out.h * 360.0 >= 50.0 and out.h * 360.0 <= 80.0, "brass hue %.0f" % (out.h * 360.0))
		assert_true(out.s > 0.08 and out.s <= 0.15, "brass saturation %.3f" % out.s)


func test_a_lifted_face_stays_under_the_fire_window() -> void:
	# the brightest skin paint there is (the penitent's) with both lifts, at noon
	for id: String in ["en_penitent", "en_cross_bearer", "en_villager"]:
		var face: Color = _paint(_mat(id), Color(0.25, 0.15, 0.1), SKIN_CLS, 1.0, 1)
		var lit: Color = Color(face.r * NOON_LIGHT, face.g * NOON_LIGHT, face.b * NOON_LIGHT).linear_to_srgb()
		assert_true(maxf(lit.r, maxf(lit.g, lit.b)) <= 0.55, "%s: %.3f" % [id, maxf(lit.r, maxf(lit.g, lit.b))])
	# the cap leaves the common face alone
	var mat: ShaderMaterial = _mat("en_villager")
	var open: ShaderMaterial = SkinMaterial.make({})
	for key: StringName in [&"day_warmth", &"day_skin_chroma", &"day_skin_gain"]:
		open.set_shader_parameter(key, mat.get_shader_parameter(key))
	open.set_shader_parameter(&"day_cloth", 0.0)
	open.set_shader_parameter(&"day_skin_top", 1.0)
	var common: Color = Color(0.098, 0.063, 0.045)
	assert_true(_paint(mat, common, SKIN_CLS, 1.0, 1).r > _paint(open, common, SKIN_CLS, 1.0, 1).r * 0.93, "median face kept")


## The Sister's habit is darkened by a lower gain, so its weave and folds stay.
func test_the_sisters_habit_keeps_its_weave() -> void:
	assert_true(_value(_mat(PALE), &"day_cloth_gain") < 0.8, "dark habit")
	var mask: Image = _image(_mat(PALE), &"mask_tex")
	var albedo: Image = _image(_mat(PALE), &"albedo_tex")
	var felt: Array[float] = []
	var ratio: int = albedo.get_width() / mask.get_width()
	for y: int in range(0, albedo.get_height(), 8):
		for x: int in range(0, albedo.get_width(), 8):
			var cls: Color = mask.get_pixel(x / ratio, y / ratio)
			if cls.r >= 0.15:
				var paint: Color = albedo.get_pixel(x, y).srgb_to_linear()
				felt.append(_grade_grey(_paint(_mat(PALE), paint, cls, 1.0, 0)))
	felt.sort()
	var low: float = felt[felt.size() / 4]
	var high: float = felt[felt.size() * 9 / 10]
	assert_true(high > low * 2.0 and high < 0.04, "weave and folds kept, still dark: %.4f %.4f" % [low, high])


func test_the_nap_rim_and_the_blotch_correction_reach_the_wool() -> void:
	var mat: ShaderMaterial = _mat("en_villager")
	var paint: Color = Color(0.03, 0.028, 0.026)
	var flat: float = _paint(mat, paint, CLOTH_CLS, 1.0, 0).g
	var turned: float = _paint(mat, paint, CLOTH_CLS, 1.0, 0, 1.0).g
	assert_almost(turned / flat, 1.0 + _value(mat, &"day_nap_rim"), 0.01, "the rim where the cloth turns away")


func test_the_blotch_correction_scales_the_wool_only() -> void:
	var mat: ShaderMaterial = _mat("en_villager")
	var paint: Color = Color(0.03, 0.028, 0.026)
	var flat: float = _paint(mat, paint, CLOTH_CLS, 1.0, 0).g
	assert_almost(_paint(mat, paint, CLOTH_CLS, 1.0, 0, 0.0, 1.2).g / flat, 1.2, 0.01, "the wool takes it")
	assert_eq(_paint(mat, SKIN_PAINT, SKIN_CLS, 1.0, 1, 0.0, 1.2), _paint(mat, SKIN_PAINT, SKIN_CLS, 1.0, 1), "not the skin")


func test_the_dead_the_greyed_the_red_and_the_pale() -> void:
	var dead: Color = _screen(_paint(_mat("en_struck"), SKIN_PAINT, SKIN_CLS, 1.0, 1), 0.34)
	assert_true(dead.s < 0.1 and dead.h * 360.0 > 120.0, "the Struck stay cold: %.0f %.3f" % [dead.h * 360.0, dead.s])
	# arch_fodder_proto's tint: it stands in for the Struck. A material of its own: duplicate() empties the loaded one in a
	# headless run
	var greyed: ShaderMaterial = SkinMaterial.make({&"tint": Color(0.38, 0.62, 0.5, 1.0)})
	for key: StringName in [&"day_cloth", &"day_warmth", &"day_skin_chroma"]:
		greyed.set_shader_parameter(key, _mat("en_villager").get_shader_parameter(key))
	var stand_in: Color = _screen(_paint(greyed, SKIN_PAINT, SKIN_CLS, 1.0, 1), 0.34)
	assert_true(stand_in.s < 0.1, "a greyed body is cold: %.3f" % stand_in.s)
	var lash: Color = Color(0.2, 0.01, 0.012)
	assert_eq(_paint(_mat("en_penitent"), lash, SKIN_CLS, 1.0, 1), lash, "red paint stays")
	var pale: Color = _paint(_mat(PALE), Color(0.47, 0.45, 0.45), SKIN_CLS, 1.0, 1)
	assert_true(pale.r <= 1.0 and pale.g <= 1.0 and pale.b <= 1.0, "pale skin stays a colour: %s" % pale)
	assert_true(_screen(pale, 0.5).s < 0.12, "and pale: %.3f" % _screen(pale, 0.5).s)


## The numbers that live in two places say the same.
func test_shader_mask_bake_and_tuning_agree() -> void:
	var code: String = _code()
	var w: Vector3 = _mood().grey_weights
	assert_true(code.contains("const vec3 GREY_W = vec3(%.2f, %.2f, %.2f);" % [w.x, w.y, w.z]), "the grade's grey weights")
	var bake: String = FileAccess.get_file_as_string("res://tools/forge/cloth_mask.py")
	assert_true(bake.contains("\nGAIN_MAX = 6.0\n") and code.contains("const float MASK_GAIN_MAX = 6.0;"), "the mask's gain range")
	assert_true(code.contains("return smoothstep(5.2, 7.5, hour) * (1.0 - smoothstep(17.5, 19.0, hour));"), "the day fade of _day")
	assert_true(code.contains("uniform float day_skin_top : hint_range(0.1, 1.0) = 0.62;"), "the ceiling of _paint")
	assert_true(code.contains("uniform float day_leather_top : hint_range(0.02, 0.4) = 0.055;"), "the belt tone of _paint")
	assert_true(code.contains("uniform float skin_day_gain : hint_range(1.0, 4.0) = 1.7;"), "the older skin lift of _paint")
	assert_true(code.contains("uniform float day_hand_warmth : hint_range(0.0, 1.0) = 0.75;"), "the hands' share of _paint")
