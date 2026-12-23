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
	var fog: float = _fog_light(env).get_luminance()
	assert_almost(fog, t.night_glow_color.srgb_to_linear().get_luminance(), 0.0005)
	var sky: float = _env.sky_material.sky_horizon_color.srgb_to_linear().get_luminance()
	assert_true(sky >= fog, "the sky is never darker than the far fog before it (VIS-2)")
	assert_almost(env.ambient_light_energy, _env.last.ambient_energy, 0.0001, "the ambient light is the night key's")


func test_bad_weather_has_less_glow_and_fog_brings_it_nearer() -> void:
	var clear: Environment = _apply(23.0, Enums.Weather.CLEAR)
	var clear_fog: float = _fog_light(clear).get_luminance()
	var clear_end: float = clear.fog_depth_end
	var storm: Environment = _apply(23.0, Enums.Weather.STORM)
	assert_true(_fog_light(storm).get_luminance() < clear_fog * 0.6, "a storm night is darker")
	var fog: Environment = _apply(23.0, Enums.Weather.FOG)
	assert_true(fog.fog_depth_end < clear_end * 1.3, "no glow distances in fog weather")
	assert_almost(fog.fog_light_energy, _env.last.fog_energy, 0.0001, "fog weather keeps its own night (VIS-2)")


## As the engine uses it: linear light.
static func _fog_light(env: Environment) -> Color:
	return env.fog_light_color.srgb_to_linear() * env.fog_light_energy


## The far fog never moves more than this in one small step of the hour, the mist or a weather fade.
const MAX_STEP: float = 0.002


func _assert_near(was: Color, now: Color, what: String) -> float:
	var step: float = maxf(absf(now.r - was.r), maxf(absf(now.g - was.g), absf(now.b - was.b)))
	assert_true(step < MAX_STEP, "%s: a step of %f" % [what, step])
	return step


func test_no_step_where_the_glow_comes_and_goes() -> void:
	for weather: int in [Enums.Weather.CLEAR, Enums.Weather.RAIN, Enums.Weather.STORM, Enums.Weather.FOG]:
		for window: Vector2 in [Vector2(18.9, 20.6), Vector2(2.9, 5.35), Vector2(8.9, 10.7)]:
			var was: Color = _fog_light(_apply(window.x, weather))
			var h: float = window.x
			while h < window.y:
				h += 0.002
				_env.apply_hour(h)
				var now: Color = _fog_light(_env.environment)
				_assert_near(was, now, "weather %d at %.3f" % [weather, h])
				was = now


func test_no_step_as_a_combat_mist_fills() -> void:
	var holder: Node3D = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(holder)
	var mist: AmbushMist = AmbushMist.make(holder, null, AmbushTuning.new())
	for weather: int in [Enums.Weather.CLEAR, Enums.Weather.FOG]:
		mist.strength = 0.0
		var was: Color = _fog_light(_apply(23.0, weather))
		for i: int in range(1, 201):
			mist.strength = float(i) / 200.0
			_env.apply_hour(23.0)
			var now: Color = _fog_light(_env.environment)
			_assert_near(was, now, "mist %d in weather %d" % [i, weather])
			was = now
	holder.free()


func test_no_step_over_a_fade_to_or_from_fog() -> void:
	_fade_without_steps(23.0, [Enums.Weather.FOG, Enums.Weather.CLEAR])


func test_no_step_over_a_fade_to_or_from_rain_and_storm() -> void:
	_fade_without_steps(23.0, [Enums.Weather.RAIN, Enums.Weather.STORM, Enums.Weather.CLEAR])


func test_no_step_over_a_fade_at_dawn() -> void:
	_fade_without_steps(6.0, [Enums.Weather.FOG, Enums.Weather.CLEAR])


## The far fog through each weather fade in turn at one hour; a long way (dawn) takes finer steps.
func _fade_without_steps(hour: float, weathers: Array[int]) -> void:
	var was: Color = _fog_light(_apply(hour, Enums.Weather.CLEAR))
	for to: int in weathers:
		_env.force_state(-1, 0)
		_env._start_weather_fade(to)
		for i: int in range(1100):
			_env.apply_hour(hour, _env.tuning.weather_fade_s / 1000.0)
			var now: Color = _fog_light(_env.environment)
			_assert_near(was, now, "at %.1f fade to %d, step %d" % [hour, to, i])
			was = now

