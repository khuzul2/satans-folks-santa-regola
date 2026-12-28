extends TestCase
## LOOK-7 (clouds only): a heavy, torn cloud cover by day instead of the even gradient, fainter at dawn and dusk, none at night.
## controller.sky_material stays the ProceduralSkyMaterial others read; the clouds drift with the clock's hour.

const ENVIRONMENT: String = "res://scenes/world/environment.tscn"

var _env: WorldEnvironmentController


func before_each() -> void:
	Game.new_game(1)
	_env = (load(ENVIRONMENT) as PackedScene).instantiate() as WorldEnvironmentController
	_env.follow_clock = false
	_env.grass_on = false
	(Engine.get_main_loop() as SceneTree).root.add_child(_env)


func after_each() -> void:
	_env.get_parent().remove_child(_env)
	_env.free()


func _weight(hour: float) -> float:
	var t: LightTuning = _env.tuning
	return SkyDome.cloud_weight(hour, WorldEnvironmentController.night_glow_weight(hour, t), t)


func _sky() -> ShaderMaterial:
	return _env.environment.sky.sky_material as ShaderMaterial


func test_full_by_day_fainter_at_the_ends_none_at_night() -> void:
	assert_almost(_weight(12.0), 1.0, 0.0001)
	assert_almost(_weight(6.0), _env.tuning.cloud_twilight, 0.0001, "dawn")
	assert_almost(_weight(18.75), _env.tuning.cloud_twilight, 0.0001, "dusk")
	for hour: float in [21.0, 23.0, 0.0, 3.0]:
		assert_almost(_weight(hour), 0.0, 0.0001, "%.0f" % hour)


func test_no_step_over_the_hours() -> void:
	var was: float = _weight(0.0)
	var h: float = 0.0
	while h < 24.0:
		h += 0.005
		var now: float = _weight(h)
		assert_true(absf(now - was) < 0.02, "a step at %.3f" % h)
		was = now


func test_the_sky_drawn_is_the_material_others_read() -> void:
	_env.force_state(Enums.Weather.CLEAR, 1)
	_env.apply_hour(12.0)
	var sky: ShaderMaterial = _sky()
	var written: ProceduralSkyMaterial = _env.sky_material
	for pair: Array in [["sky_top_color", written.sky_top_color], ["sky_horizon_color", written.sky_horizon_color]]:
		var drawn: Color = sky.get_shader_parameter(StringName(str(pair[0])))
		var from: Color = pair[1]
		assert_almost(drawn.g, from.g * written.sky_energy_multiplier, 0.0001, str(pair[0]))
	var weight: float = sky.get_shader_parameter(&"cloud_weight")
	assert_almost(weight, 1.0, 0.0001)
	_env.apply_hour(23.0)
	weight = sky.get_shader_parameter(&"cloud_weight")
	assert_almost(weight, 0.0, 0.0001, "the night is the plain gradient")


func test_the_clouds_move_with_the_clock_in_steps_and_not_with_time() -> void:
	var t: LightTuning = _env.tuning
	assert_eq(SkyDome.cloud_drift(12.001, t), SkyDome.cloud_drift(12.002, t), "no new sky every frame")
	assert_true(SkyDome.cloud_drift(13.0, t) > SkyDome.cloud_drift(12.0, t))
	var shader: Shader = load(SkyDome.SHADER) as Shader
	var code: String = ""
	for line: String in shader.code.split("\n"):
		code += line.get_slice("//", 0) + "\n"
	var word: RegEx = RegEx.create_from_string("\\bTIME\\b")
	assert_null(word.search(code))


func test_the_cloud_cover_leaves_the_mean_light_of_the_sky_as_it_was() -> void:
	var tex: Texture2D = _sky().get_shader_parameter(&"cloud_tex")
	assert_not_null(tex, "the cloud picture")
	var picture: Image = Image.load_from_file(ProjectSettings.globalize_path(SkyDome.CLOUDS))
	picture.resize(256, 64, Image.INTERPOLATE_BILINEAR)
	var darkest: float = 9.0
	var brightest: float = 0.0
	for y: int in range(2, 64, 6):
		var row: float = 0.0
		for x: int in 256:
			var shade: float = pow(picture.get_pixel(x, y).r, 2.0) * 4.0
			row += shade / 256.0
			darkest = minf(darkest, shade)
			brightest = maxf(brightest, shade)
		assert_almost(row, 1.0, 0.08, "row %d" % y)
	assert_true(darkest < 0.75 and brightest > 1.4, "torn, not even: %.2f to %.2f" % [darkest, brightest])
