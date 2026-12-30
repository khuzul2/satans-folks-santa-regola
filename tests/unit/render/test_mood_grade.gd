extends TestCase
## MOOD-1: colours are fed through the built table as the GPU reads it: blood stays red, fire stays amber, wood, grass,
## stone and skin turn grey; the tables blend from day to night; the grade lives only in the world's Environment.


func _t() -> MoodTuning:
	return load(MoodTuning.PATH) as MoodTuning


func _through(c: Color, night: bool) -> Color:
	var pair: Array[PackedInt32Array] = MoodGrade.day_night(_t())
	return MoodGrade.sample(pair[1 if night else 0], _t().table_size, c)


func test_blood_stays_red() -> void:
	for c: Color in [Color("8e0f14"), Color("3d1412"), Color("5a0a0c"), Color(0.75, 0.05, 0.08), Color(0.2, 0.01, 0.02), Color(0.19, 0.06, 0.07)]:
		for night: bool in [false, true]:
			var out: Color = _through(c, night)
			assert_true(out.s > c.s * 0.85, "blood %s keeps its saturation, got %.2f of %.2f" % [c.to_html(false), out.s, c.s])
			var hue: float = out.h * 360.0
			assert_true(hue < 20.0 or hue > 335.0, "blood %s stays red, hue %.0f" % [c.to_html(false), hue])


func test_fire_stays_amber() -> void:
	for c: Color in [Color("d98a3a"), Color(1.0, 0.62, 0.18), Color(0.93, 0.5, 0.12), Color(1.0, 0.75, 0.3), Color(0.92, 0.62, 0.39), Color(0.97, 0.75, 0.52)]:
		for night: bool in [false, true]:
			var out: Color = _through(c, night)
			assert_true(out.s > c.s * 0.8, "flame %s keeps its saturation, got %.2f of %.2f" % [c.to_html(false), out.s, c.s])
			var hue: float = out.h * 360.0
			assert_true(hue > 14.0 and hue < 55.0, "flame %s stays amber, hue %.0f" % [c.to_html(false), hue])


## A colour outside the masks keeps no more than a touch of its own (MOOD-21) on top of the film tone.
func test_world_colours_turn_grey() -> void:
	var t: MoodTuning = _t()
	var world: Dictionary = {
		"skin": Color(0.78, 0.62, 0.52), "skin in shade": Color(0.42, 0.32, 0.27), "timber": Color(0.26, 0.20, 0.16),
		"wet mud": Color("3a2f26"), "grass": Color(0.36, 0.45, 0.22), "pine": Color("232b25"), "plaster": Color("8c857a"),
		"stone": Color("5a5a57"), "sky blue": Color(0.50, 0.55, 0.62), "warm dusk ground": Color(0.24, 0.16, 0.11), "lit wood": Color(0.45, 0.32, 0.22),
	}
	for name: String in world:
		var c: Color = world[name]
		var out: Color = _through(c, false)
		var spread: float = maxf(out.r, maxf(out.g, out.b)) - minf(out.r, minf(out.g, out.b))
		var was: float = maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
		var tone_spread: float = (t.film_shadow.g - t.film_shadow.r) * out.v
		var most: float = maxf(t.warm_hold.w, t.green_hold.w) * out.v
		assert_true(spread <= minf(was, maxf(was * 0.4, most)) + tone_spread + 0.02, "%s keeps a touch at most: spread %.3f of %.3f" % [name, spread, was])


## MOOD-21, the films' touch of colour outdoors: straw, wood and stone brown, firs green, the lit night mist teal, its dark
## parts indigo; all at the brightness of the plain grade.
func test_outdoors_keeps_a_touch_of_colour() -> void:
	var t: MoodTuning = _t()
	for c: Color in [Color(0.40, 0.36, 0.30), Color(0.30, 0.26, 0.21), Color(0.24, 0.21, 0.18)]:
		var brown: Color = _through(c, false)
		assert_true(brown.r > brown.b * 1.08 and brown.r - brown.b < 0.3 * brown.v, "%s reads as brown: %s" % [c.to_html(false), brown.to_html(false)])
	var fir: Color = _through(Color(0.22, 0.30, 0.22), false)
	assert_true(fir.g > fir.r * 1.08 and fir.g > fir.b * 1.05, "a fir is green: %s" % fir.to_html(false))
	var mist: Color = _through(Color(0.26, 0.28, 0.30), true)
	assert_true(mist.g > mist.r * 1.15 and mist.b > mist.r * 1.2, "lit mist is teal: %s" % mist.to_html(false))
	var dark: Color = _through(Color(0.07, 0.07, 0.08), true)
	assert_true(dark.b > dark.g * 1.08 and dark.g < dark.r * 1.2, "the dark is indigo: %s" % dark.to_html(false))
	for v: float in [0.1, 0.25, 0.45, 0.7, 0.95]:
		for night: float in [0.0, 1.0]:
			var plain: Color = MoodGrade.grade(Color(v, v, v), night, t)
			var out: Color = MoodGrade.grade_outside(Color(v, v, v), night, t)
			assert_almost(_level(out), _level(plain), 0.004, "as bright as before at %.2f, night %d" % [v, int(night)])


func _level(c: Color) -> float:
	return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722


## The brown paint of wood and thatch is for the open sky: indoors and in the Dream the materials are as authored.
func test_outdoor_paint_stays_outdoors() -> void:
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	var mats: Array[ShaderMaterial] = []
	var authored: Array[Color] = []
	for path: String in _t().outdoor_paint:
		var mat: ShaderMaterial = load(path) as ShaderMaterial
		var tint: Color = mat.get_shader_parameter(&"tint")
		mats.append(mat)
		authored.append(tint)
	(Engine.get_main_loop() as SceneTree).root.add_child(ctrl)
	ctrl.apply_hour(12.0, 0.0)
	assert_true(mats.size() >= 2, "thatch and wood")
	for i: int in range(mats.size()):
		var tint: Color = mats[i].get_shader_parameter(&"tint")
		assert_true(tint.r / tint.b > authored[i].r / authored[i].b * 1.1, "warmer outdoors: %s" % tint)
	ctrl.set_inside_weight(1.0)
	ctrl.apply_hour(12.0, 0.0)
	for i: int in range(mats.size()):
		assert_eq(mats[i].get_shader_parameter(&"tint"), authored[i], "as authored indoors")
	ctrl.set_inside_weight(0.0)
	ctrl.push_override(Environment.new())
	ctrl.apply_hour(12.0, 0.0)
	for i: int in range(mats.size()):
		assert_eq(mats[i].get_shader_parameter(&"tint"), authored[i], "and in the Dream")
	ctrl.pop_override()
	ctrl.apply_hour(12.0, 0.0)
	ctrl.free()
	for i: int in range(mats.size()):
		assert_eq(mats[i].get_shader_parameter(&"tint"), authored[i], "given back at the end")


## Colours measured on screen (round 2): what the inn, the lamps and the night haze put next to blood.
func test_brick_timber_and_haze_keep_no_red() -> void:
	var world: Dictionary = {
		"beam under a lamp": Color.from_hsv(21.0 / 360.0, 0.96, 0.11), "hearth brick": Color.from_hsv(22.0 / 360.0, 1.0, 0.17),
		"chimney brick": Color.from_hsv(20.0 / 360.0, 0.98, 0.09), "house brick at night": Color.from_hsv(28.0 / 360.0, 0.58, 0.14),
		"timber in lamp light": Color.from_hsv(22.0 / 360.0, 0.90, 0.12), "reddish haze": Color.from_hsv(27.0 / 360.0, 0.52, 0.09),
	}
	for name: String in world:
		var c: Color = world[name]
		for night: bool in [false, true]:
			var out: Color = _through(c, night)
			var redness: float = out.r - maxf(out.g, out.b)
			assert_true(redness < 0.02, "%s keeps no red, got %.3f (%s)" % [name, redness, out.to_html(false)])


func test_blood_as_seen_stays_red() -> void:
	# fresh and dried blood on the cobbles by day, at dusk and by the lantern, as the captures show it
	var seen: Dictionary = {
		"fresh by day": Color8(33, 9, 10), "fresh at dusk": Color8(23, 0, 0), "fresh by lantern": Color8(44, 3, 3),
		"dried by day": Color8(30, 11, 13), "dried at dusk": Color8(18, 0, 0), "dried by lantern": Color8(28, 9, 8),
	}
	for name: String in seen:
		var c: Color = seen[name]
		var out: Color = _through(c, name.contains("lantern"))
		var was: float = c.r - maxf(c.g, c.b)
		assert_true(out.r - maxf(out.g, out.b) > was * 0.3, "%s stays red: %s from %s" % [name, out.to_html(false), c.to_html(false)])


## The pale coif and the whites of the eyes must not be lit up by the blue night.
func test_pale_cloth_is_not_lifted_or_blue_at_night() -> void:
	for c: Color in [Color(0.45, 0.46, 0.48), Color(0.62, 0.63, 0.66), Color(0.75, 0.74, 0.72)]:
		var out: Color = _through(c, true)
		assert_true(out.get_luminance() <= c.get_luminance(), "%s is not lifted: %.3f" % [c.to_html(false), out.get_luminance()])
		assert_true(out.b - out.r < 0.07, "%s is hardly blue: %s" % [c.to_html(false), out.to_html(false)])


## What reaches the screen is the baked table: every sampled texel must be grade_outside() of its input, coloured and dim warm ones
## included. Fails when content/light/mood_tables.res is stale (tools/capture/bake_mood_tables.tscn).
func test_the_baked_tables_are_the_grade() -> void:
	var t: MoodTuning = _t()
	var baked: MoodTables = MoodTables.matching(t)
	assert_not_null(baked, "baked from today's numbers")
	if baked == null:
		return
	assert_eq(baked.count, t.night_steps + 1, "a table for every step")
	var n: int = t.table_size
	var ends: Array[PackedInt32Array] = [baked.table(0), baked.table(baked.count - 1)]
	var texels: Array[int] = []
	for i: int in range(0, n * n * n, 89):
		texels.append(i)
	# dim warm texels: red high, green and blue low, value under dark_value's end
	for r: int in range(2, 13):
		for g: int in range(0, r, 2):
			texels.append((g / 2 * n + g) * n + r)
	var wrong: int = 0
	var dim_warm: int = 0
	for i: int in texels:
		var c: Color = Color(MoodGrade.texel_input(i % n, n), MoodGrade.texel_input((i / n) % n, n), MoodGrade.texel_input(i / (n * n), n))
		if c.v < t.dark_value.y and c.s > 0.3 and (c.h < 0.14 or c.h > 0.95):
			dim_warm += 1
		for night: int in [0, 1]:
			var want: int = MoodGrade.grade_outside(c, float(night), t).to_abgr32()
			var got: int = ends[night][i]
			for shift: int in [0, 8, 16]:
				if absi(((want >> shift) & 255) - ((got >> shift) & 255)) > 1:
					wrong += 1
	assert_true(dim_warm > 30, "dim warm samples: %d" % dim_warm)
	assert_eq(wrong, 0, "texel channels that are not grade_outside()")


## A clock jump costs no table work: every step's texture exists as soon as one was asked for.
func test_all_steps_are_made_at_once() -> void:
	var t: MoodTuning = _t().duplicate() as MoodTuning     # its own cache: nothing made yet
	MoodGrade.texture_for(12.0, t)
	var made: Dictionary = MoodGrade.made_textures(t)
	assert_eq(made.size(), t.night_steps + 1, "all of them after the first call")
	for k: int in range(t.night_steps + 1):
		assert_not_null(made.get(k), "step %d" % k)


func test_grey_is_almost_blind_to_red() -> void:
	var t: MoodTuning = _t()
	var red: Color = MoodGrade.grade(Color(0.6, 0.3, 0.3), 0.0, t)
	var cold: Color = MoodGrade.grade(Color(0.3, 0.3, 0.3), 0.0, t)
	assert_true(absf(red.get_luminance() - cold.get_luminance()) < 0.1, "a red cast hardly brightens the grey")


func test_black_and_white_hold_and_the_table_has_no_steps() -> void:
	var black: Color = _through(Color.BLACK, false)
	assert_true(black.get_luminance() <= 2.5 / 255.0, "black stays black")
	assert_true(_through(Color.WHITE, false).g >= 0.985, "white stays white")
	var t: MoodTuning = _t()
	var last: float = -1.0
	for i: int in range(0, 256):
		var v: float = float(i) / 255.0
		var out: float = _through(Color(v, v, v), false).g
		var want: float = MoodGrade.grade_outside(Color(v, v, v), 0.0, t).g
		assert_true(out >= last - 0.001, "grey ramp never falls at %d" % i)
		assert_almost(out, want, 0.015, "grey %d is the grade's own value" % i)
		last = out


func test_night_weight_has_no_jumps() -> void:
	var t: MoodTuning = _t()
	assert_almost(MoodGrade.night_weight(12.0, t), 0.0, 0.0001, "noon")
	assert_almost(MoodGrade.night_weight(23.0, t), 1.0, 0.0001, "night")
	assert_almost(MoodGrade.night_weight(2.0, t), 1.0, 0.0001, "after midnight")
	var last: float = MoodGrade.night_weight(0.0, t)
	for i: int in range(1, 2400):
		var w: float = MoodGrade.night_weight(float(i) * 0.01, t)
		assert_true(absf(w - last) < 0.02, "no jump at %.2f" % (float(i) * 0.01))
		last = w


func test_the_tables_are_built_once_and_step_from_day_to_night() -> void:
	var t: MoodTuning = _t()
	var day: ImageTexture3D = MoodGrade.texture_for(12.0, t)
	assert_true(MoodGrade.texture_for(12.0, t) == day, "cached")
	assert_true(day == MoodGrade.texture_step(0, t), "day table")
	assert_true(MoodGrade.texture_for(23.0, t) == MoodGrade.texture_step(t.night_steps, t), "night table")
	var ends: Array[PackedInt32Array] = MoodGrade.day_night(t)
	var half: PackedInt32Array = MoodGrade.blend_table(ends[0], ends[1], 128)
	for c: Color in [Color(0.5, 0.5, 0.5), Color(0.8, 0.2, 0.1), Color(0.1, 0.3, 0.6)]:
		var a: Color = MoodGrade.sample(ends[0], t.table_size, c)
		var b: Color = MoodGrade.sample(ends[1], t.table_size, c)
		var m: Color = MoodGrade.sample(half, t.table_size, c)
		var want: Color = a.lerp(b, 0.5)
		assert_true(absf(m.r - want.r) < 0.006 and absf(m.g - want.g) < 0.006 and absf(m.b - want.b) < 0.006, "half way %s" % c)


func test_the_world_environment_carries_the_grade_and_the_dream_does_not() -> void:
	var t: MoodTuning = _t()
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	(Engine.get_main_loop() as SceneTree).root.add_child(ctrl)
	ctrl.apply_hour(12.0, 0.0)
	var env: Environment = ctrl.environment
	assert_true(env.adjustment_enabled, "graded")
	assert_true(env.adjustment_color_correction == MoodGrade.texture_step(0, t), "by the day table")
	assert_almost(env.adjustment_saturation, 1.0, 0.0001, "no second desaturation on top of the table")
	ctrl.apply_hour(23.0, 0.0)
	assert_true(env.adjustment_color_correction == MoodGrade.texture_step(t.night_steps, t), "night table")
	var dream: Environment = Environment.new()
	ctrl.push_override(dream)
	assert_true(ctrl.world_environment.environment == dream, "the Dream's own environment")
	assert_null(dream.adjustment_color_correction, "which the grade never touches")
	ctrl.pop_override()
	assert_true(ctrl.world_environment.environment == env, "back")
	ctrl.free()


## MOOD-5: the day sky is pale and soft: far brighter than the light on the ground, with no disc in it.
func test_the_day_sky_is_the_brightest_thing_and_has_no_sun_disc() -> void:
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	(Engine.get_main_loop() as SceneTree).root.add_child(ctrl)
	ctrl.force_state(Enums.Weather.CLEAR, 1)
	ctrl.apply_hour(12.0, 0.0)
	var sky: ProceduralSkyMaterial = ctrl.sky_material
	var horizon: float = sky.sky_horizon_color.srgb_to_linear().get_luminance() * sky.sky_energy_multiplier
	assert_true(horizon > 0.7, "pale sky, got %.2f" % horizon)
	assert_true(ctrl.sun.light_energy + ctrl.environment.ambient_light_energy < 1.4, "weak light on the ground")
	assert_almost(sky.sun_angle_max, 0.0, 0.0001, "no sun disc")
	assert_eq(ctrl.sun.sky_mode, DirectionalLight3D.SKY_MODE_LIGHT_ONLY, "the sun is not drawn in the sky")
	ctrl.free()
