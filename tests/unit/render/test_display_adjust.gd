extends TestCase
## Gamma and contrast (DisplayAdjust): the settings file, the pass over the picture and the settings page with its
## night and day pictures and eight grey bands. Nothing here writes user://settings.cfg.

## A file per process: a test run is split over several, and they share user://.
static var TMP: String = "user://test_display_%d.cfg" % OS.get_process_id()


func before_each() -> void:
	Settings.gamma = 1.0
	Settings.contrast = 1.0


func after_each() -> void:
	Settings.gamma = 1.0
	Settings.contrast = 1.0
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _menu() -> PauseMenu:
	var menu: PauseMenu = PauseMenu.new()
	_tree().root.add_child(menu)
	return menu


func _param(m: ShaderMaterial, key: StringName) -> float:
	return JsonUtil.to_float(m.get_shader_parameter(key))


func test_the_values_are_saved_read_back_and_clamped() -> void:
	var script: GDScript = load("res://src/autoload/settings.gd") as GDScript
	var a: Node = script.new()
	a.set("gamma", 1.35)
	a.set("contrast", 0.85)
	var ok: bool = a.call("save_settings", TMP)
	assert_true(ok)
	var b: Node = script.new()
	b.call("load_settings", TMP)
	assert_almost(JsonUtil.to_float(b.get("gamma")), 1.35)
	assert_almost(JsonUtil.to_float(b.get("contrast")), 0.85)
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("video", "gamma", 40.0)
	cfg.set_value("video", "contrast", "high")
	cfg.save(TMP)
	var c: Node = script.new()
	c.call("load_settings", TMP)
	assert_almost(JsonUtil.to_float(c.get("gamma")), Settings.GAMMA_MAX)
	assert_almost(JsonUtil.to_float(c.get("contrast")), 1.0, 0.001, "not a number: the default")
	a.free()
	b.free()
	c.free()


func test_the_pass_draws_nothing_at_the_defaults() -> void:
	var pass_node: DisplayAdjust = DisplayAdjust.new()
	_tree().root.add_child(pass_node)
	assert_false(pass_node.rect.visible)
	Settings.gamma = 1.4
	pass_node.apply()
	assert_true(pass_node.rect.visible)
	assert_almost(_param(pass_node.material, &"gamma_value"), 1.4)
	Settings.gamma = 1.0
	Settings.contrast = 1.2
	pass_node.apply()
	assert_true(pass_node.rect.visible)
	assert_almost(_param(pass_node.material, &"contrast_value"), 1.2)
	Settings.contrast = 1.0
	pass_node.apply()
	assert_false(pass_node.rect.visible)
	pass_node.free()


func test_the_page_has_both_pictures_eight_bands_and_two_live_sliders() -> void:
	var menu: PauseMenu = _menu()
	menu.picture_button.pressed.emit()
	assert_true(menu.picture_page.visible and not menu.settings_page.visible)
	assert_true(menu.night_preview.texture != null and menu.day_preview.texture != null)
	assert_eq(menu.grey_bands.get_child_count(), 8)
	var first: ColorRect = menu.grey_bands.get_child(0) as ColorRect
	var last: ColorRect = menu.grey_bands.get_child(7) as ColorRect
	assert_eq(first.color, Color.BLACK)
	assert_eq(last.color, Color.WHITE)
	menu.gamma_slider.value = 1.5
	menu.contrast_slider.value = 120.0
	assert_almost(Settings.gamma, 1.5)
	assert_almost(Settings.contrast, 1.2)
	assert_almost(_param(menu.preview_material, &"gamma_value"), 1.5)
	assert_almost(_param(menu.display.material, &"contrast_value"), 1.2)
	assert_true(menu.display.rect.visible, "the game behind changes too")
	menu.picture_reset_button.pressed.emit()
	assert_almost(Settings.gamma, 1.0)
	assert_almost(menu.contrast_slider.value, 100.0)
	assert_false(menu.display.rect.visible)
	menu.free()


func test_back_leads_to_the_settings_page_and_the_page_fits_the_screen() -> void:
	if Settings.get("tool_run") != true:           # leaving the page saves: never without the guard
		fail("the test runner is not told apart")
		return
	var view: SubViewport = SubViewport.new()
	view.size = GameMain.REFERENCE_SIZE
	_tree().root.add_child(view)
	var menu: PauseMenu = PauseMenu.new()
	view.add_child(menu)
	menu.root.visible = true
	menu._show_settings()
	menu.picture_button.pressed.emit()
	var need: Vector2 = menu.panel.get_combined_minimum_size()
	assert_true(need.x <= float(view.size.x) and need.y <= float(view.size.y), "fits: %s" % need)
	menu.picture_back_button.pressed.emit()
	assert_true(menu.settings_page.visible and not menu.picture_page.visible)
	menu.free()
	view.free()
