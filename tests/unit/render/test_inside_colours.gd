extends TestCase
## MOOD-16: the colour rules inside a building. Outside nothing changes; the doorway has no flip; by night what the flame
## reaches is amber and the shadows tend toward blue, and by day things keep a muted colour; blood stays red; no brighter than outdoors.


func _t() -> MoodTuning:
	return load(MoodTuning.PATH) as MoodTuning


func _it() -> InsideColourTuning:
	return load(InsideColourTuning.PATH) as InsideColourTuning


func _in(c: Color, night: bool) -> Color:
	return MoodGrade.grade_inside(c, 1.0 if night else 0.0, _t(), _it())


func _volume() -> InsideVolume:
	var v: InsideVolume = InsideVolume.new()
	v.size = Vector3(4.0, 3.0, 6.0)
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.global_position = Vector3(0.0, 1.5, 0.0)
	return v


func test_outside_weighs_nothing_and_the_room_everything() -> void:
	var v: InsideVolume = _volume()
	var all: Array[Node] = [v]
	var t: InsideColourTuning = _it()
	assert_almost(InsideColours.target_at(Vector3(0.0, 1.6, 4.0), all, t), 0.0, 0.0, "before the door")
	assert_almost(InsideColours.target_at(Vector3(2.3, 1.6, 0.0), all, t), 0.0, 0.0, "a step outside the wall")
	assert_almost(InsideColours.target_at(Vector3(0.0, 1.6, 0.0), all, t), 1.0, 0.0001, "in the room")
	assert_almost(InsideColours.target_at(Vector3(1.69, 1.6, 0.0), all, t), 1.0, 0.0001, "and against its walls")
	assert_almost(InsideColours.target_at(Vector3(0.0, 9.0, 0.0), all, t), 0.0, 0.0, "above the roof")
	var last: float = 0.0
	var z: float = 4.0
	while z >= 2.0:
		var w: float = InsideColours.target_at(Vector3(0.0, 1.6, z), all, t)
		assert_true(w >= last and w - last < 0.2, "no step in the doorway at %.2f" % z)
		last = w
		z -= 0.05
	v.free()


func test_the_blend_takes_its_time() -> void:
	var t: InsideColourTuning = _it()
	assert_almost(InsideColours.eased(0.0, 1.0, t.blend_s * 0.5, t), 0.5, 0.0001, "half way in half the time")
	assert_almost(InsideColours.eased(0.5, 0.0, t.blend_s, t), 0.0, 0.0001, "and back")


func test_the_outside_table_is_untouched() -> void:
	var t: MoodTuning = _t()
	assert_true(MoodGrade.texture_for(12.0, t, 0.0) == MoodGrade.texture_step(0, t), "weight 0 is the outside texture")


func test_by_night_the_room_is_amber() -> void:
	var surfaces: Dictionary = {
		"wool": Color(0.42, 0.38, 0.33), "wood": Color(0.45, 0.32, 0.22), "skin": Color(0.62, 0.45, 0.36), "plaster": Color(0.55, 0.52, 0.48),
		"red hearth wall": Color(0.17, 0.06, 0.032),
	}
	for name: String in surfaces:
		var c: Color = surfaces[name]
		var out: Color = _in(c, true)
		assert_true(out.h * 360.0 > 24.0 and out.h * 360.0 < 37.0, "%s is amber: hue %.0f" % [name, out.h * 360.0])
		assert_true(out.s > 0.45 and out.s < 0.80, "%s: saturation %.2f" % [name, out.s])
		var was: float = MoodGrade.grade(c, 1.0, _t()).get_luminance()
		assert_true(out.get_luminance() <= was * 1.01 and out.get_luminance() >= was * 0.93, "%s is no brighter: %.3f of %.3f" % [name, out.get_luminance(), was])
	# half in the shadow range: between amber and blue, a grey
	for c: Color in [Color(0.14, 0.13, 0.12), Color(0.12, 0.14, 0.15)]:
		var out: Color = _in(c, true)
		assert_true(out.b >= out.r - 0.012 and out.s < 0.12, "%s is amber no more: %s" % [c.to_html(false), out.to_html(false)])
		var was: float = MoodGrade.grade(c, 1.0, _t()).get_luminance()
		assert_true(out.get_luminance() <= was * 1.01 and out.get_luminance() >= was * 0.93, "%s is no brighter: %.3f of %.3f" % [c.to_html(false), out.get_luminance(), was])


## Today's night without the cool shadows: their range lies below every picture.
func _without_shadows(c: Color) -> Color:
	var it: InsideColourTuning = _it().duplicate() as InsideColourTuning
	it.shadow_values = Vector2(-2.0, -1.0)
	return MoodGrade.grade_inside(c, 1.0, _t(), it)


func test_by_night_deep_shadows_are_blue() -> void:
	# plaster, wood, wool, skin, and the same in the fire's colour up to saturation 0.6
	for c: Color in [Color(0.55, 0.52, 0.48), Color(0.45, 0.32, 0.22), Color(0.42, 0.38, 0.33), Color(0.62, 0.45, 0.36),
			Color.from_hsv(28.0 / 360.0, 0.60, 0.5), Color.from_hsv(16.0 / 360.0, 0.35, 0.5)]:
		var dim: Color = Color.from_hsv(c.h, c.s, 0.03)
		var out: Color = _in(dim, true)
		assert_true(MoodGrade.grade(dim, 1.0, _t()).v <= _it().shadow_values.x, "%s is a deep shadow" % dim.to_html(false))
		assert_true(out.h * 360.0 > 200.0 and out.h * 360.0 < 230.0 and out.s > 0.15 and out.s < 0.30, "%s is blue: %s" % [dim.to_html(false), out.to_html(false)])
		assert_almost(out.get_luminance(), _without_shadows(dim).get_luminance(), 0.001, "at the same brightness")


func test_by_night_the_glow_beside_coals_stays_warm_in_the_dark() -> void:
	for c: Color in [Color.from_hsv(24.0 / 360.0, 0.80, 0.12), Color.from_hsv(30.0 / 360.0, 0.90, 0.15), Color.from_hsv(10.0 / 360.0, 0.90, 0.10)]:
		var out: Color = _in(c, true)
		var was: Color = _without_shadows(c)
		assert_true(out.is_equal_approx(was), "%s as before: %s / %s" % [c.to_html(false), out.to_html(false), was.to_html(false)])


func test_by_night_what_the_fire_lights_is_as_before() -> void:
	var checked: int = 0
	for h: int in range(0, 360, 15):
		for s: float in [0.0, 0.3, 0.6, 1.0]:
			for v: float in [0.45, 0.60, 0.75, 1.0]:
				var c: Color = Color.from_hsv(float(h) / 360.0, s, v)
				if MoodGrade.grade(c, 1.0, _t()).v < _it().shadow_values.y:
					continue      # a deep colour that the grade itself shows dark
				var out: Color = _in(c, true)
				var was: Color = _without_shadows(c)
				assert_true(out.is_equal_approx(was), "%s: %s, was %s" % [c.to_html(false), out.to_html(false), was.to_html(false)])
				checked += 1
	assert_true(checked > 250, "colours checked: %d" % checked)


## From dark to bright: the change from blue to amber has no step and goes through grey, never magenta or green.
func test_by_night_from_shadow_to_light_has_no_step_and_no_third_colour() -> void:
	for base: Color in [Color(0.55, 0.52, 0.48), Color(0.45, 0.32, 0.22), Color(0.42, 0.38, 0.33), Color(0.62, 0.45, 0.36)]:
		var last: Color = Color.BLACK
		for i: int in range(201):
			var out: Color = _in(Color.from_hsv(base.h, base.s, float(i) * 0.003), true)
			var hue: float = out.h * 360.0
			assert_true(out.s <= 0.12 or i == 0 or not ((hue > 70.0 and hue < 170.0) or hue > 260.0),
					"%s at value %.3f: %s" % [base.to_html(false), float(i) * 0.003, out.to_html(false)])
			if i > 0:
				var step: float = maxf(absf(out.r - last.r), maxf(absf(out.g - last.g), absf(out.b - last.b)))
				assert_true(step < 6.0 / 255.0, "%s at value %.3f: a step of %.1f in 255" % [base.to_html(false), float(i) * 0.003, step * 255.0])
			last = out


func test_moonlight_and_the_lantern_keep_their_colour() -> void:
	for c: Color in [Color(0.30, 0.38, 0.46), Color(0.80, 0.83, 0.86), Color(0.93, 0.62, 0.25), Color(0.45, 0.26, 0.09)]:
		var out: Color = _in(c, true)
		var was: Color = MoodGrade.grade(c, 1.0, _t())
		assert_true(absf(out.r - was.r) < 0.02 and absf(out.g - was.g) < 0.02 and absf(out.b - was.b) < 0.02,
				"%s as outside: %s / %s" % [c.to_html(false), out.to_html(false), was.to_html(false)])


func test_a_bright_warm_wall_is_amber_too() -> void:
	var out: Color = _in(Color(0.77, 0.70, 0.595), true)
	assert_true(out.h * 360.0 > 26.0 and out.h * 360.0 < 37.0 and out.s > 0.45, "no grey patch in the candle's pool: %s" % out.to_html(false))


func test_by_day_things_keep_a_muted_colour() -> void:
	var shade: Color = _in(Color(0.14, 0.13, 0.12), false)
	# the first day values (shadows 105-160 at 0.25 and more, straw 42-68) read much too green over the things' own colours;
	# the tint is now weak and cold, and warm things are held in the amber band
	assert_true(shade.h * 360.0 > 130.0 and shade.h * 360.0 < 175.0 and shade.s > 0.10 and shade.s < 0.30, "cool shadows: %s" % shade.to_html(false))
	var wool: Color = _in(Color(0.42, 0.38, 0.33), false)
	assert_true(wool.s > 0.11 and wool.s < 0.30, "wool is muted, not grey: %.2f" % wool.s)
	var straw: Color = _in(Color(0.55, 0.45, 0.25), false)
	assert_true(straw.h * 360.0 > 30.0 and straw.h * 360.0 < 45.0 and straw.s > 0.25 and straw.s < 0.55, "straw: %s" % straw.to_html(false))
	var window: Color = _in(Color(0.80, 0.83, 0.86), false)
	assert_true(window.s < 0.17 and window.b >= window.r, "the window's light stays pale and cold")
	for c: Color in [Color(0.42, 0.38, 0.33), Color(0.55, 0.45, 0.25), Color(0.14, 0.13, 0.12), Color(0.62, 0.45, 0.36)]:
		assert_almost(_in(c, false).get_luminance(), MoodGrade.grade(c, 0.0, _t()).get_luminance(), 0.02, "same level as outdoors")


func test_blood_is_as_red_indoors_and_brick_turns_no_red() -> void:
	for c: Color in [Color("8e0f14"), Color("3d1412"), Color(0.19, 0.06, 0.07), Color(0.24, 0.035, 0.02), Color8(23, 0, 0), Color8(33, 9, 10)]:
		for night: bool in [false, true]:
			var out: Color = _in(c, night)
			var was: Color = MoodGrade.grade(c, 1.0 if night else 0.0, _t())
			assert_true(out.r - maxf(out.g, out.b) >= (was.r - maxf(was.g, was.b)) * 0.85, "%s stays red: %s" % [c.to_html(false), out.to_html(false)])
	for c: Color in [Color.from_hsv(21.0 / 360.0, 0.96, 0.11), Color.from_hsv(22.0 / 360.0, 1.0, 0.17), Color.from_hsv(28.0 / 360.0, 0.58, 0.14)]:
		for night: bool in [false, true]:
			var out: Color = _in(c, night)
			var cool_end: float = 230.0 if night else 160.0      # by night a shadowed beam tends toward blue
			assert_true(out.h * 360.0 > 22.0 and out.h * 360.0 < cool_end, "brick and beam are no red: %s" % out.to_html(false))


func test_by_day_warm_things_are_held_amber_and_capped() -> void:
	# things the window lights; the deep orange of fire's own light is no longer held (next test)
	for c: Color in [Color(0.45, 0.32, 0.22), Color.from_hsv(18.0 / 360.0, 0.55, 0.45), Color(0.62, 0.45, 0.36), Color(0.80, 0.56, 0.42)]:
		var out: Color = _in(c, false)
		assert_true(out.h * 360.0 > 25.0 and out.h * 360.0 < 36.0, "%s is not reddish: hue %.1f" % [c.to_html(false), out.h * 360.0])
		assert_true(out.s < 0.56, "%s: saturation %.2f" % [c.to_html(false), out.s])


func test_by_day_a_coal_lit_wall_keeps_its_orange() -> void:
	# the smithy wall beside the coals, hue 16 to 19 (tenth to ninetieth percentile of its pixels), and a pale flame
	for c: Color in [Color.from_hsv(17.1 / 360.0, 0.82, 0.38), Color.from_hsv(18.7 / 360.0, 0.82, 0.38), Color("d99550")]:
		var out: Color = _in(c, false)
		var was: Color = MoodGrade.grade(c, 0.0, _t())
		assert_true(absf(out.r - was.r) < 0.02 and absf(out.g - was.g) < 0.02 and absf(out.b - was.b) < 0.02,
				"%s as outside: %s / %s" % [c.to_html(false), out.to_html(false), was.to_html(false)])
	# its reddest pixels lie in the fade that starts above blood: still orange, not the held tan (saturation 0.55)
	var reddest: Color = _in(Color.from_hsv(15.8 / 360.0, 0.82, 0.38), false)
	assert_true(reddest.s > 0.70 and reddest.h * 360.0 < 20.0, "the wall's reddest pixels: %s" % reddest.to_html(false))


func test_by_day_sunlit_straw_and_skin_stay_held() -> void:
	for c: Color in [Color(0.55, 0.45, 0.25), Color(0.80, 0.56, 0.42)]:
		var out: Color = _in(c, false)
		var was: Color = MoodGrade.grade(c, 0.0, _t())
		assert_true(out.s <= was.s + 0.02 and out.h * 360.0 < 39.0, "%s held: %s / %s" % [c.to_html(false), out.to_html(false), was.to_html(false)])
	var skin: Color = _in(Color(0.80, 0.56, 0.42), false)
	assert_true(skin.h * 360.0 > 25.0, "sunlit skin is not reddish: %s" % skin.to_html(false))


func test_by_day_flames_stay_as_they_are() -> void:
	for c: Color in [Color.from_hsv(32.0 / 360.0, 0.85, 0.97), Color.from_hsv(18.0 / 360.0, 0.85, 0.92)]:
		var out: Color = _in(c, false)
		var was: Color = MoodGrade.grade(c, 0.0, _t())
		assert_true(absf(out.r - was.r) < 0.01 and absf(out.g - was.g) < 0.01 and absf(out.b - was.b) < 0.01,
				"%s as outside: %s / %s" % [c.to_html(false), out.to_html(false), was.to_html(false)])


func test_by_day_blood_is_untouched_and_red_under_fire_light() -> void:
	for c: Color in [Color("8e0f14"), Color("3d1412"), Color(0.56, 0.04, 0.025)]:
		var out: Color = _in(c, false)
		var was: Color = MoodGrade.grade(c, 0.0, _t())
		assert_true(absf(out.r - was.r) < 0.01 and absf(out.g - was.g) < 0.01 and absf(out.b - was.b) < 0.01,
				"%s as outside: %s / %s" % [c.to_html(false), out.to_html(false), was.to_html(false)])
	var dried: Color = _in(Color(0.24, 0.047, 0.021), false)
	assert_true(dried.h * 360.0 < 5.0 and dried.s > 0.85, "dried blood by the fire reads red: %s" % dried.to_html(false))


func test_by_day_the_warm_ramp_has_no_step() -> void:
	for v: float in [0.20, 0.45]:
		var found: float = _largest_hue_step(0.80, v, true)
		assert_true(found < 5.0, "value %.2f: a step of %.1f in 255" % [v, found])
	# bright and deep the outdoor grade itself steps more at its red and fire edges: no more than that indoors
	var indoors: float = _largest_hue_step(0.95, 0.75, true)
	var outdoors: float = _largest_hue_step(0.95, 0.75, false)
	assert_true(indoors <= outdoors, "value 0.75, saturation 0.95: %.1f in 255, outdoors %.1f" % [indoors, outdoors])


## The largest change of a channel (of 255) between neighbours a quarter degree apart, hue 10 to 70, by day.
func _largest_hue_step(s: float, v: float, indoors: bool) -> float:
	var t: MoodTuning = _t()
	var most: float = 0.0
	var last: Color = Color.BLACK
	for i: int in range(241):
		var c: Color = Color.from_hsv((10.0 + float(i) * 0.25) / 360.0, s, v)
		var out: Color = _in(c, false) if indoors else MoodGrade.grade(c, 0.0, t)
		if i > 0:
			most = maxf(most, 255.0 * maxf(absf(out.r - last.r), maxf(absf(out.g - last.g), absf(out.b - last.b))))
		last = out
	return most


func test_by_day_the_brightness_is_the_outdoor_one() -> void:
	for h: int in range(0, 360, 15):
		for s: float in [0.0, 0.4, 0.8, 1.0]:
			for v: float in [0.1, 0.45, 0.75, 1.0]:
				var c: Color = Color.from_hsv(float(h) / 360.0, s, v)
				var got: float = _in(c, false).get_luminance()
				var want: float = MoodGrade.grade(c, 0.0, _t()).get_luminance()
				assert_almost(got, want, 0.005, "%s" % c.to_html(false))


## Pixels of the taproom's fire as the outdoor grade shows them (glow, flame tips, lintel, floor by the hearth): the first
## indoor night turned their deep orange (saturation 0.9 to 1.0) into amber of 0.7, and the fire read grey beige.
func test_by_night_the_fire_keeps_its_colour() -> void:
	for hex: String in ["5f2502", "652800", "6b2b00", "481e05", "763304", "592d03", "5f2f05", "79460c"]:
		var c: Color = Color(hex)
		var out: Color = _in(c, true)
		var was: Color = MoodGrade.grade(c, 1.0, _t())
		assert_true(out.s >= was.s - 0.01, "%s keeps its saturation: %.2f of %.2f" % [hex, out.s, was.s])
		assert_true(out.get_luminance() <= was.get_luminance() * 1.01 and out.get_luminance() >= was.get_luminance() * 0.96,
				"%s: %.3f of %.3f" % [hex, out.get_luminance(), was.get_luminance()])


func test_by_night_no_step_between_amber_and_the_fire() -> void:
	for v: float in [0.22, 0.45]:
		var last: Color = _in(Color.from_hsv(24.0 / 360.0, 0.50, v), true)
		for i: int in range(1, 201):
			var out: Color = _in(Color.from_hsv(24.0 / 360.0, 0.50 + float(i) * 0.0025, v), true)
			var step: float = maxf(absf(out.r - last.r), maxf(absf(out.g - last.g), absf(out.b - last.b)))
			assert_true(step < 6.0 / 255.0, "value %.2f, saturation %.3f: a step of %.1f in 255" % [v, 0.5 + float(i) * 0.0025, step * 255.0])
			last = out


## The approved night, as it was before the day's colours were corrected; the shadows since tend toward blue, up to a value of 0.42.
func test_the_night_indoors_is_as_approved() -> void:
	for row: Array in [[Color(0.45, 0.32, 0.22), Color8(103, 76, 54)],
			[Color(0.42, 0.38, 0.33), Color8(105, 77, 43)],
			[Color(0.62, 0.45, 0.36), Color8(142, 90, 48)],
			[Color(0.14, 0.13, 0.12), Color8(34, 34, 36)],
			[Color(0.55, 0.52, 0.48), Color8(149, 102, 51)],
			[Color(0.55, 0.45, 0.25), Color8(138, 100, 47)]]:
		var c: Color = row[0]
		var want: Color = row[1]
		var out: Color = _in(c, true)
		assert_true(absf(out.r - want.r) < 0.006 and absf(out.g - want.g) < 0.006 and absf(out.b - want.b) < 0.006,
				"%s: %s, was %s" % [c.to_html(false), out.to_html(false), want.to_html(false)])


## Weight 0 is main's picture: these are the outdoor grade's own values for four colours, day and night, as main has them.
## grade() is what the indoor rules build on; what the player sees outdoors is grade_outside() (MOOD-21, the last two columns).
func test_outdoors_is_as_it_was() -> void:
	var t: MoodTuning = _t()
	var want: Array = [
		[Color(0.45, 0.32, 0.22), Color8(97, 79, 63), Color8(94, 78, 65), Color8(97, 79, 63), Color8(94, 78, 65)],
		[Color(0.55, 0.52, 0.48), Color8(125, 132, 128), Color8(105, 112, 111), Color8(129, 132, 117), Color8(106, 112, 110)],
		[Color(0.12, 0.14, 0.15), Color8(34, 37, 37), Color8(33, 40, 45), Color8(33, 37, 37), Color8(33, 40, 47)],
		[Color(0.19, 0.06, 0.07), Color8(48, 0, 0), Color8(48, 0, 0), Color8(48, 0, 0), Color8(48, 0, 0)],
	]
	for row: Array in want:
		var c: Color = row[0]
		for night: int in [0, 1]:
			var expected: Color = row[night + 1]
			var table: PackedInt32Array = MoodGrade.table_at(night * t.night_steps, t, false)
			var shown: Color = MoodGrade.sample(table, t.table_size, c)
			var exact: Color = MoodGrade.grade(c, float(night), t)
			assert_true(absf(exact.r - expected.r) < 0.006 and absf(exact.g - expected.g) < 0.006 and absf(exact.b - expected.b) < 0.006,
					"%s: %s, main has %s" % [c.to_html(false), exact.to_html(false), expected.to_html(false)])
			var outside: Color = row[night + 3]
			assert_true(absf(shown.r - outside.r) < 0.03 and absf(shown.g - outside.g) < 0.03 and absf(shown.b - outside.b) < 0.03,
					"%s through the table: %s, wanted %s" % [c.to_html(false), shown.to_html(false), outside.to_html(false)])

## The environment carries the outdoor texture at weight 0, takes another indoors and gives the outdoor one back.
func test_the_environment_at_weight_zero_is_untouched() -> void:
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	(Engine.get_main_loop() as SceneTree).root.add_child(ctrl)
	ctrl.apply_hour(12.0, 0.0)
	var env: Environment = ctrl.environment
	var outdoors: Texture = env.adjustment_color_correction
	assert_true(outdoors == MoodGrade.texture_step(0, ctrl.mood))
	ctrl.set_inside_weight(1.0)
	assert_true(env.adjustment_color_correction != outdoors, "indoors another")
	ctrl.apply_hour(12.0, 0.0)
	assert_true(env.adjustment_color_correction != outdoors, "and the hour's writing keeps it")
	ctrl.set_inside_weight(0.0)
	assert_true(env.adjustment_color_correction == outdoors, "back")
	ctrl.free()


func test_a_blend_not_ready_shows_the_nearer_end() -> void:
	var t: MoodTuning = _t().duplicate() as MoodTuning
	var near_out: ImageTexture3D = MoodGrade.texture_for(12.0, t, 0.25)
	assert_true(near_out == MoodGrade.texture_step(0, t), "outdoors")
	assert_true(MoodGrade.texture_for(12.0, t, 0.75) == MoodGrade.texture_for(12.0, t, 1.0), "indoors")


func test_warming_makes_the_blends_and_leaves_no_task() -> void:
	var t: MoodTuning = _t().duplicate() as MoodTuning
	var until: int = Time.get_ticks_msec() + 20000
	var half: ImageTexture3D = MoodGrade.texture_for(12.0, t, 1.0)
	while MoodGrade.texture_for(12.0, t, 0.5) == half and Time.get_ticks_msec() < until:
		MoodGrade.warm(12.0, t)
		OS.delay_msec(2)
	assert_true(MoodGrade.texture_for(12.0, t, 0.5) != half, "the half blend is made")
	MoodGrade.warm(12.0, t)
	MoodGrade.finish_jobs()
	assert_eq(MoodGrade.jobs_under_way(), 0)


func test_the_weight_snaps_on_a_jump_and_eases_back_without_a_camera() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	tree.root.add_child(ctrl)
	var node: InsideColours = ctrl.get_node("InsideColours") as InsideColours
	var v: InsideVolume = _volume()
	var camera: Camera3D = Camera3D.new()
	tree.root.add_child(camera)
	camera.current = true
	camera.global_position = Vector3(0.0, 1.6, 0.0)
	node._process(0.016)
	assert_almost(ctrl.inside_weight, 1.0, 0.0001, "put there: no ease")
	camera.free()
	node._process(node.tuning.blend_s * 0.5)
	assert_almost(ctrl.inside_weight, 0.5, 0.0001, "no camera: eases to outdoors")
	v.free()
	ctrl.free()


## The indoor tables that reach the screen are grade_inside(); fails while mood_tables.res is stale.
func test_the_baked_indoor_tables_are_the_indoor_grade() -> void:
	var t: MoodTuning = _t()
	var baked: MoodTables = MoodTables.matching(t)
	assert_true(baked != null and baked.has_inside(), "baked from today's numbers")
	if baked == null or not baked.has_inside():
		return
	var n: int = t.table_size
	var ends: Array[PackedInt32Array] = [baked.inside_table(0), baked.inside_table(baked.count - 1)]
	var wrong: int = 0
	for i: int in range(0, n * n * n, 97):
		var c: Color = Color(MoodGrade.texel_input(i % n, n), MoodGrade.texel_input((i / n) % n, n), MoodGrade.texel_input(i / (n * n), n))
		for night: int in [0, 1]:
			var want: int = MoodGrade.grade_inside(c, float(night), t, _it()).to_abgr32()
			var got: int = ends[night][i]
			for shift: int in [0, 8, 16]:
				if absi(((want >> shift) & 255) - ((got >> shift) & 255)) > 1:
					wrong += 1
	assert_eq(wrong, 0, "texel channels that are not grade_inside()")


## The same for the finer fully indoor tables.
func test_the_baked_fine_tables_are_the_indoor_grade() -> void:
	var t: MoodTuning = _t()
	var baked: MoodTables = MoodTables.matching(t)
	assert_true(baked != null and baked.has_inside(), "baked from today's numbers")
	if baked == null or not baked.has_inside():
		return
	var n: int = MoodGrade.indoor_size()
	assert_eq(baked.fine_size, n)
	var ends: Array[PackedInt32Array] = [baked.fine_inside_table(0), baked.fine_inside_table(baked.count - 1)]
	assert_eq(ends[0].size(), n * n * n)
	var wrong: int = 0
	for i: int in range(0, n * n * n, 397):
		var c: Color = Color(MoodGrade.texel_input(i % n, n), MoodGrade.texel_input((i / n) % n, n), MoodGrade.texel_input(i / (n * n), n))
		for night: int in [0, 1]:
			var want: int = MoodGrade.grade_inside(c, float(night), t, _it()).to_abgr32()
			var got: int = ends[night][i]
			for shift: int in [0, 8, 16]:
				if absi(((want >> shift) & 255) - ((got >> shift) & 255)) > 1:
					wrong += 1
	assert_eq(wrong, 0, "texel channels that are not grade_inside()")


## How much redder than green and blue.
func _redness(c: Color) -> float:
	return c.r - maxf(c.g, c.b)


## MOOD-18: dim candle-lit plaster, read through the fully indoor table as the GPU reads it, is no red. A 40 table gave
## 0.02 to 0.08 more redness than the rule. Hue 10 and 13 lie at the soft edge of blood's band (ends at 10), where the
## table still mixes in some red: they have wider limits.
func test_dim_plaster_is_not_red_through_the_indoor_table() -> void:
	var t: MoodTuning = _t()
	var over: Dictionary = {10.0: 0.040, 13.0: 0.021, 15.0: 0.012, 18.0: 0.012, 20.0: 0.012}
	for night: int in [0, 1]:
		var table: PackedInt32Array = MoodGrade.full_inside_table(night * t.night_steps, t)
		for hue: float in over:
			var limit: float = over[hue]
			for s: float in [0.90, 0.95, 1.0]:
				for v: float in [0.067, 0.086, 0.11]:
					var c: Color = Color.from_hsv(hue / 360.0, s, v)
					var shown: float = _redness(MoodGrade.sample(table, MoodGrade.indoor_size(), c))
					var exact: float = _redness(MoodGrade.grade_inside(c, float(night), t, _it()))
					assert_true(shown <= exact + limit, "night %d hue %.0f s %.2f v %.3f: redness %.3f, the rule %.3f" % [night, hue, s, v, shown, exact])


## Dim blood indoors keeps at least 90 % of the redness it had through the 40 table, or of the rule's own where the 40
## table overstated it (less 2 of 255, the table's own grain).
func test_dim_blood_stays_red_through_the_indoor_table() -> void:
	var colours: Array[Color] = [Color8(24, 9, 9), Color8(20, 7, 8), Color8(21, 3, 3), Color8(12, 2, 2), Color8(25, 2, 1),
			Color8(23, 11, 12), Color8(23, 0, 0), Color8(33, 9, 10), Color("8e0f14"), Color("3d1412"), Color(0.19, 0.06, 0.07),
			Color(0.24, 0.035, 0.02), Color(0.56, 0.04, 0.025), Color(0.24, 0.047, 0.021)]
	for hue: float in [355.0, 358.0, 0.0, 3.0]:
		for s: float in [0.50, 0.75, 1.0]:
			for v: float in [0.045, 0.067, 0.086, 0.12]:
				colours.append(Color.from_hsv(hue / 360.0, s, v))
	for c: Color in colours:
		_check_blood(c, 2.0 / 255.0)
	# hue 6 is the end of blood's band: at full saturation and value 0.12 the finer table reads 0.09 where the rule says 0.12
	for s: float in [0.50, 0.75, 1.0]:
		for v: float in [0.045, 0.067, 0.086, 0.12]:
			_check_blood(Color.from_hsv(6.0 / 360.0, s, v), 0.020)


func _check_blood(c: Color, allowed: float) -> void:
	var t: MoodTuning = _t()
	for night: int in [0, 1]:
		var k: int = night * t.night_steps
		var shown: float = _redness(MoodGrade.sample(MoodGrade.full_inside_table(k, t), MoodGrade.indoor_size(), c))
		var coarse: float = _redness(MoodGrade.sample(MoodGrade.table_at(k, t, true), t.table_size, c))
		var exact: float = _redness(MoodGrade.grade_inside(c, float(night), t, _it()))
		assert_true(shown >= minf(coarse, exact) * 0.9 - allowed,
				"night %d %s: redness %.3f, 40 table %.3f, the rule %.3f" % [night, c.to_html(false), shown, coarse, exact])


## The outdoor tables are these bytes: those of MOOD-21, the touch of colour outdoors.
func test_the_outdoor_tables_are_byte_for_byte_as_approved() -> void:
	var t: MoodTuning = _t()
	assert_eq(t.table_size, 40)
	var want: Dictionary = {
		0: "db08329ea6849dff33e28a67be3c32cc336372d7e92b8d42bfc793250817440a",
		t.night_steps: "7b74c9dddc90e12a1d7399c7b5d2d84eaaf14977dee3e7e8a522448e44e88aa7",
	}
	for k: int in want:
		var hashing: HashingContext = HashingContext.new()
		hashing.start(HashingContext.HASH_SHA256)
		hashing.update(MoodGrade.table_at(k, t, false).to_byte_array())
		assert_eq(hashing.finish().hex_encode(), want[k], "outdoor step %d" % k)


## The blends of the door have the outdoor size; only the whole weight is finer.
func test_only_the_full_indoor_texture_is_finer() -> void:
	var t: MoodTuning = _t().duplicate() as MoodTuning
	assert_eq(MoodGrade.texture_for(12.0, t, 1.0).get_width(), MoodGrade.indoor_size())
	assert_eq(MoodGrade.texture_for(12.0, t, 0.0).get_width(), t.table_size)
	var until: int = Time.get_ticks_msec() + 20000
	while MoodGrade.texture_for(12.0, t, 0.875).get_width() != t.table_size and Time.get_ticks_msec() < until:
		MoodGrade.warm(12.0, t)
		OS.delay_msec(2)
	assert_eq(MoodGrade.texture_for(12.0, t, 0.875).get_width(), t.table_size)
	MoodGrade.finish_jobs()


func test_every_building_you_can_enter_has_its_volume() -> void:
	# every place of the content that is built and has walls to go in: what is none of these kinds is open ground
	var open_air: PackedStringArray = ["square", "gate", "crossroads", "arrival", "vegetation", "dressing"]
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PlaceLoader.POIS_PATH))
	var checked: int = 0
	for entry: Variant in JsonUtil.get_array(root, "pois"):
		var poi: Dictionary = entry
		var id: String = JsonUtil.get_string(poi, "id")
		var path: String = PlaceLoader.POI_SCENE_DIR + id + ".tscn"
		if open_air.has(JsonUtil.get_string(poi, "type")) or not ResourceLoader.exists(path):
			continue
		var place: Node = (load(path) as PackedScene).instantiate()
		assert_true(place.find_children("*", "InsideVolume", true, false).size() > 0, path)
		place.free()
		checked += 1
	assert_true(checked >= 20, "places checked: %d" % checked)


## Indoor blends stay only round the hour's step, and a step back and forth keeps them.
func test_only_the_blends_in_use_are_kept() -> void:
	var t: MoodTuning = (load(MoodTuning.PATH) as MoodTuning)
	MoodGrade.finish_jobs()      # none left over from another test may land in between
	var made: Dictionary = MoodGrade._indoor.get_or_add(t.get_instance_id(), {})
	var noon: int = MoodGrade.step_of(12.0, t)
	var late: int = MoodGrade.step_of(23.0, t)
	var near_one: ImageTexture3D = MoodGrade.texture_for(12.0, t, 1.0)
	MoodGrade.texture_for(23.0, t, 1.0)
	MoodGrade.warm(12.0, t)
	assert_false(made.has(late * 100 + MoodGrade.INSIDE_STEPS), "a far step is let go")
	assert_true(MoodGrade.texture_for(12.0, t, 1.0) == near_one, "the hour's own stays")
	assert_true(late - noon > MoodGrade.INSIDE_KEEP, "the two hours are far apart")
	for key: int in made:
		assert_true(absi(key / 100 - noon) <= MoodGrade.INSIDE_KEEP, "key %d" % key)
	MoodGrade.finish_jobs()


## MOOD-18: the fine texture's unpacking and slicing are a worker's: a call of warm() only starts the job, a later one
## uploads.
func test_warming_never_makes_the_fine_texture_at_once() -> void:
	var t: MoodTuning = _t().duplicate() as MoodTuning     # its own cache: nothing made yet
	MoodGrade.finish_jobs()
	var key: int = MoodGrade.step_of(12.0, t) * 100 + MoodGrade.INSIDE_STEPS
	MoodGrade.warm(12.0, t)
	var made: Dictionary = MoodGrade._indoor[t.get_instance_id()]
	assert_true(made.is_empty(), "no texture from the first call")
	assert_eq(MoodGrade.jobs_under_way(), 1, "but its job")
	var until: int = Time.get_ticks_msec() + 20000
	while not made.has(key) and Time.get_ticks_msec() < until:
		assert_true(MoodGrade.jobs_under_way() <= 1, "one job at a time")
		OS.delay_msec(2)
		MoodGrade.warm(12.0, t)
	assert_true(made.has(key), "made later")
	if made.has(key):
		var tex: ImageTexture3D = made[key]
		assert_eq(tex.get_width(), MoodGrade.indoor_size())
		assert_eq(tex.get_depth(), MoodGrade.indoor_size())
	MoodGrade.warm(12.0, t)
	MoodGrade.finish_jobs()
	assert_eq(MoodGrade.jobs_under_way(), 0)
