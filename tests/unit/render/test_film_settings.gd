extends TestCase
## VIS-28: the film texture as graphics settings. Presets, the Custom sliders, the settings file and the pause menu.
## Nothing here writes user://settings.cfg: files go to their own paths and the menu is never closed.

## A file per process: a test run is split over several, and they share user://.
static var TMP: String = "user://test_vis28_%d.cfg" % OS.get_process_id()
const SLIDER_KEYS: Array[String] = ["film_strength", "film_size_px", "film_corners", "film_edges"]
const KEPT: Array[String] = ["film_grain", "film_base", "film_strength", "film_size_px", "film_corners", "film_edges"]

var _was: Dictionary = {}


func before_each() -> void:
	for k: String in KEPT:
		_was[k] = Settings.get(k)
	Settings.film_grain = Settings.FILM_STRONG


func after_each() -> void:
	for k: String in KEPT:
		Settings.set(k, _was[k])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _tuning() -> MoodTuning:
	return load(MoodTuning.PATH) as MoodTuning


## A settings object of its own, as a new player has it.
func _fresh() -> Node:
	return (load("res://src/autoload/settings.gd") as GDScript).new()


func _write(values: Dictionary) -> void:
	var cfg: ConfigFile = ConfigFile.new()
	for k: String in values:
		cfg.set_value("video", k, values[k])
	cfg.save(TMP)


func _menu(parent: Node = null) -> PauseMenu:
	var menu: PauseMenu = PauseMenu.new()
	(parent if parent != null else _tree().root as Node).add_child(menu)
	return menu


func _load(s: Node, path: String = TMP) -> bool:
	var ok: bool = s.call("load_settings", path)
	return ok


func _save(s: Node) -> bool:
	var ok: bool = s.call("save_settings", TMP)
	return ok


## A number of a settings object or of a settings file.
func _f(v: Variant) -> float:
	var f: float = v
	return f


## The drawn values are exactly the tuning's numbers for that preset.
func _is_preset(s: Node, level: int, what: String) -> void:
	var t: MoodTuning = _tuning()
	var v: FilmValues = s.call("film_values", t)
	assert_eq(v.grain_amp, t.grain_amplitude[level], "%s: grain" % what)
	assert_eq(v.grain_px, t.grain_size_px, "%s: size" % what)
	assert_eq(v.corner, t.corner_dark[level], "%s: corners" % what)
	assert_eq(v.soft_px, t.edge_soft_px[level], "%s: edges" % what)
	assert_eq(v.glow, t.glow[level], "%s: glow" % what)


func test_a_new_player_gets_the_strong_preset_exactly() -> void:
	var s: Node = _fresh()
	_is_preset(s, 2, "new player")
	assert_false(_load(s, "user://no_such_file_vis28.cfg"), "no file")
	_is_preset(s, 2, "no file")
	s.free()


func test_a_file_from_before_the_sliders_keeps_its_look() -> void:
	for level: int in [0, 1, 2]:
		_write({"film_grain": level})
		var s: Node = _fresh()
		assert_true(_load(s))
		assert_eq(s.get("film_grain"), level)
		_is_preset(s, level, "old file %d" % level)
		s.free()


func test_custom_values_come_back_from_the_file() -> void:
	var a: Node = _fresh()
	a.set("film_grain", 1)
	a.call("film_customise", _tuning())
	a.set("film_strength", 1.6)
	a.set("film_size_px", 2.4)
	a.set("film_corners", 0.35)
	a.set("film_edges", 0.0)
	assert_true(_save(a))
	var b: Node = _fresh()
	assert_true(_load(b))
	assert_eq(b.get("film_grain"), Settings.FILM_CUSTOM)
	assert_eq(b.get("film_base"), 1, "the preset it started from")
	for k: String in SLIDER_KEYS:
		assert_almost(_f(b.get(k)), _f(a.get(k)), 0.00001, k)
	a.free()
	b.free()


func test_a_saved_preset_writes_its_own_values() -> void:
	var s: Node = _fresh()
	s.set("film_grain", 1)
	_save(s)
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(TMP)
	var t: MoodTuning = _tuning()
	assert_almost(_f(cfg.get_value("video", "film_strength")), t.grain_amplitude[1] / t.grain_amplitude[2])
	assert_almost(_f(cfg.get_value("video", "film_size_px")), t.grain_size_px)
	assert_almost(_f(cfg.get_value("video", "film_corners")), t.corner_dark[1] / t.corner_dark[2])
	assert_almost(_f(cfg.get_value("video", "film_edges")), t.edge_soft_px[1] / t.edge_soft_px[2])
	s.free()


func test_values_out_of_range_are_clamped() -> void:
	_write({"film_grain": 3, "film_strength": 9.0, "film_size_px": 0.2, "film_corners": -1.0, "film_edges": 40,
			"film_base": 12})
	var s: Node = _fresh()
	_load(s)
	assert_eq(s.get("film_strength"), 2.0)
	assert_eq(s.get("film_size_px"), 1.0)
	assert_eq(s.get("film_corners"), 0.0)
	assert_eq(s.get("film_edges"), 1.0)
	assert_eq(s.get("film_base"), 2)
	_write({"film_grain": 99})
	_load(s)
	assert_eq(s.get("film_grain"), Settings.FILM_CUSTOM)
	_write({"film_grain": -4})
	_load(s)
	assert_eq(s.get("film_grain"), 0)
	s.free()


func test_not_a_number_and_wrong_types_give_the_starting_preset() -> void:
	_write({"film_grain": 3, "film_base": "fine", "film_strength": NAN, "film_size_px": "big", "film_corners": true,
			"film_edges": INF})
	var s: Node = _fresh()
	assert_true(_load(s), "the file reads")
	var t: MoodTuning = _tuning()
	var v: FilmValues = s.call("film_values", t)
	assert_almost(v.grain_amp, t.grain_amplitude[2], 0.000001)
	assert_almost(v.grain_px, t.grain_size_px)
	assert_almost(v.corner, t.corner_dark[2])
	assert_almost(v.soft_px, t.edge_soft_px[2])
	for bad: Variant in ["strong", NAN, true, [1]]:
		_write({"film_grain": bad})
		var other: Node = _fresh()
		_load(other)
		assert_eq(other.get("film_grain"), 2, "film_grain = %s keeps the default" % str(bad))
		other.free()
	s.free()


func test_the_pass_draws_the_custom_values_and_nothing_at_zero() -> void:
	var t: MoodTuning = _tuning()
	var film: FilmPass = FilmPass.new()
	_tree().root.add_child(film)
	Settings.film_customise(t)
	Settings.film_strength = 2.0
	Settings.film_size_px = 3.0
	Settings.film_corners = 0.5
	Settings.film_edges = 0.25
	film.advance(0.0, false)
	assert_true(film.visible)
	var want: Dictionary = {&"grain_amp": 0.060, &"grain_px": 3.0, &"corner": 0.25, &"soft_px": 0.5, &"glow": 1.8}
	for k: StringName in want:
		var got: float = film.material.get_shader_parameter(k)
		assert_almost(got, _f(want[k]), 0.0001, str(k))
	Settings.film_strength = 0.0
	Settings.film_corners = 0.0
	Settings.film_edges = 0.0
	film.advance(0.0, false)
	assert_false(film.visible, "nothing to draw: the pass reads no screen")
	Settings.film_edges = 0.05
	film.advance(0.0, false)
	assert_true(film.visible, "one value is enough")
	film.free()


func test_choosing_a_preset_sets_the_sliders() -> void:
	Settings.film_grain = 0
	var menu: PauseMenu = _menu()
	var want: Array = [[0.0, 1.5, 0.0, 0.0], [45.0, 1.5, 55.0, 50.0], [100.0, 1.5, 100.0, 100.0]]
	for level: int in [1, 2, 0]:
		menu.film_button.pressed.emit()
		assert_eq(Settings.film_grain, level, "a preset stays a preset")
		var sliders: Array[HSlider] = [menu.strength_slider, menu.size_slider, menu.corners_slider, menu.edges_slider]
		for i: int in range(sliders.size()):
			assert_almost(sliders[i].value, _f(want[level][i]), 5.0 if i != 1 else 0.001, "preset %d slider %d" % [level, i])
	menu.free()


func test_moving_a_slider_makes_it_custom_and_keeps_the_rest() -> void:
	var t: MoodTuning = _tuning()
	for name: String in ["strength_slider", "size_slider", "corners_slider", "edges_slider"]:
		Settings.film_grain = 1
		var menu: PauseMenu = _menu()
		var slider: HSlider = menu.get(name)
		slider.value = slider.max_value
		assert_eq(Settings.film_grain, Settings.FILM_CUSTOM, name)
		assert_true(menu.film_button.text.contains(menu.tr(&"UI_FILM_CUSTOM")), menu.film_button.text)
		var v: FilmValues = Settings.film_values(t)
		if name != "strength_slider":
			assert_almost(v.grain_amp, t.grain_amplitude[1], 0.000001, "%s keeps the grain of Fine" % name)
		if name != "size_slider":
			assert_almost(v.grain_px, t.grain_size_px, 0.000001, name)
		if name != "corners_slider":
			assert_almost(v.corner, t.corner_dark[1], 0.000001, name)
		if name != "edges_slider":
			assert_almost(v.soft_px, t.edge_soft_px[1], 0.000001, name)
		assert_almost(v.glow, t.glow[1], 0.000001, "the glow of Fine stays")
		menu.free()
	assert_almost(Settings.film_edges, 1.0)


func test_the_button_goes_from_custom_to_a_preset() -> void:
	var menu: PauseMenu = _menu()
	menu.strength_slider.value = 150.0
	assert_eq(Settings.film_grain, Settings.FILM_CUSTOM)
	assert_almost(Settings.film_strength, 1.5)
	menu.film_button.pressed.emit()
	assert_eq(Settings.film_grain, 0, "the round starts again at Off")
	assert_almost(menu.strength_slider.value, 0.0)
	menu.free()


## With the exact cuts the Gameplay page has one row more, Gore (P3-61 trial); this page is the same either way.
func test_up_and_down_walk_every_row_in_order() -> void:
	var was: bool = ExactCuts.enabled
	for exact: bool in [false, true]:
		ExactCuts.enabled = exact
		var menu: PauseMenu = _menu()
		var seen: Array[Control] = []
		var at: Control = menu.back_button
		for i: int in range(20):
			at = at.get_node(at.focus_neighbor_bottom) as Control
			seen.append(at)
			if at == menu.back_button:
				break
		assert_eq(seen.size(), 17, "display mode, graphics, motion blur, 5 sliders, the player's voice, Gameplay, gamma and contrast, the preset, 4 film sliders, Back; exact %s" % exact)
		assert_eq(seen.slice(11, 16), [menu.film_button, menu.strength_slider, menu.size_slider, menu.corners_slider,
				menu.edges_slider])
		assert_eq(seen[0], menu.window_button)
		assert_eq(seen[1], menu.graphics_button)
		assert_true((seen[2] as Button).text.begins_with(menu.tr(&"UI_MOTION_BLUR")), "the motion blur row")
		assert_eq(seen[6], menu.sfx_slider)
		assert_eq(seen[7], menu.voice_slider)
		assert_eq(seen[8], menu.player_voice_button)
		assert_eq(seen[9], menu.gameplay_button)
		assert_eq(seen[10], menu.picture_button)
		var rows: Array[Control] = []
		var row: Control = menu.gameplay_back_button
		for i: int in range(20):
			row = row.get_node(row.focus_neighbor_bottom) as Control
			rows.append(row)
			if row == menu.gameplay_back_button:
				break
		var more: int = 1 if exact else 0
		assert_eq(rows.size(), 8 + more, "sensitivity, invert, difficulty, gore, children, single press, hold toggle, test doors, Back; exact %s" % exact)
		assert_eq(rows[0], menu.sensitivity_slider)
		if exact:
			var gore: Button = rows[3] as Button
			assert_true(gore != null and gore == menu.gore_button and gore.text.begins_with(menu.tr(&"UI_GORE")), "the gore row")
		assert_eq(menu.back_button.get_node(menu.back_button.focus_neighbor_top), menu.edges_slider)
		menu.free()
	ExactCuts.enabled = was


func test_the_settings_page_fits_the_screen_also_with_large_text() -> void:
	var view: SubViewport = SubViewport.new()
	view.size = GameMain.REFERENCE_SIZE               # the interface is laid out at this size on every 16:9 screen
	_tree().root.add_child(view)
	var menu: PauseMenu = _menu(view)
	menu.root.visible = true
	menu._show_settings()
	assert_true(menu.panel.get_combined_minimum_size().y <= float(view.size.y), "fits: %s" % menu.panel.get_combined_minimum_size())
	var whole: float = menu.settings_list.get_combined_minimum_size().y
	var big: Theme = UiTheme.get_theme().duplicate() as Theme
	big.default_font_size = 60
	menu.root.theme = big
	menu._show_settings()
	assert_true(menu.panel.get_combined_minimum_size().y <= float(view.size.y), "large text fits: %s" % menu.panel.get_combined_minimum_size())
	assert_true(menu.settings_scroll.custom_minimum_size.y < menu.settings_list.get_combined_minimum_size().y, "and scrolls")
	assert_true(whole > 0.0)
	menu.free()
	view.free()


func test_the_game_behind_is_dimmed_on_the_main_page_only() -> void:
	if Settings.get("tool_run") != true:           # leaving the page saves: never without the guard
		fail("the test runner is not told apart")
		return
	var menu: PauseMenu = _menu()
	menu._show_settings()
	assert_true(menu.dim.color.a <= 0.1, "settings page: %s" % menu.dim.color.a)
	menu.back_button.pressed.emit()
	assert_almost(menu.dim.color.a, 0.62, 0.001, "back on the main page")
	menu._show_settings()
	menu.open()
	assert_almost(menu.dim.color.a, 0.62, 0.001, "opened again")
	menu.close()
	_tree().paused = false
	menu.free()


func _yes(run: Callable, engine: PackedStringArray, user: PackedStringArray) -> bool:
	var got: bool = run.call(engine, user)
	return got


func test_tools_are_told_apart_from_the_game() -> void:
	var none: PackedStringArray = PackedStringArray()
	var script: GDScript = load("res://src/autoload/settings.gd") as GDScript
	var run: Callable = func(engine: PackedStringArray, user: PackedStringArray) -> bool:
		var got: bool = script.call("started_by_tools", engine, user)
		return got
	for scene: String in ["res://tests/framework/run_tests.tscn", "res://tools/capture/mood_capture.tscn",
			"res://tools/validate/content.tscn"]:
		assert_true(_yes(run, PackedStringArray(["--path", ".", scene]), none), scene)
	assert_true(_yes(run, none, PackedStringArray(["--sr-background"])), "a background bot")
	assert_false(_yes(run, none, none), "an exported game")
	assert_false(_yes(run, PackedStringArray(["--path", ".", "res://scenes/main.tscn"]), PackedStringArray(["--seed=3"])),
			"the game")


## Guarded: without the guard in place save_settings() would write the player's file, so it is not called then.
func test_this_run_cannot_write_the_players_file() -> void:
	var guarded: bool = Settings.get("tool_run") == true
	assert_true(guarded, "the test runner is a tool run")
	if not guarded:
		return
	var before: String = FileAccess.get_file_as_string(Settings.PATH)
	var was: float = Settings.fov
	Settings.fov = 61.0
	assert_false(Settings.save_settings(), "nothing written")
	assert_false(Settings.save_settings(Settings.PATH), "nor when the path is named")
	Settings.fov = was
	assert_eq(FileAccess.get_file_as_string(Settings.PATH), before, "the file is as it was")
	assert_true(Settings.save_settings(TMP), "a file of a test's own is written")
