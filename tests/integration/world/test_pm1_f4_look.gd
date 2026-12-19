extends TestCase
## PM1-F4: the first dawn is never a storm, WeatherSystem.snap() carries the lamp range, a storm reaches full
## strength, the crossroads ruts have UVs and the shared mud material, the hand lantern reads its numbers
## from the player tuning and wears the kit materials, the interact prompt scales with the viewport.

const DT: float = 1.0 / 60.0
const PLAYER: String = "res://scenes/player/player.tscn"

var _root: Node3D


func after_each() -> void:
	if _root != null:
		_root.get_parent().remove_child(_root)
		_root.free()
		_root = null


func _is_mild(w: int) -> bool:
	return w == Enums.Weather.CLEAR or w == Enums.Weather.FOG


func test_first_dawn_is_never_a_storm_whatever_the_seed() -> void:
	for seed_value: int in range(1, 25):
		Game.new_game(seed_value)
		Game.state.time.weather = Enums.Weather.STORM
		Game.state.time.weather_until = 9999.0
		Clock.wake_to_dawn()
		assert_eq(Game.state.time.day, 1, "first wake is day 1")
		assert_true(_is_mild(Game.state.time.weather), "seed %d dawn weather %d" % [seed_value, Game.state.time.weather])
		Clock.set_hour(11.9)
		assert_true(_is_mild(Game.state.time.weather), "seed %d at 11:54 weather %d" % [seed_value, Game.state.time.weather])


func test_expired_weather_at_the_first_dawn_does_not_roll_a_storm() -> void:
	for seed_value: int in range(1, 25):
		Game.new_game(seed_value)
		Game.state.time.weather_until = 0.0
		Clock.wake_to_dawn()
		assert_true(_is_mild(Game.state.time.weather), "seed %d weather %d" % [seed_value, Game.state.time.weather])


func test_console_storm_on_the_first_morning_is_kept() -> void:
	Game.new_game(1)
	Clock.wake_to_dawn()
	Clock.debug_set_weather(Enums.Weather.STORM)
	Clock.set_hour(8.0)
	assert_eq(Game.state.time.weather, Enums.Weather.STORM, "debug weather beats the script")


func test_snap_applies_the_rain_lamp_multiplier() -> void:
	Game.new_game(1)
	_root = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_root)
	var weather: WeatherSystem = (load("res://scenes/world/weather/weather_system.tscn") as PackedScene).instantiate() as WeatherSystem
	weather.follow_clock = false
	weather.follow_tree = false
	_root.add_child(weather)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.omni_range = 10.0
	lamp.add_to_group(GroupNames.LAMP)
	_root.add_child(lamp)
	weather.force_weather(Enums.Weather.RAIN)
	weather.snap()
	assert_almost(weather.lamp_range_multiplier(), Clock.tuning.rain_light_range_multiplier, 0.001)
	assert_almost(lamp.omni_range, 10.0 * Clock.tuning.rain_light_range_multiplier, 0.001)


func test_storm_reaches_full_strength() -> void:
	Game.new_game(1)
	_root = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_root)
	var camera: Camera3D = Camera3D.new()
	_root.add_child(camera)
	var weather: WeatherSystem = (load("res://scenes/world/weather/weather_system.tscn") as PackedScene).instantiate() as WeatherSystem
	weather.follow_clock = false
	weather.follow_tree = false
	weather.camera_override = camera
	_root.add_child(weather)
	weather.force_weather(Enums.Weather.STORM)
	for i: int in range(roundi(6.0 / DT)):
		weather.update(DT)
	assert_almost(weather.rain_intensity(), 1.0, 0.001, "rain layer full")
	var rain: GPUParticles3D = weather.get_node("Rain") as GPUParticles3D
	assert_almost(rain.amount_ratio, 1.0, 0.001, "the whole particle budget")


func test_ruts_have_uvs_and_the_shared_mud_material() -> void:
	var ruts: CrossroadsRuts = CrossroadsRuts.new()
	var field: HeightField = HeightField.shared()
	ruts.position = Vector3(0.0, field.height_at(0.0, 196.0), 196.0)
	_root = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_root)
	_root.add_child(ruts)
	assert_true(ruts.ribbon_count >= 2, "ribbons built")
	for child: Node in ruts.get_children():
		var mi: MeshInstance3D = child as MeshInstance3D
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		assert_eq(uvs.size(), verts.size(), "one UV per vertex")
		assert_true(mi.material_override is ShaderMaterial, "kit mud shader material, not a flat white")


func test_lantern_takes_its_numbers_from_the_tuning_and_wears_kit_materials() -> void:
	Game.new_game(1)
	_root = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_root)
	var p: Player = (load(PLAYER) as PackedScene).instantiate() as Player
	_root.add_child(p)
	var tuning: PlayerTuning = p.tuning
	assert_almost(p.lantern.flame.base_energy, tuning.lantern_energy, 0.0001)
	assert_almost(p.lantern.flame.omni_range, tuning.lantern_range, 0.001)
	assert_true(tuning.lantern_raised_pos.x < 0.0, "hangs on the left: the off hand holds the light (game-design.md 8.4)")
	var kit: int = 0
	var stack: Array[Node] = [p.lantern]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi != null:
			for s: int in range(mi.mesh.get_surface_count()):
				if mi.get_surface_override_material(s) is ShaderMaterial:
					kit += 1
	assert_true(kit >= 3, "iron, pewter and glow surfaces carry kit materials (%d)" % kit)


func test_interact_prompt_font_follows_the_viewport_height() -> void:
	var prompt: InteractPrompt = InteractPrompt.new()
	var host: SubViewport = SubViewport.new()
	host.size = Vector2i(1600, 900)
	_root = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_root)
	_root.add_child(host)
	host.add_child(prompt)
	var small: int = prompt.label.get_theme_font_size(&"font_size")
	assert_true(small >= 21 and small <= 23, "22 px at 900p, got %d" % small)
	host.size = Vector2i(1920, 1080)
	prompt.call("_layout")
	assert_true(prompt.label.get_theme_font_size(&"font_size") > small, "grows with the viewport")
	assert_not_null(prompt.plate, "dark backing plate")
