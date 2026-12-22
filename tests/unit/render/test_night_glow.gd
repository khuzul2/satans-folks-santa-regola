extends TestCase
## MOOD-2: the pale glow behind the mist is a night thing: it begins far out, leaves the day and the dawn alone, shrinks in bad
## weather and never touches the ambient light.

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


func _apply(hour: float, weather: int) -> Environment:
	_env.force_state(weather, 1)
	_env.apply_hour(hour)
	return _env.environment


func test_the_glow_is_a_night_thing() -> void:
	var t: LightTuning = _env.tuning
	assert_almost(WorldEnvironmentController.night_glow_weight(23.0, t), 1.0)
	assert_almost(WorldEnvironmentController.night_glow_weight(3.0, t), 1.0)
	assert_almost(WorldEnvironmentController.night_glow_weight(12.0, t), 0.0)
	assert_almost(WorldEnvironmentController.night_glow_weight(18.75, t), 0.0)
	assert_almost(WorldEnvironmentController.night_glow_weight(6.0, t), 0.0)


func test_at_night_the_fog_is_pale_and_begins_far_out() -> void:
	var env: Environment = _apply(23.0, Enums.Weather.CLEAR)
	var t: LightTuning = _env.tuning
	assert_almost(env.fog_depth_begin, t.night_fog_begin_m, 0.01)
	assert_almost(env.fog_depth_end, t.night_fog_end_m, 0.01)
	var fog: float = (env.fog_light_color * env.fog_light_energy).get_luminance()
	assert_almost(fog, t.night_glow_color.get_luminance(), 0.001)
	var sky: float = (_env.sky_material.sky_horizon_color).get_luminance()
	assert_true(sky >= fog, "the sky is never darker than the far fog before it (VIS-2)")
	assert_almost(env.ambient_light_energy, _env.last.ambient_energy, 0.0001, "the ambient light is the night key's")


func test_bad_weather_has_less_glow_and_fog_brings_it_nearer() -> void:
	var clear: Environment = _apply(23.0, Enums.Weather.CLEAR)
	var clear_fog: float = clear.fog_light_color.get_luminance()
	var clear_end: float = clear.fog_depth_end
	var storm: Environment = _apply(23.0, Enums.Weather.STORM)
	assert_true(storm.fog_light_color.get_luminance() < clear_fog * 0.6, "a storm night is darker")
	var fog: Environment = _apply(23.0, Enums.Weather.FOG)
	assert_true(fog.fog_depth_end < clear_end * 1.3, "no glow distances in fog weather")
	assert_almost(fog.fog_light_energy, _env.last.fog_energy, 0.0001, "fog weather keeps its own night (VIS-2)")
