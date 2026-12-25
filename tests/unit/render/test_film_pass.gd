extends TestCase
## MOOD-4: the film pass. Off disables it, the grain runs at its own rate and stands still when paused, the Dream and
## Ire's red edge do not stack with it, and it sits under the interface.


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _make(ctrl: WorldEnvironmentController = null) -> FilmPass:
	var film: FilmPass = FilmPass.new()
	film.controller = ctrl
	_tree().root.add_child(film)
	return film


func _param(film: FilmPass, name: StringName) -> float:
	var v: float = film.material.get_shader_parameter(name)
	return v


func test_the_setting_turns_it_off_fine_and_strong() -> void:
	var was: int = Settings.film_grain
	var film: FilmPass = _make()
	Settings.film_grain = 2
	film.advance(0.0, false)
	assert_true(film.visible, "strong")
	assert_almost(_param(film, &"grain_amp"), 0.030, 0.0001)
	assert_almost(_param(film, &"corner"), 0.50, 0.0001)
	assert_almost(_param(film, &"glow"), 1.5, 0.0001)
	assert_almost(_param(film, &"glow_lo"), 0.15, 0.0001)
	assert_almost(_param(film, &"glow_hi"), 0.6, 0.0001)
	assert_almost(_param(film, &"soft_px"), 2.0, 0.0001)
	Settings.film_grain = 1
	film.advance(0.0, false)
	assert_almost(_param(film, &"grain_amp"), 0.014, 0.0001)
	assert_almost(_param(film, &"corner"), 0.28, 0.0001)
	assert_almost(_param(film, &"glow"), 0.3, 0.0001)
	Settings.film_grain = 0
	assert_almost(Settings.film_values(film.tuning).glow, 0.0, 0.0001, "Off has no glow")
	film.advance(0.0, false)
	assert_false(film.visible, "off: the pass is not drawn, so it reads no screen")
	Settings.film_grain = was
	film.free()


func test_the_setting_is_saved_and_defaults_to_strong() -> void:
	var script: GDScript = load("res://src/autoload/settings.gd") as GDScript
	var fresh: Node = script.new()
	assert_eq(fresh.get("film_grain"), 2, "default")
	var path: String = "user://test_film_settings.cfg"
	fresh.set("film_grain", 1)
	fresh.call("save_settings", path)
	fresh.set("film_grain", 2)
	fresh.call("load_settings", path)
	assert_eq(fresh.get("film_grain"), 1, "read back")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	fresh.free()


func test_grain_speed_does_not_depend_on_the_frame_rate_and_stops_when_paused() -> void:
	var slow: FilmPass = _make()
	var fast: FilmPass = _make()
	for i: int in range(30):
		slow.advance(1.0 / 30.0, false)
	for i: int in range(240):
		fast.advance(1.0 / 240.0, false)
	assert_eq(slow.grain_frame(), 24, "30 fps: 24 pictures in a second")
	assert_eq(fast.grain_frame(), 24, "240 fps: the same")
	for i: int in range(100):
		fast.advance(1.0 / 60.0, true)
	assert_eq(fast.grain_frame(), 24, "paused: it stands still")
	slow.free()
	fast.free()


## The halo is added after the grade, over five mips, each weighted by its own brightness.
func test_the_glow_is_a_wide_halo_with_a_soft_start() -> void:
	var code: String = FileAccess.get_file_as_string(FilmPass.SHADER)
	for part: String in ["uniform float glow_lo", "uniform float glow_hi", "uniform float glow_spread",
			"for (int mip = 2; mip <= 6; mip++)", "smoothstep(glow_lo, glow_hi,", "* glow * (1.0 - col)",
			"mix(grey_glow *", "fire_not_red.x"]:
		assert_true(code.contains(part), part)
	assert_false(code.contains("glow_threshold"))


func test_no_film_over_the_dream() -> void:
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	_tree().root.add_child(ctrl)
	var film: FilmPass = _make(ctrl)
	assert_true(film.visible, "in the valley")
	ctrl.push_override(Environment.new())
	film.advance(0.0, false)
	assert_false(film.visible, "the Dream has its own look")
	ctrl.pop_override()
	film.advance(0.0, false)
	assert_true(film.visible, "back")
	film.free()
	ctrl.free()


func test_ires_red_edge_replaces_the_dark_corners() -> void:
	# The autoloads outlive a test: a surge another one left running starts a new red edge at full (IreVignette._ready).
	Game.new_game(1)
	Soul.update_effects()
	var was: int = Settings.film_grain
	Settings.film_grain = 2
	var film: FilmPass = _make()
	var ire: IreVignette = IreVignette.new()
	_tree().root.add_child(ire)
	film.advance(0.0, false)
	assert_almost(_param(film, &"corner"), 0.50, 0.0001, "quiet: dark corners")
	ire._set_active(true)
	ire.modulate.a = IreVignette.MAX_ALPHA
	film.advance(0.0, false)
	assert_almost(_param(film, &"corner"), 0.0, 0.0001, "the red edge is up: no corners under it")
	ire.modulate.a = IreVignette.MAX_ALPHA * 0.5
	film.advance(0.0, false)
	assert_almost(_param(film, &"corner"), 0.25, 0.0001, "fading: the two cross-fade")
	ire.free()
	film.free()
	Settings.film_grain = was


func test_it_sits_under_the_dream_the_wound_flash_and_the_interface() -> void:
	var t: MoodTuning = load(MoodTuning.PATH) as MoodTuning
	var post: DreamPost = DreamPost.new()
	assert_true(t.film_layer < post.layer, "under the Dream look")
	assert_true(t.film_layer < 6, "under the wound flash")
	var hud: CanvasLayer = (load("res://scenes/ui/hud.tscn") as PackedScene).instantiate() as CanvasLayer
	assert_true(t.film_layer < hud.layer, "under the interface")
	post.free()
	hud.free()


func test_the_pause_menu_steps_the_film_grain_setting() -> void:
	var was: int = Settings.film_grain
	var menu: PauseMenu = PauseMenu.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(menu)
	Settings.film_grain = 0
	for want: int in [1, 2, 0]:
		menu.film_button.pressed.emit()
		assert_eq(Settings.film_grain, want, "Off, Fine, Strong, round")
		assert_true(menu.film_button.text.contains(menu.tr(PauseMenu.FILM_KEYS[want])), "the button says which: %s" % menu.film_button.text)
	menu.free()
	Settings.film_grain = was
