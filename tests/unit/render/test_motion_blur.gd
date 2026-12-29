extends TestCase
## P3-172: the motion blur's rules. The smear is the same at any frame rate and capped, cuts are told from turns, it is
## off on Graphics Low, with the setting off and while paused, and without a renderer it stays quiet.

const WIDTH: float = 1920.0

var _setting: bool = true
var _level: int = 1


func before_each() -> void:
	_setting = Settings.motion_blur
	_level = Settings.graphics_level
	Settings.motion_blur = true
	Settings.graphics_level = 1


func after_each() -> void:
	Settings.motion_blur = _setting
	Settings.graphics_level = _level
	_tree().paused = false


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _tuning() -> MotionBlurTuning:
	return load(MotionBlurTuning.PATH) as MotionBlurTuning


func _length(px_per_s: float, fps: float) -> float:
	return MotionBlur.length_px(px_per_s / fps, 1.0 / fps, WIDTH, _tuning())


func test_the_same_smear_at_any_frame_rate() -> void:
	var at_24: float = _length(1200.0, 24.0)
	assert_true(at_24 > 0.0, "a fast turn smears")
	for fps: float in [30.0, 60.0, 144.0, 240.0]:
		assert_almost(_length(1200.0, fps), at_24, 0.01, "%d fps" % roundi(fps))
	assert_almost(MotionBlur.shutter_ratio(1.0 / 24.0, _tuning()), 0.5, 0.001, "a 180 degree shutter at 24 fps")
	assert_almost(MotionBlur.shutter_ratio(0.0, _tuning()), 0.0)


func test_calm_looking_stays_sharp() -> void:
	# 30 degrees a second in the middle of a 75 degree view at 1920 px: about 370 px a second
	assert_almost(_length(370.0, 60.0), 0.0)


func test_the_smear_is_capped_with_a_soft_knee() -> void:
	var cap: float = _tuning().cap_share * WIDTH
	var before: float = 0.0
	for speed: float in [500.0, 1000.0, 1500.0, 2000.0, 4000.0, 20000.0]:
		var long: float = _length(speed, 60.0)
		assert_true(long >= before, "never shorter when faster (%d)" % roundi(speed))
		assert_true(long <= cap, "capped (%d)" % roundi(speed))
		before = long
	assert_almost(before, cap, 0.5, "a whip turn reaches the cap")


func test_a_tile_is_at_least_the_longest_smear_at_any_resolution() -> void:
	var t: MotionBlurTuning = _tuning()
	for width: int in [1280, 1920, 2560, 3840]:
		for scale: float in [0.5, 0.67, 0.77, 1.0]:
			var velocity_width: int = (roundi(float(width) * scale) + 1) >> 1
			var k: int = MotionBlurVelocity.tile_texels(velocity_width, t.cap_share)
			var tile_px: float = float(k) * float(width) / float(velocity_width)
			var longest: float = MotionBlur.length_px(100000.0, 1.0 / 60.0, float(width), t)
			assert_true(tile_px >= longest, "%d wide at %.2f: tile %.1f px, smear %.1f px" % [width, scale, tile_px, longest])
			assert_true(tile_px < longest * 1.2, "and not much more (%d at %.2f)" % [width, scale])


func test_a_cut_is_a_jump_or_a_snap_turn_within_one_frame() -> void:
	var t: MotionBlurTuning = _tuning()
	var at: Transform3D = Transform3D(Basis.IDENTITY, Vector3(400.0, 2.0, -300.0))
	assert_false(MotionBlur.is_cut(at, at, t))
	assert_false(MotionBlur.is_cut(at, at.translated(Vector3(1.9, 0.0, 0.0)), t))
	assert_true(MotionBlur.is_cut(at, at.translated(Vector3(2.1, 0.0, 0.0)), t))
	assert_false(MotionBlur.is_cut(at, Transform3D(Basis(Vector3.UP, deg_to_rad(39.0)), at.origin), t))
	assert_true(MotionBlur.is_cut(at, Transform3D(Basis(Vector3.UP, deg_to_rad(41.0)), at.origin), t))


func test_off_on_low_with_the_setting_off_and_while_paused() -> void:
	var blur: MotionBlur = MotionBlur.new()
	_tree().root.add_child(blur)
	assert_true(blur.wanted(), "High, setting on")
	Settings.graphics_level = 2
	assert_true(blur.wanted(), "Cinematic")
	Settings.graphics_level = 0
	assert_false(blur.wanted(), "Low")
	Settings.graphics_level = 1
	Settings.motion_blur = false
	assert_false(blur.wanted(), "setting off")
	Settings.motion_blur = true
	_tree().paused = true
	assert_false(blur.wanted(), "paused")
	_tree().paused = false
	blur.free()


func test_over_the_dream_it_is_off_as_the_film_pass_is() -> void:
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	_tree().root.add_child(ctrl)
	var blur: MotionBlur = MotionBlur.new()
	blur.controller = ctrl
	_tree().root.add_child(blur)
	assert_true(blur.wanted())
	ctrl.push_override(Environment.new())
	assert_false(blur.wanted(), "the Dream keeps its own look")
	ctrl.pop_override()
	assert_true(blur.wanted())
	blur.free()
	ctrl.free()


func test_without_a_renderer_nothing_is_made_or_left_on_the_camera() -> void:
	if RenderingServer.get_rendering_device() != null:
		return
	var camera: Camera3D = Camera3D.new()
	_tree().root.add_child(camera)
	camera.make_current()
	var blur: MotionBlur = MotionBlur.new()
	_tree().root.add_child(blur)
	for i: int in range(6):
		blur.advance(1.0 / 60.0)
	assert_null(blur.effect, "no compositor effect")
	assert_null(camera.compositor, "nothing on the camera")
	assert_false(blur.rect.visible, "no pass")
	blur.free()
	camera.free()


func test_it_sits_under_the_gamma_and_film_passes() -> void:
	var mood: MoodTuning = load(MoodTuning.PATH) as MoodTuning
	assert_true(_tuning().layer < DisplayAdjust.LAYER_PICTURE)
	assert_true(_tuning().layer < mood.film_layer)


func test_the_setting_is_saved_defaults_to_on_and_has_a_row() -> void:
	var script: GDScript = load("res://src/autoload/settings.gd") as GDScript
	var fresh: Node = script.new()
	assert_eq(fresh.get("motion_blur"), true, "default")
	var path: String = "user://test_motion_blur_%d.cfg" % OS.get_process_id()
	fresh.set("motion_blur", false)
	fresh.call("save_settings", path)
	fresh.set("motion_blur", true)
	fresh.call("load_settings", path)
	assert_eq(fresh.get("motion_blur"), false, "read back")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	fresh.free()
	var menu: PauseMenu = PauseMenu.new()
	_tree().root.add_child(menu)
	var row: Button = null
	for n: Node in menu.settings_list.get_children():
		var b: Button = n as Button
		if b != null and b.text.begins_with(menu.tr(&"UI_MOTION_BLUR") + ":"):
			row = b
	assert_not_null(row, "a Motion blur row")
	if row != null:
		row.button_pressed = false
		assert_false(Settings.motion_blur, "the row turns it off")
		row.button_pressed = true
		assert_true(Settings.motion_blur)
	menu.free()
