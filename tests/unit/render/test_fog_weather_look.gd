extends TestCase
## VIS-2: fog weather's dawn. Up to 4:00 the air and halos are the night's, with the depth fog's light dimmed; from 4:00
## to 5:00 the volumetric fog thins and leaves the sky bare and the far fog takes the sky's colour, so nothing far
## stands pale against the sky. At night, under a combat mist and in clear weather every fog value is the plain one.

const STEP_H: float = 0.01
const EPS: float = 0.000001
const EDGES: Array[float] = [3.0, 4.0, 5.0, 7.5, 9.5]   # every start and end of the two dawn windows


func _tuning() -> LightTuning:
	return load("res://content/light/light_tuning.tres") as LightTuning


func _make(weather: int) -> WorldEnvironmentController:
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	(Engine.get_main_loop() as SceneTree).root.add_child(ctrl)
	ctrl.force_state(weather, 1)
	return ctrl


## Volumetric density as the key alone gives it.
func _key_density(ctrl: WorldEnvironmentController) -> float:
	return ctrl.last.volumetric_density * ctrl.tuning.volumetric_scale


## The fog light as the engine uses it: the colour in linear light times the energy (the split between the two may differ).
func _fog_light(env: Environment) -> Color:
	return env.fog_light_color.srgb_to_linear() * env.fog_light_energy


## A display colour with a brightness in it, as the controller writes it: split at its largest channel, then linearised.
func _linear_of(c: Color) -> Color:
	var e: float = maxf(maxf(c.r, maxf(c.g, c.b)), 0.0001)
	return Color(c.r / e, c.g / e, c.b / e).srgb_to_linear() * e


## Every fog value equals the plain one: the clear dawn window's colour match and the key's own volumetric fog.
func _assert_plain(ctrl: WorldEnvironmentController, hour: float, what: String) -> void:
	ctrl.apply_hour(hour, 0.0)
	var env: Environment = ctrl.environment
	var t: LightTuning = ctrl.tuning
	var key: LightKey = ctrl.last
	var w: float = WorldEnvironmentController.fog_match_weight(hour, t)
	var sky: Color = key.sky_horizon_color.lerp(key.sky_top_color, t.fog_match_elevation) * (key.sky_energy * t.fog_match_gain)
	var want: Color = key.fog_color.srgb_to_linear() * key.fog_energy
	want = want.lerp(_linear_of((key.fog_color * key.fog_energy).lerp(sky, w)), WorldEnvironmentController.fog_pale_weight(hour, t))
	# MOOD-2: a clear night has the pale glow on top (none under a combat mist), with its own distances
	var glow: float = 0.0 if what == "mist" else WorldEnvironmentController.night_glow_weight(hour, t)
	want = want.lerp(t.night_glow_color.srgb_to_linear(), glow)
	var got: Color = _fog_light(env)
	for channel: int in range(3):
		var got_c: float = got[channel]
		var want_c: float = want[channel]
		assert_almost(got_c, want_c, 0.0001, "%s %.2f: fog light" % [what, hour])
	assert_almost(env.fog_sky_affect, lerpf(t.fog_sky_affect, t.fog_match_sky_affect, w), EPS, "%s %.2f: depth fog on sky" % [what, hour])
	assert_almost(env.volumetric_fog_density, _key_density(ctrl), EPS, "%s %.2f: density" % [what, hour])
	assert_almost(env.volumetric_fog_sky_affect, 1.0, EPS, "%s %.2f: volumetric on sky" % [what, hour])
	var end: float = lerpf(key.visibility * t.fog_end_mult, t.night_fog_end_m * key.visibility / LightBlend.sample(ctrl._keys, hour).visibility, glow)
	assert_almost(env.fog_depth_end, end, 0.001, "%s %.2f: distance" % [what, hour])


func test_fog_weather_dawn_window_starts_later() -> void:
	var t: LightTuning = _tuning()
	for h: float in [23.0, 0.0, 3.0, 4.0, 9.5, 12.0, 19.0]:
		assert_almost(WorldEnvironmentController.fog_weather_dawn_weight(h, t), 0.0, 0.0001, "outside %f" % h)
	for h: float in [5.0, 6.5, 7.5]:
		assert_almost(WorldEnvironmentController.fog_weather_dawn_weight(h, t), 1.0, 0.0001, "inside %f" % h)
	var mid: float = WorldEnvironmentController.fog_weather_dawn_weight(4.5, t)
	assert_true(mid > 0.0 and mid < 1.0, "ramp %f" % mid)


func test_dawn_in_fog_leaves_the_sky_bare() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.FOG)
	for h: float in [5.0, 6.5]:
		ctrl.apply_hour(h, 0.0)
		assert_true(ctrl.environment.volumetric_fog_sky_affect < 0.5, "sky covered at %f" % h)
		var factor: float = ctrl.environment.volumetric_fog_density / _key_density(ctrl)
		assert_true(factor > 0.0 and factor < 0.25, "density factor %f at %f" % [factor, h])
	ctrl.free()


func test_night_and_early_dawn_in_fog_keep_the_air_and_halos() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.FOG)
	for h: float in [21.0, 23.0, 0.0, 3.0]:
		ctrl.apply_hour(h, 0.0)
		var env: Environment = ctrl.environment
		assert_almost(env.volumetric_fog_density, _key_density(ctrl), EPS, "density %f" % h)
		assert_almost(env.volumetric_fog_sky_affect, 1.0, EPS, "sky %f" % h)
		assert_almost(env.fog_sky_affect, ctrl.tuning.fog_sky_affect, EPS, "no pale colour match %f" % h)
		assert_almost(env.fog_light_energy, ctrl.last.fog_energy, 0.0001, "fog light %f" % h)
	ctrl.free()


## VIS-24: clear weather's pale morning starts at 3:00; fog weather's far fog stays the key's own, dimmed, until 4:00.
func test_no_pale_far_fog_before_fog_weathers_own_dawn() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.FOG)
	for h: float in [3.1, 3.5, 3.9]:
		ctrl.apply_hour(h, 0.0)
		var dim: float = lerpf(1.0, ctrl.tuning.fog_predawn_light_mul, WorldEnvironmentController.fog_predawn_weight(h, ctrl.tuning))
		var want: Color = ctrl.last.fog_color.srgb_to_linear() * (ctrl.last.fog_energy * dim)
		var got: Color = _fog_light(ctrl.environment)
		for channel: int in range(3):
			var got_c: float = got[channel]
			var want_c: float = want[channel]
			assert_almost(got_c, want_c, 0.0001, "fog %.1f: fog light" % h)
	ctrl.free()


func test_at_four_the_halos_stay_and_far_fog_is_dim() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.FOG)
	ctrl.apply_hour(4.0, 0.0)
	var env: Environment = ctrl.environment
	assert_almost(env.volumetric_fog_density, _key_density(ctrl), EPS, "the night's thick air")
	assert_almost(env.volumetric_fog_sky_affect, 1.0, EPS, "halos over the sky")
	assert_almost(env.fog_sky_affect, ctrl.tuning.fog_sky_affect, EPS, "no pale colour match")
	assert_true(env.fog_light_energy < ctrl.last.fog_energy * 0.5, "far things are not lit paler than the covered sky")
	ctrl.apply_hour(4.5, 0.0)
	assert_true(env.volumetric_fog_sky_affect < 0.5, "half way the sky is already bare")
	assert_true(env.fog_sky_affect < lerpf(ctrl.tuning.fog_sky_affect, ctrl.tuning.fog_match_sky_affect, 0.5), "and the pale colour is late")
	ctrl.free()


func test_clear_weather_is_untouched() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.CLEAR)
	for h: float in [3.5, 4.0, 4.5, 5.0, 6.5, 23.0]:
		_assert_plain(ctrl, h, "clear")
	ctrl.free()


func test_a_full_combat_mist_writes_the_plain_values() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.FOG)
	var holder: Node3D = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(holder)
	var mist: AmbushMist = AmbushMist.make(holder, null, AmbushTuning.new())
	mist.strength = 1.0
	for h: float in [3.5, 4.5, 5.0, 23.0]:
		_assert_plain(ctrl, h, "mist")
	mist.strength = 0.0
	ctrl.apply_hour(5.0, 0.0)
	assert_true(ctrl.environment.volumetric_fog_sky_affect < 0.5, "no mist: the dawn values")
	holder.free()
	ctrl.free()


func test_no_jump_at_the_window_edges() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.FOG)
	var env: Environment = ctrl.environment
	for edge: float in EDGES:
		ctrl.apply_hour(edge - STEP_H, 0.0)
		var sky: float = env.volumetric_fog_sky_affect
		var thick: float = env.volumetric_fog_density / _key_density(ctrl)
		var light: Color = _fog_light(env)
		ctrl.apply_hour(edge + STEP_H, 0.0)
		assert_almost(env.volumetric_fog_sky_affect, sky, 0.02, "sky at %f" % edge)
		assert_almost(env.volumetric_fog_density / _key_density(ctrl), thick, 0.02, "density at %f" % edge)
		var now: Color = _fog_light(env)
		for channel: int in range(3):
			var was_c: float = light[channel]
			var now_c: float = now[channel]
			assert_almost(now_c, was_c, 0.02, "fog light at %f" % edge)
	ctrl.free()


func test_weather_weight_follows_the_cross_fade_without_jumps() -> void:
	var ctrl: WorldEnvironmentController = _make(Enums.Weather.CLEAR)
	assert_almost(ctrl.fog_weather_weight(), 0.0, 0.0001, "clear")
	ctrl.force_state(-1, 0)
	ctrl._start_weather_fade(Enums.Weather.FOG)
	ctrl.apply_hour(6.5, ctrl.tuning.weather_fade_s * 0.4)
	var part: float = ctrl.fog_weather_weight()
	assert_true(part > 0.0 and part < 0.5, "part way %f" % part)
	ctrl._start_weather_fade(Enums.Weather.CLEAR)   # broken off before half way
	assert_almost(ctrl.fog_weather_weight(), part, 0.0001, "no jump when the fade turns back")
	ctrl.apply_hour(6.5, ctrl.tuning.weather_fade_s * 0.7)
	part = ctrl.fog_weather_weight()
	ctrl._start_weather_fade(Enums.Weather.FOG)     # and again, past half way
	assert_almost(ctrl.fog_weather_weight(), part, 0.0001, "no jump when it turns again")
	ctrl.apply_hour(6.5, ctrl.tuning.weather_fade_s)
	assert_almost(ctrl.fog_weather_weight(), 1.0, 0.0001, "fog")
	ctrl.free()
