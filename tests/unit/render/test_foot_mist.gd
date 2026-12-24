extends TestCase
## LOOK-1: mist at the foot of the far wood. Full in rain, storm, drizzle, fog and at dawn, a trace on dry days, none on a
## night or under a combat mist, following the weather cross-fade.

const ENVIRONMENT: String = "res://scenes/world/environment.tscn"

var _env: WorldEnvironmentController
var _haze: FarHaze


func before_each() -> void:
	Game.new_game(1)
	_env = (load(ENVIRONMENT) as PackedScene).instantiate() as WorldEnvironmentController
	_env.follow_clock = false
	_env.grass_on = false
	(Engine.get_main_loop() as SceneTree).root.add_child(_env)
	_haze = _env.get_node("FarHaze") as FarHaze


func after_each() -> void:
	_env.get_parent().remove_child(_env)
	_env.free()


func _mist(hour: float, weather: int) -> float:
	_env.force_state(weather, 1)
	_env.apply_hour(hour)
	_haze.sync()
	var got: float = FarHaze.tree_material(false).get_shader_parameter(&"far_mist")
	return got


func _tuning() -> FarLandTuning:
	return load(FarHaze.TUNING_PATH) as FarLandTuning


func test_full_in_wet_and_foggy_weather_a_trace_when_dry() -> void:
	var most: float = _tuning().mist_max
	for weather: int in [Enums.Weather.RAIN, Enums.Weather.STORM, Enums.Weather.DRIZZLE, Enums.Weather.FOG]:
		assert_almost(_mist(12.0, weather), most, 0.0001, "weather %d" % weather)
	var dry: float = _mist(12.0, Enums.Weather.CLEAR)
	assert_true(dry > 0.0 and dry < most * 0.25, "only a trace on a dry day, got %f" % dry)


func test_dawn_is_full_in_any_weather() -> void:
	assert_almost(_mist(6.5, Enums.Weather.CLEAR), _tuning().mist_max, 0.0001)


func test_none_on_a_night() -> void:
	for weather: int in [Enums.Weather.CLEAR, Enums.Weather.RAIN, Enums.Weather.FOG]:
		for hour: float in [22.0, 0.0, 3.0]:
			assert_almost(_mist(hour, weather), 0.0, 0.0001, "weather %d at %.0f" % [weather, hour])


func test_a_combat_mist_takes_it_away() -> void:
	var t: FarLandTuning = _tuning()
	assert_almost(FarHaze.mist_strength(12.0, 1.0, 0.0, 1.0, t), 0.0, 0.0001)
	assert_almost(FarHaze.mist_strength(12.0, 1.0, 0.0, 0.5, t), 0.5, 0.0001)


func test_it_follows_the_weather_fade_without_a_step() -> void:
	_mist(12.0, Enums.Weather.CLEAR)
	_env.force_state(-1, 0)
	_env._start_weather_fade(Enums.Weather.RAIN)
	var was: float = _env.weather_mix(_tuning().mist_by_weather)
	for i: int in range(1100):
		_env.apply_hour(12.0, _env.tuning.weather_fade_s / 1000.0)
		var now: float = _env.weather_mix(_tuning().mist_by_weather)
		assert_true(now >= was - 0.0001 and now - was < 0.01, "step %d" % i)
		was = now
	assert_almost(was, 1.0, 0.0001)


func test_no_step_over_the_hours() -> void:
	var t: FarLandTuning = _tuning()
	var was: float = FarHaze.mist_strength(0.0, 1.0, 1.0, 0.0, t)
	var h: float = 0.0
	while h < 24.0:
		h += 0.005
		var night: float = WorldEnvironmentController.night_glow_weight(h, _env.tuning)
		var now: float = FarHaze.mist_strength(h, 1.0, night, 0.0, t)
		assert_true(absf(now - was) < 0.02, "a step at %.3f" % h)
		was = now


func test_every_far_shader_takes_it_and_near_ones_do_not() -> void:
	for path: String in ["res://shaders/far_tree.gdshader", "res://shaders/far_terrain.gdshader", "res://shaders/master_world.gdshader",
			"res://src/world/backdrop_rock.gdshader", "res://shaders/far_billboard.gdshader"]:
		assert_true((load(path) as Shader).code.contains("far_fog.gdshaderinc"), path)
	assert_true(load("res://assets/forged/materials/mat_pine.tres") is StandardMaterial3D, "the near trees' crowns take no mist")
	assert_true(_tuning().mist_near_m >= 110.0, "no mist where the trees are still meshes, so no jump at the billboard switch")


func test_the_billboards_follow_the_green_of_the_day() -> void:
	var plain: BaseMaterial3D = load(FarHaze.BILLBOARD_MATERIAL) as BaseMaterial3D
	for hour: float in [12.0, 23.0]:
		_env.force_state(Enums.Weather.CLEAR, 1)
		_env.apply_hour(hour)
		_haze.sync()
		var tint: Color = FarHaze.billboard_material().get_shader_parameter(&"tint")
		assert_true(tint.is_equal_approx(plain.albedo_color), "tint at %.0f" % hour)


func test_the_dead_and_the_tall_billboards_take_it_too() -> void:
	_mist(12.0, Enums.Weather.RAIN)
	var live: ShaderMaterial = FarHaze.billboard_material()
	for path: String in [FarHaze.BILLBOARD_DEAD_MATERIAL, FarHaze.BILLBOARD_TALL_MATERIAL]:
		var own: ShaderMaterial = FarHaze.billboard_material(path)
		assert_ne(live, own)
		var mist: float = own.get_shader_parameter(&"far_mist")
		assert_true(mist > 0.0, path)
		var of_live: float = live.get_shader_parameter(&"far_mist")
		assert_almost(mist, of_live, 0.0001, path)


## The twisted trees are one level drawn 200 m: their bark and leaves take the mist, on a copy of the mesh.
func test_the_far_single_level_trees_take_it() -> void:
	_mist(12.0, Enums.Weather.RAIN)
	var scene: Node = (load("res://assets/library/quaternius-stylized-nature-megakit/models/nature/quaternius-stylized-nature-megakit/lowpoly_nature_quaternius-stylized-nature-megakit_twisted-tree-5_unrigged.glb") as PackedScene).instantiate()
	var found: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mesh: Mesh = found.mesh
	var misted: Mesh = FarHaze.misted_mesh(mesh)
	_haze.sync()
	assert_ne(misted, mesh)
	assert_eq(misted, FarHaze.misted_mesh(mesh), "one copy for all cells")
	assert_eq(misted.get_surface_count(), mesh.get_surface_count())
	for i: int in range(misted.get_surface_count()):
		var mat: ShaderMaterial = misted.surface_get_material(i) as ShaderMaterial
		assert_not_null(mat, "surface %d" % i)
		var mist: float = mat.get_shader_parameter(&"far_mist")
		assert_true(mist > 0.0, "surface %d" % i)
	var shared: ShaderMaterial = load("res://assets/forged/materials/mat_bark.tres") as ShaderMaterial
	assert_ne(shared.get_shader_parameter(&"takes_far_mist"), true, "houses and near bark are as they were")
	scene.free()


## In rain and storm a far opening is all mist: there it is dimmer against the sky, and its top edge more uneven.
func test_the_rain_mist_is_dimmer_and_its_edge_more_uneven() -> void:
	var gain: Array[float] = []
	var edge: Array[float] = []
	for weather: int in [Enums.Weather.FOG, Enums.Weather.RAIN, Enums.Weather.STORM]:
		_mist(12.0, weather)
		var mat: ShaderMaterial = FarHaze.tree_material(false)
		var colour: Vector3 = mat.get_shader_parameter(&"far_mist_color")
		var sky: Vector3 = mat.get_shader_parameter(&"far_sky_horizon")
		var noise: Vector2 = mat.get_shader_parameter(&"far_mist_noise")
		gain.append(colour.y / sky.y)
		edge.append(noise.y)
	assert_true(gain[1] < 0.9 and gain[2] < 0.9, "rain %.2f storm %.2f" % [gain[1], gain[2]])
	assert_true(gain[0] > 1.0, "fog keeps its pale mist: %.2f" % gain[0])
	assert_true(edge[1] > edge[0] and edge[2] > edge[0])
