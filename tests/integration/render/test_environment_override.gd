extends TestCase
## PM1-R1: WorldEnvironmentController.push_override / pop_override (a stack) show another Environment, hide sun and
## moon, and restore the world's environment, lights and fog exactly.

var _root: Node3D
var _env: WorldEnvironmentController


func before_each() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node3D.new()
	tree.root.add_child(_root)
	_env = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	_env.follow_clock = false
	_root.add_child(_env)
	_env.apply_hour(12.5, 0.0)


func after_each() -> void:
	_root.get_parent().remove_child(_root)
	_root.free()


func test_override_shows_its_environment_and_hides_the_lights() -> void:
	var dream: Environment = Environment.new()
	_env.push_override(dream)
	assert_true(_env.world_environment.environment == dream, "override shown")
	assert_false(_env.sun.visible, "sun hidden")
	assert_false(_env.moon.visible, "moon hidden")
	assert_eq(_env.override_depth(), 1)
	_env.apply_hour(15.0, 0.0)
	assert_true(_env.world_environment.environment == dream, "still shown after the clock moved")
	assert_false(_env.sun.visible, "sun still hidden")


func test_pop_restores_world_exactly() -> void:
	var fog_before: float = _env.environment.fog_depth_end
	var sun_before: float = _env.sun.light_energy
	var density_before: float = _env.environment.volumetric_fog_density
	_env.push_override(Environment.new())
	_env.pop_override()
	assert_true(_env.world_environment.environment == _env.environment, "world environment back")
	assert_true(_env.sun.visible, "sun back")
	assert_almost(_env.sun.light_energy, sun_before, 0.0001)
	assert_almost(_env.environment.fog_depth_end, fog_before, 0.0001)
	assert_almost(_env.environment.volumetric_fog_density, density_before, 0.000001)


func test_overrides_stack() -> void:
	var a: Environment = Environment.new()
	var b: Environment = Environment.new()
	_env.push_override(a)
	_env.push_override(b)
	assert_true(_env.world_environment.environment == b)
	_env.pop_override()
	assert_true(_env.world_environment.environment == a)
	assert_false(_env.sun.visible)
	_env.pop_override()
	assert_true(_env.world_environment.environment == _env.environment)
	_env.pop_override()   # empty stack: harmless
	assert_eq(_env.override_depth(), 0)


func test_pop_after_the_hour_changed_shows_the_new_hour() -> void:
	_env.push_override(Environment.new())
	_env.apply_hour(0.0, 0.0)
	_env.pop_override()
	assert_almost(_env.environment.fog_depth_end, _env.tuning.night_fog_end_m, 0.001)   # MOOD-2: a clear night's own distance
	assert_false(_env.sun.visible, "midnight: the sun is off")
