extends TestCase
## LOOK-6: about one night in three is moonlit, by the seed and the night alone. The look is mist behind the trees only:
## clear weather, the night's hours, no combat mist, no ambush darkness; the lights and every rule stay as they are.

const ENVIRONMENT: String = "res://scenes/world/environment.tscn"

var _env: WorldEnvironmentController
var _haze: FarHaze


func before_each() -> void:
	MoonRules.forced = -1
	Game.new_game(1)
	_env = (load(ENVIRONMENT) as PackedScene).instantiate() as WorldEnvironmentController
	_env.follow_clock = false
	_env.grass_on = false
	(Engine.get_main_loop() as SceneTree).root.add_child(_env)
	_haze = _env.get_node("FarHaze") as FarHaze


func after_each() -> void:
	MoonRules.forced = -1
	_env.get_parent().remove_child(_env)
	_env.free()


func _mist(hour: float, weather: int) -> float:
	_env.force_state(weather, 1)
	_env.apply_hour(hour)
	_haze.sync()
	var got: float = FarHaze.tree_material(false).get_shader_parameter(&"far_mist")
	return got


func test_about_one_night_in_three() -> void:
	for world_seed: int in [1, 42, 987654321, -5, 2026]:
		var lit: int = 0
		for night: int in range(300):
			if MoonRules.is_moonlit(world_seed, night):
				lit += 1
		assert_true(lit >= 75 and lit <= 125, "seed %d: %d of 300" % [world_seed, lit])


func test_the_same_seed_gives_the_same_nights() -> void:
	for night: int in range(40):
		assert_eq(MoonRules.is_moonlit(77, night), MoonRules.is_moonlit(77, night))


func test_a_night_runs_from_evening_to_morning() -> void:
	assert_eq(MoonRules.night_number(4, 22.0, 5.0), 4)
	assert_eq(MoonRules.night_number(4, 3.0, 5.0), 4, "before 05:00 the day has not turned")
	assert_eq(MoonRules.night_number(5, 5.1, 5.0), 4, "just after 05:00 it is still last night")


func test_no_random_stream_is_drawn_from() -> void:
	Rng.save_states()
	var before: Dictionary = Game.state.rng.duplicate()
	for night: int in range(50):
		MoonRules.is_moonlit(Game.state.valley.world_seed, night)
	Rng.save_states()
	assert_eq(Game.state.rng, before)


func test_the_mist_shows_on_a_clear_moonlit_night_only() -> void:
	MoonRules.forced = 1
	var t: FarLandTuning = load(FarHaze.TUNING_PATH) as FarLandTuning
	assert_almost(_mist(23.0, Enums.Weather.CLEAR), t.moon_mist_max, 0.0001)
	for weather: int in [Enums.Weather.FOG, Enums.Weather.RAIN, Enums.Weather.STORM, Enums.Weather.DRIZZLE]:
		assert_almost(_mist(23.0, weather), 0.0, 0.0001, "weather %d" % weather)
	assert_almost(_mist(12.0, Enums.Weather.CLEAR), t.mist_by_weather[Enums.Weather.CLEAR] * t.mist_max, 0.0001, "noon is the dry day's trace")
	MoonRules.forced = 0
	assert_almost(_mist(23.0, Enums.Weather.CLEAR), 0.0, 0.0001, "an ordinary night has none")


func test_an_ambush_darkness_and_a_combat_mist_take_it_away() -> void:
	MoonRules.forced = 1
	_mist(23.0, Enums.Weather.CLEAR)
	var holder: Node3D = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(holder)
	var dark: AmbushDarkness = AmbushDarkness.new()
	dark.tuning = AmbushTuning.new()
	holder.add_child(dark)
	dark.amount = 1.0
	assert_almost(_env.moonlit_weight(), 0.0, 0.0001, "darkness")
	dark.amount = 0.0
	var mist: AmbushMist = AmbushMist.make(holder, null, AmbushTuning.new())
	mist.strength = 1.0
	assert_almost(_env.moonlit_weight(), 0.0, 0.0001, "combat mist")
	holder.free()


func test_the_lights_and_the_air_of_both_nights_are_the_same() -> void:
	var seen: Array = []
	for forced: int in [0, 1]:
		MoonRules.forced = forced
		_mist(23.0, Enums.Weather.CLEAR)
		var env: Environment = _env.environment
		seen.append([env.fog_light_color, env.fog_light_energy, env.fog_depth_begin, env.fog_depth_end, env.fog_density,
				env.ambient_light_energy, env.ambient_light_color, env.tonemap_exposure, _env.moon.light_energy, _env.moon.light_color,
				_env.sky_material.sky_top_color, _env.sky_material.sky_horizon_color, env.volumetric_fog_density])
	assert_eq(seen[0], seen[1])


## The moon behind the mist: most on a moonlit night, some on the others, hardly any in rain, none by day or in a fight's mist.
func test_the_moon_glows_in_the_mist() -> void:
	var t: LightTuning = _env.tuning
	assert_true(t.moon_haze > 0.0 and t.moon_haze_dark > 0.0 and t.moon_haze_dark < 1.0)
	for forced: int in [0, 1]:
		MoonRules.forced = forced
		_mist(23.0, Enums.Weather.CLEAR)
		var share: float = 1.0 if forced == 1 else t.moon_haze_dark
		assert_almost(_env.moon.light_volumetric_fog_energy, 1.0 + t.moon_haze * share, 0.001, "moon %d" % forced)
		assert_almost(_env.environment.volumetric_fog_anisotropy, lerpf(WorldEnvironmentController.FOG_ANISOTROPY, t.moon_haze_forward, share), 0.0001)
	_mist(12.0, Enums.Weather.CLEAR)
	assert_almost(_env.moon.light_volumetric_fog_energy, 1.0, 0.0001, "noon")
	assert_almost(_env.environment.volumetric_fog_anisotropy, WorldEnvironmentController.FOG_ANISOTROPY, 0.0001, "noon")
	_mist(23.0, Enums.Weather.RAIN)
	assert_true(_env.moon_haze_weight(23.0) < 0.3, "a rainy night keeps its dark")
	var holder: Node3D = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(holder)
	var mist: AmbushMist = AmbushMist.make(holder, null, AmbushTuning.new())
	mist.strength = 1.0
	_mist(23.0, Enums.Weather.CLEAR)
	assert_almost(_env.moon.light_volumetric_fog_energy, 1.0, 0.0001, "a combat mist keeps its own air")
	holder.free()


## The faint glow at the foot of the sky is the moonlit night's alone; an ordinary night's sky is the plain gradient.
func test_the_sky_glows_at_its_foot_on_a_moonlit_night_only() -> void:
	var sky: ShaderMaterial = _env.environment.sky.sky_material as ShaderMaterial
	for forced: int in [0, 1]:
		MoonRules.forced = forced
		_mist(23.0, Enums.Weather.CLEAR)
		var glow: float = sky.get_shader_parameter(&"moon_glow")
		assert_almost(glow, 1.0 if forced == 1 else 0.0, 0.0001, "moon %d" % forced)
		var drawn: Color = sky.get_shader_parameter(&"sky_horizon_color")
		var written: Color = _env.sky_material.sky_horizon_color
		assert_almost(drawn.r, written.r * _env.sky_material.sky_energy_multiplier, 0.0001, "the gradient is the material's")
	var share: float = FarHaze.tree_material(false).get_shader_parameter(&"far_mist_high")
	assert_true(share > 0.0, "some of the moonlit mist lies up to the ridge")
	MoonRules.forced = 0
	_mist(23.0, Enums.Weather.CLEAR)
	share = FarHaze.tree_material(false).get_shader_parameter(&"far_mist_high")
	assert_almost(share, 0.0, 0.0001)


## Sight and hiding read the clock's phase and their own light rule, never the moon's look.
func test_no_rule_of_sight_or_hiding_reads_the_moon() -> void:
	for dir: String in ["res://src/ai", "res://src/combat", "res://src/player", "res://src/fauna", "res://src/rules", "res://src/world"]:
		for path: String in _scripts(dir):
			if path.ends_with("moon_rules.gd"):
				continue
			var code: String = FileAccess.get_file_as_string(path)
			assert_false(code.contains("MoonRules") or code.contains("moonlit_weight"), path)


static func _scripts(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f: String in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d: String in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir.path_join(d)))
	return out


func test_the_console_pins_the_moon() -> void:
	var commands: DebugCommands = DebugCommands.new()
	commands.run("moon on")
	assert_eq(MoonRules.forced, 1)
	commands.run("moon off")
	assert_eq(MoonRules.forced, 0)
	commands.run("moon auto")
	assert_eq(MoonRules.forced, -1)
	commands.run("moon full")
	assert_eq(commands.errors, 1)


func _moon_seen(hour: float, weather: int) -> float:
	_env.force_state(weather, 1)
	_env.apply_hour(hour)
	return _env.sky_moon.w


func test_the_moon_stands_in_the_sky_of_a_moonlit_night_only() -> void:
	MoonRules.forced = 1
	assert_almost(_moon_seen(23.0, Enums.Weather.CLEAR), 1.0, 0.0001)
	for weather: int in [Enums.Weather.FOG, Enums.Weather.RAIN, Enums.Weather.STORM, Enums.Weather.DRIZZLE]:
		assert_almost(_moon_seen(23.0, weather), 0.0, 0.0001, "weather %d" % weather)
	assert_almost(_moon_seen(12.0, Enums.Weather.CLEAR), 0.0, 0.0001, "by day")
	MoonRules.forced = 0
	assert_almost(_moon_seen(23.0, Enums.Weather.CLEAR), 0.0, 0.0001, "a dark night")


func test_the_moon_is_where_its_light_comes_from() -> void:
	MoonRules.forced = 1
	for hour: float in [20.0, 23.0, 3.0]:
		_moon_seen(hour, Enums.Weather.CLEAR)
		var toward: Vector3 = _env.moon.global_basis.z
		assert_true(Vector3(_env.sky_moon.x, _env.sky_moon.y, _env.sky_moon.z).is_equal_approx(toward), "%.0f" % hour)
		assert_true(toward.y > 0.0, "above the horizon at %.0f" % hour)


func test_the_moon_is_gone_at_the_highest_shadow() -> void:
	assert_almost(SkyDome.moon_shown(1.0, 5.0), 1.0)
	assert_almost(SkyDome.moon_shown(1.0, 6.0), 0.0)


func test_the_moon_in_the_sky_lights_nothing() -> void:
	var code: String = (load(SkyDome.SHADER) as Shader).code
	assert_true(code.contains("!AT_CUBEMAP_PASS && g_sky_moon.w > 0.0"), "kept out of the reflections, which are the sky's light")
