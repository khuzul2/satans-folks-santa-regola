extends TestCase
## The Graphics setting, Low, High and Cinematic: the settings file, the pause menu, and what each level puts on a view
## and on the environment. Files go to their own path and the menu is never closed, so user://settings.cfg is not written.

const ENVIRONMENT_SCENE: String = "res://scenes/world/environment.tscn"

## A file per process: a test run is split over several, and they share user://.
static var TMP: String = "user://test_graphics_%d.cfg" % OS.get_process_id()

var _was: int = 1


func before_each() -> void:
	_was = Settings.graphics_level
	Settings.graphics_level = 1


func after_each() -> void:
	Settings.graphics_level = _was
	GraphicsQuality.apply_viewport(_tree().root, GraphicsQuality.tuning(), _was)
	GraphicsQuality.apply_server(GraphicsQuality.tuning(), _was)
	_tree().paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _fresh() -> Node:
	return (load("res://src/autoload/settings.gd") as GDScript).new()


func _setting(key: String) -> int:
	return JsonUtil.to_int(ProjectSettings.get_setting_with_override(key))


func _matches(view: Viewport, level: int) -> void:
	var t: GraphicsTuning = GraphicsQuality.tuning()
	assert_eq(view.scaling_3d_mode, t.scaling_3d_mode[level], "mode %d" % level)
	assert_almost(view.scaling_3d_scale, t.scaling_3d_scale[level], 0.0001, "scale %d" % level)
	assert_almost(view.fsr_sharpness, t.fsr_sharpness[level], 0.0001, "sharpness %d" % level)
	assert_eq(view.use_taa, t.use_taa[level], "taa %d" % level)
	assert_eq(view.msaa_3d, t.msaa_3d[level], "msaa %d" % level)
	assert_eq(view.screen_space_aa, t.screen_space_aa[level], "screen aa %d" % level)
	assert_eq(view.positional_shadow_atlas_size, t.positional_shadow_size[level], "lamp shadows %d" % level)


func test_a_new_player_has_high() -> void:
	var s: Node = _fresh()
	assert_eq(s.get("graphics_level"), 1)
	s.free()


func test_the_level_is_clamped_and_told_only_when_it_changes() -> void:
	var s: Node = _fresh()
	var told: Array[int] = []
	s.connect(&"graphics_changed", func() -> void: told.append(1))
	s.set("graphics_level", 1)
	assert_eq(told.size(), 0, "no change")
	s.set("graphics_level", 99)
	assert_eq(s.get("graphics_level"), 2)
	s.set("graphics_level", 2)
	assert_eq(told.size(), 1, "one change")
	s.set("graphics_level", -3)
	assert_eq(s.get("graphics_level"), 0)
	assert_eq(told.size(), 2)
	s.free()


func test_each_level_saves_and_loads() -> void:
	for level: int in [0, 1, 2]:
		Settings.graphics_level = level
		assert_true(Settings.save_settings(TMP))
		var cfg: ConfigFile = ConfigFile.new()
		cfg.load(TMP)
		assert_eq(cfg.get_value("video", "graphics_level"), level)
		Settings.graphics_level = (level + 1) % 3
		assert_true(Settings.load_settings(TMP))
		assert_eq(Settings.graphics_level, level)


func test_a_rubbish_level_is_tolerated() -> void:
	for pair: Array in [["plenty", 1], [true, 1], [NAN, 1], [-4, 0], [99, 2], [1.8, 2]]:
		var cfg: ConfigFile = ConfigFile.new()
		cfg.set_value("video", "graphics_level", pair[0])
		cfg.save(TMP)
		Settings.graphics_level = 1
		assert_true(Settings.load_settings(TMP))
		var want: int = pair[1]
		assert_eq(Settings.graphics_level, want, "from %s" % [pair[0]])


func test_a_tool_run_does_not_take_the_players_level() -> void:
	var s: Node = _fresh()
	var tool: bool = s.get("tool_run")
	assert_true(tool)
	s.call("load_settings", Settings.PATH)     # read only: the player's file is never written here
	assert_eq(s.get("graphics_level"), 1)
	s.free()


func test_each_level_reaches_a_view_and_a_prewarm_copies_it() -> void:
	var t: GraphicsTuning = GraphicsQuality.tuning()
	for level: int in [0, 1, 2]:
		var view: SubViewport = SubViewport.new()
		GraphicsQuality.apply_viewport(view, t, level)
		GraphicsQuality.apply_server(t, level)
		_matches(view, level)
		view.free()


func test_a_prewarm_view_takes_the_game_views_settings_with_taa_for_fsr2() -> void:
	var view: SubViewport = SubViewport.new()
	var port: SubViewport = SubViewport.new()
	view.msaa_3d = Viewport.MSAA_2X
	view.scaling_3d_scale = 0.8
	GraphicsQuality.match_view(port, view)
	assert_eq(port.msaa_3d, Viewport.MSAA_2X)
	assert_almost(port.scaling_3d_scale, 0.8, 0.001)
	assert_false(port.use_taa)
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	GraphicsQuality.match_view(port, view)
	assert_eq(port.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR)
	assert_almost(port.scaling_3d_scale, 1.0, 0.001)
	assert_true(port.use_taa, "the pass with motion vectors, as FSR 2 has it")
	view.free()
	port.free()


func test_taa_never_meets_fsr2_and_other_renderers_scale_plainly() -> void:
	var t: GraphicsTuning = GraphicsQuality.tuning().duplicate(true) as GraphicsTuning
	for level: int in [0, 1, 2]:
		assert_false(t.use_taa[level] and t.scaling_3d_mode[level] == Viewport.SCALING_3D_MODE_FSR2, "tuning %d" % level)
		assert_eq(GraphicsQuality.scaling_mode(t, level, "gl_compatibility"), Viewport.SCALING_3D_MODE_BILINEAR)
		assert_eq(GraphicsQuality.scaling_mode(t, level, "forward_plus"), t.scaling_3d_mode[level])
	t.use_taa = [true, true, true] as Array[bool]
	var view: SubViewport = SubViewport.new()
	GraphicsQuality.apply_viewport(view, t, 1)
	assert_false(view.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2 and view.use_taa, "even if the tuning asks")
	view.free()


func test_high_keeps_the_shadows_and_fog_of_the_project() -> void:
	var t: GraphicsTuning = GraphicsQuality.tuning()
	var shadows: String = "rendering/lights_and_shadows/"
	assert_eq(t.directional_shadow_size[1], _setting(shadows + "directional_shadow/size"))
	assert_eq(t.directional_shadow_16_bits, ProjectSettings.get_setting_with_override(shadows + "directional_shadow/16_bits"))
	assert_eq(t.positional_shadow_size[1], _setting(shadows + "positional_shadow/atlas_size"))
	assert_eq(t.directional_shadow_filter[1], _setting(shadows + "directional_shadow/soft_shadow_filter_quality"))
	assert_eq(t.positional_shadow_filter[1], _setting(shadows + "positional_shadow/soft_shadow_filter_quality"))
	assert_eq(t.fog_volume_size[1], _setting("rendering/environment/volumetric_fog/volume_size"))
	assert_eq(t.fog_volume_depth[1], _setting("rendering/environment/volumetric_fog/volume_depth"))
	assert_true(t.ssil[1], "SSIL as before")


func test_cinematic_is_high_plus_only_what_shows() -> void:
	var t: GraphicsTuning = GraphicsQuality.tuning()
	for same: Variant in [t.scaling_3d_scale, t.ssr_steps, t.fog_volume_size, t.fog_volume_depth]:
		assert_eq(same[2], same[1], "costs and does not show: %s" % [same])
	for more: Variant in [t.lamp_shadows, t.tree_range]:
		assert_eq(more[0], more[1], "Low as High: %s" % [more])
		var above: bool = more[2] > more[1]
		assert_true(above, "Cinematic more: %s" % [more])


func test_the_button_goes_round_and_applies_at_once() -> void:
	var quality: GraphicsQuality = GraphicsQuality.new()
	_tree().root.add_child(quality)
	var env: Node = (load(ENVIRONMENT_SCENE) as PackedScene).instantiate()
	var controller: WorldEnvironmentController = env as WorldEnvironmentController
	controller.follow_clock = false
	controller.grass_on = false
	_tree().root.add_child(env)
	var menu: PauseMenu = PauseMenu.new()
	_tree().root.add_child(menu)
	menu.open()
	menu._show_settings()
	assert_eq(menu.graphics_button.get_parent(), menu.settings_list)
	assert_eq(menu.graphics_button.get_index(), 1, "under Display")
	assert_eq(menu.graphics_button.text, "Graphics:  High")
	var round: Array = [[2, "Cinematic"], [0, "Low"], [1, "High"]]
	var notes: Array[String] = []
	for want: Array in round:
		menu.graphics_button.pressed.emit()
		var level: int = want[0]
		assert_eq(Settings.graphics_level, level)
		assert_eq(menu.graphics_button.text, "Graphics:  %s" % want[1])
		assert_false(menu.graphics_note.text.begins_with("UI_") or notes.has(menu.graphics_note.text), "a note of its own")
		notes.append(menu.graphics_note.text)
		_matches(_tree().root, level)
		assert_eq(controller.quality_high, GraphicsQuality.tuning().ssil[level], "quality %d" % level)
		assert_eq(controller.environment.ssil_enabled, GraphicsQuality.tuning().ssil[level], "ssil %d" % level)
		_reflects(controller, level)
	menu.free()
	env.free()
	quality.free()


func test_a_new_environment_starts_on_the_players_level() -> void:
	Settings.graphics_level = 0
	var env: Node = (load(ENVIRONMENT_SCENE) as PackedScene).instantiate()
	var controller: WorldEnvironmentController = env as WorldEnvironmentController
	controller.follow_clock = false
	controller.grass_on = false
	_tree().root.add_child(env)
	assert_false(controller.environment.ssil_enabled)
	_reflects(controller, 0)
	env.free()
	for level: int in [1, 2]:
		Settings.graphics_level = level
		var other: Node = (load(ENVIRONMENT_SCENE) as PackedScene).instantiate()
		var its: WorldEnvironmentController = other as WorldEnvironmentController
		its.follow_clock = false
		its.grass_on = false
		_tree().root.add_child(other)
		_reflects(its, level)
		other.free()


## Low has no screen-space reflections; High and Cinematic have them, and the puddles mirror only then.
func _reflects(controller: WorldEnvironmentController, level: int) -> void:
	var steps: int = [0, 48, 48][level]
	var env: Environment = controller.environment
	assert_eq(GraphicsQuality.tuning().ssr_steps[level], steps, "tuning %d" % level)
	assert_eq(env.ssr_enabled, steps > 0, "ssr %d" % level)
	assert_almost(controller.puddle_mirror, 1.0 if steps > 0 else 0.0, 0.0001, "puddle mirror %d" % level)
	if steps > 0:
		assert_eq(env.ssr_max_steps, steps, "steps %d" % level)
		assert_almost(env.ssr_fade_in, controller.tuning.ssr_fade_in, 0.0001)
		assert_almost(env.ssr_fade_out, controller.tuning.ssr_fade_out, 0.0001)
		assert_almost(env.ssr_depth_tolerance, controller.tuning.ssr_depth_tolerance, 0.0001)


func test_the_dream_has_no_reflections_and_the_puddles_know_it() -> void:
	var env: Node = (load(ENVIRONMENT_SCENE) as PackedScene).instantiate()
	var controller: WorldEnvironmentController = env as WorldEnvironmentController
	controller.follow_clock = false
	controller.grass_on = false
	_tree().root.add_child(env)
	for kind: DreamLook.Kind in [DreamLook.Kind.MIRROR, DreamLook.Kind.SMOKE]:
		var dream: Environment = DreamLook.environment(kind)
		assert_false(dream.ssr_enabled, "the Dream's own environment")
		controller.push_override(dream)
		assert_almost(controller.puddle_mirror, 0.0, 0.0001, "while the Dream is shown")
		controller.pop_override()
		assert_almost(controller.puddle_mirror, 1.0, 0.0001, "back in the valley")
	env.free()
