extends TestCase
## VIS-2: in fog weather the dark hours keep far things under the sky (less volumetric over the sky, a thinner one at
## dawn, a dimmer depth fog at night). Clear weather is written as before; every window edge is smooth.

const STEP_H: float = 0.01
const FOG_HOURS: Array[float] = [3.0, 5.0, 9.5, 19.5, 21.0]   # every start and end of the two windows


func _tuning() -> LightTuning:
	return load("res://content/light/light_tuning.tres") as LightTuning


func _make(weather: int) -> WorldEnvironmentController:
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	(Engine.get_main_loop() as SceneTree).root.add_child(ctrl)
	ctrl.force_state(weather, 1)
	return ctrl


## Volumetric density as the key alone gives it (no VIS-2 thinning).
func _key_density(ctrl: WorldEnvironmentController) -> float:
	return ctrl.last.volumetric_density * ctrl.tuning.volumetric_scale


func test_dark_window_runs_over_midnight() -> void:
	var t: LightTuning = _tuning()
	for h: float in [21.0, 23.0, 0.0, 4.0, 8.0]:
		assert_almost(WorldEnvironmentController.fog_dark_weight(h, t), 1.0, 0.0001, "inside %f" % h)
	for h: float in [9.5, 12.0, 18.0, 19.0, 19.5]:
		assert_almost(WorldEnvironmentController.fog_dark_weight(h, t), 0.0, 0.0001, "outside or edge %f" % h)
	var mid: float = WorldEnvironmentController.fog_dark_weight(20.25, t)
	assert_true(mid > 0.0 and mid < 1.0, "ramp %f" % mid)


func test_fog_weather_values() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.FOG)
	var t: LightTuning = ctrl.tuning
	var env: Environment = ctrl.environment
	ctrl.apply_hour(12.0, 0.0)
	assert_almost(env.volumetric_fog_sky_affect, 1.0, 0.0001, "noon sky")
	assert_almost(env.volumetric_fog_density, _key_density(ctrl), 0.000001, "noon density")
	assert_almost(env.fog_light_energy, ctrl.last.fog_energy, 0.0001, "noon fog light")
	ctrl.apply_hour(6.5, 0.0)
	assert_almost(env.volumetric_fog_sky_affect, t.fog_dawn_volumetric_sky, 0.0001, "dawn sky")
	assert_almost(env.volumetric_fog_density, _key_density(ctrl) * t.fog_dawn_volumetric_mul, 0.000001, "dawn density")
	ctrl.apply_hour(23.0, 0.0)
	assert_almost(env.volumetric_fog_sky_affect, t.fog_night_volumetric_sky, 0.0001, "night sky")
	assert_almost(env.volumetric_fog_density, _key_density(ctrl) * t.fog_night_volumetric_mul, 0.000001, "night density")
	assert_almost(env.fog_light_energy, ctrl.last.fog_energy * t.fog_night_energy_mul, 0.0001, "night fog light")
	assert_almost(env.fog_depth_end, ctrl.last.visibility * t.fog_end_mult, 0.001, "the fog's distance is the key's")
	ctrl.free()


func test_clear_weather_is_untouched() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.CLEAR)
	for h: float in [4.0, 6.5, 23.0]:
		ctrl.apply_hour(h, 0.0)
		assert_almost(ctrl.environment.volumetric_fog_sky_affect, 1.0, 0.0001, "sky %f" % h)
		assert_almost(ctrl.environment.volumetric_fog_density, _key_density(ctrl), 0.000001, "density %f" % h)
	ctrl.apply_hour(23.0, 0.0)
	assert_almost(ctrl.environment.fog_light_energy, ctrl.last.fog_energy, 0.0001, "night fog light")
	ctrl.free()


func test_no_jump_at_the_window_edges() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.FOG)
	var env: Environment = ctrl.environment
	for edge: float in FOG_HOURS:
		ctrl.apply_hour(edge - STEP_H, 0.0)
		var sky: float = env.volumetric_fog_sky_affect
		var thick: float = env.volumetric_fog_density / _key_density(ctrl)
		var light: Color = env.fog_light_color * env.fog_light_energy   # the split into colour and energy may change
		ctrl.apply_hour(edge + STEP_H, 0.0)
		assert_almost(env.volumetric_fog_sky_affect, sky, 0.02, "sky at %f" % edge)
		assert_almost(env.volumetric_fog_density / _key_density(ctrl), thick, 0.02, "density at %f" % edge)
		var now: Color = env.fog_light_color * env.fog_light_energy
		for channel: int in range(3):
			var was: float = light[channel]
			var is_now: float = now[channel]
			assert_almost(is_now, was, 0.02, "fog light at %f" % edge)
	ctrl.free()


func test_the_dawn_ramp_thins_first_and_pales_last() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.FOG)
	var t: LightTuning = ctrl.tuning
	var half_way: float = t.fog_match_hour_in + t.fog_match_ramp_h * 0.5
	ctrl.apply_hour(half_way, 0.0)
	assert_almost(ctrl.environment.volumetric_fog_sky_affect, t.fog_dawn_volumetric_sky, 0.0001, "sky already dawn's")
	var fog_sky: float = ctrl.environment.fog_sky_affect
	ctrl.force_state(Enums.Weather.CLEAR, 1)
	ctrl.apply_hour(half_way, 0.0)
	assert_true(fog_sky < ctrl.environment.fog_sky_affect, "the pale colour is later than in clear weather")
	ctrl.free()


func test_a_combat_mist_is_not_thinned() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.FOG)
	var holder: Node3D = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(holder)
	var mist: AmbushMist = AmbushMist.make(holder, null, AmbushTuning.new())
	mist.strength = 1.0
	ctrl.apply_hour(4.0, 0.0)
	assert_almost(ctrl.environment.volumetric_fog_density, _key_density(ctrl), 0.000001, "full mist")
	mist.strength = 0.0
	ctrl.apply_hour(4.0, 0.0)
	assert_true(ctrl.environment.volumetric_fog_density < _key_density(ctrl) * 0.5, "no mist: thinned as usual")
	holder.free()
	ctrl.free()


func test_weather_weight_follows_the_cross_fade() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.CLEAR)
	assert_almost(ctrl.fog_weather_weight(), 0.0, 0.0001, "clear")
	ctrl.force_state(-1, 0)
	ctrl._start_weather_fade(Enums.Weather.FOG)
	ctrl.apply_hour(23.0, ctrl.tuning.weather_fade_s * 0.5)
	assert_almost(ctrl.fog_weather_weight(), 0.5, 0.0001, "half way")
	ctrl.apply_hour(23.0, ctrl.tuning.weather_fade_s)
	assert_almost(ctrl.fog_weather_weight(), 1.0, 0.0001, "fog")
	ctrl.free()
