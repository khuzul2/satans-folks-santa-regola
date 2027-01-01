extends TestCase
## The music and effects volume sliders: bus routing, the settings file and the pause menu.
## Nothing here writes user://settings.cfg: files go to their own path and the menu is never closed.

const BUSES: Array[StringName] = [&"Master", &"Music", &"Sfx", &"Voice"]
const EFFECT_BUSES: Array[StringName] = [&"Ambience", &"World", &"UI", &"Bells", &"Combat"]
const KEYS: Array[String] = ["master_volume", "music_volume", "sfx_volume", "voice_volume"]

## A file per process: a test run is split over several, and they share user://.
static var TMP: String = "user://test_volume_%d.cfg" % OS.get_process_id()

var _was: Dictionary = {}


func before_each() -> void:
	for k: String in KEYS:
		_was[k] = Settings.get(k)
		Settings.set(k, 1.0)
	PauseMenu.apply_volume()


func after_each() -> void:
	for k: String in KEYS:
		Settings.set(k, _was[k])
	PauseMenu.apply_volume()
	Audio.set_combat(false)
	Audio.combat.step(100.0)
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _menu() -> PauseMenu:
	var menu: PauseMenu = PauseMenu.new()
	_tree().root.add_child(menu)
	return menu


func _db(bus_name: StringName) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus_name))


func _muted(bus_name: StringName) -> bool:
	return AudioServer.is_bus_mute(AudioServer.get_bus_index(bus_name))


func _fresh() -> Node:
	return (load("res://src/autoload/settings.gd") as GDScript).new()


func _load(s: Node) -> bool:
	var ok: bool = s.call("load_settings", TMP)
	return ok


func _f(v: Variant) -> float:
	return JsonUtil.to_float(v)


func test_every_bus_reaches_master_through_sfx_or_music() -> void:
	for i: int in range(1, AudioServer.bus_count):
		var send: StringName = AudioServer.get_bus_send(i)
		var at: int = AudioServer.get_bus_index(send)
		assert_true(at >= 0 and at < i, "%s sends to a lower index" % AudioServer.get_bus_name(i))
	for bus_name: StringName in [&"Sfx", &"Music", &"Voice"]:
		assert_eq(AudioServer.get_bus_send(AudioServer.get_bus_index(bus_name)), &"Master", String(bus_name))
	for bus_name: StringName in EFFECT_BUSES:
		assert_eq(AudioServer.get_bus_send(AudioServer.get_bus_index(bus_name)), &"Sfx", String(bus_name))
	assert_eq(AudioServer.get_bus_send(AudioServer.get_bus_index(&"Drone")), &"Music")
	assert_eq(AudioServer.bus_count, EFFECT_BUSES.size() + 5, "Master, Sfx, Music, Voice, Drone and the effects")


func test_no_cue_goes_straight_to_master() -> void:
	var dir: String = "res://content/audio/"
	var count: int = 0
	for file: String in DirAccess.get_files_at(dir):
		if not file.begins_with("cue_"):
			continue
		var cue: AudioCue = load(dir + file.trim_suffix(".remap")) as AudioCue
		count += 1
		assert_true(AudioServer.get_bus_index(cue.bus) > 0, "%s on %s" % [file, cue.bus])
	assert_true(count > 100, "the cues were found")


func test_each_slider_moves_its_own_bus_only() -> void:
	var menu: PauseMenu = _menu()
	var sliders: Array[HSlider] = [menu.volume_slider, menu.music_slider, menu.sfx_slider, menu.voice_slider]
	for i: int in range(sliders.size()):
		assert_almost(sliders[i].step, 0.05)
		sliders[i].value = 0.5
		assert_almost(_f(Settings.get(KEYS[i])), 0.5)
		for j: int in range(BUSES.size()):
			assert_almost(_db(BUSES[j]), linear_to_db(0.5) if i == j else 0.0, 0.01, "%s after %s" % [BUSES[j], KEYS[i]])
		sliders[i].value = 1.0
	menu.free()


func test_zero_is_silent_and_comes_back() -> void:
	var menu: PauseMenu = _menu()
	menu.music_slider.value = 0.0
	assert_true(_muted(&"Music"))
	assert_false(_muted(&"Sfx"))
	menu.sfx_slider.value = 0.0
	assert_true(_muted(&"Sfx"))
	menu.volume_slider.value = 0.0
	assert_true(_db(&"Master") <= -79.0, "master at %f" % _db(&"Master"))
	menu.music_slider.value = 0.5
	menu.sfx_slider.value = 0.5
	assert_false(_muted(&"Music"))
	assert_false(_muted(&"Sfx"))
	menu.free()


func test_combat_ducking_works_under_the_sliders_and_leaves_them() -> void:
	var t: AudioTuning = Audio.tuning
	Settings.music_volume = 0.5
	Settings.sfx_volume = 0.25
	PauseMenu.apply_volume()
	Audio.set_combat(true)
	Audio.combat.step(10.0)
	assert_almost(_db(&"Ambience"), t.duck_ambience_db, 0.01, "beds sink")
	assert_almost(_db(&"Drone"), t.duck_drone_db, 0.01, "the drone sinks")
	assert_almost(_db(&"Music"), linear_to_db(0.5), 0.01)
	assert_almost(_db(&"Sfx"), linear_to_db(0.25), 0.01)
	Audio.set_combat(false)
	Audio.combat.step(100.0)
	assert_almost(_db(&"Ambience"), 0.0, 0.01, "recovered")
	assert_almost(_db(&"Music"), linear_to_db(0.5), 0.01, "the choice stays")
	assert_almost(_db(&"Sfx"), linear_to_db(0.25), 0.01, "the choice stays")


func test_the_volumes_are_saved_and_read_back() -> void:
	var a: Node = _fresh()
	a.set("music_volume", 0.35)
	a.set("sfx_volume", 0.0)
	var saved: bool = a.call("save_settings", TMP)
	assert_true(saved)
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(TMP)
	assert_almost(_f(cfg.get_value("audio", "music_volume")), 0.35)
	var b: Node = _fresh()
	assert_true(_load(b))
	assert_almost(_f(b.get("music_volume")), 0.35)
	assert_almost(_f(b.get("sfx_volume")), 0.0)
	a.free()
	b.free()


func test_an_old_file_loads_and_bad_values_are_clamped() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "master_volume", 0.4)
	cfg.save(TMP)
	var s: Node = _fresh()
	assert_true(_load(s))
	assert_almost(_f(s.get("master_volume")), 0.4)
	assert_almost(_f(s.get("music_volume")), 1.0)
	assert_almost(_f(s.get("sfx_volume")), 1.0)
	cfg.set_value("audio", "music_volume", 7.0)
	cfg.set_value("audio", "sfx_volume", -2.0)
	cfg.save(TMP)
	_load(s)
	assert_almost(_f(s.get("music_volume")), 1.0)
	assert_almost(_f(s.get("sfx_volume")), 0.0)
	cfg.set_value("audio", "music_volume", "loud")
	cfg.set_value("audio", "sfx_volume", NAN)
	cfg.save(TMP)
	_load(s)
	assert_almost(_f(s.get("music_volume")), 1.0, 0.001, "kept")
	assert_almost(_f(s.get("sfx_volume")), 0.0, 0.001, "kept")
	s.free()


func test_the_effects_preview_sounds_once_per_change_while_paused() -> void:
	var menu: PauseMenu = _menu()
	assert_eq(menu.sfx_previews, 0, "not when the page is built")
	menu.music_slider.value = 0.5
	menu.volume_slider.value = 0.5
	assert_eq(menu.sfx_previews, 0, "only the effects slider")
	menu.sfx_slider.value = 0.8                    # a key press
	assert_eq(menu.sfx_previews, 1)
	menu.sfx_slider.drag_started.emit()
	menu.sfx_slider.value = 0.6
	menu.sfx_slider.value = 0.4
	assert_eq(menu.sfx_previews, 1, "not on each drag step")
	menu.sfx_slider.drag_ended.emit(true)
	assert_eq(menu.sfx_previews, 2, "when let go")
	menu.sfx_slider.drag_started.emit()
	menu.sfx_slider.drag_ended.emit(false)
	assert_eq(menu.sfx_previews, 2, "nothing changed")
	assert_eq(AudioServer.get_bus_send(AudioServer.get_bus_index(menu.sfx_preview.bus)), &"Sfx")
	assert_true(menu.sfx_preview.can_process(), "sounds in the menu")
	var was: bool = _tree().paused
	_tree().paused = true
	assert_true(menu.sfx_preview.can_process(), "also while paused")
	_tree().paused = was
	menu.free()


func test_the_new_rows_sit_under_volume_in_the_focus_chain() -> void:
	var was: bool = ExactCuts.enabled
	for exact: bool in [false, true]:
		ExactCuts.enabled = exact
		var menu: PauseMenu = _menu()
		assert_eq(menu.volume_slider.get_node(menu.volume_slider.focus_neighbor_bottom), menu.music_slider)
		assert_eq(menu.music_slider.get_node(menu.music_slider.focus_neighbor_bottom), menu.sfx_slider)
		assert_eq(menu.sfx_slider.get_node(menu.sfx_slider.focus_neighbor_bottom), menu.voice_slider)
		assert_eq(menu.voice_slider.get_node(menu.voice_slider.focus_neighbor_bottom), menu.player_voice_button)
		assert_eq(menu.gameplay_button.get_node(menu.gameplay_button.focus_neighbor_bottom), menu.picture_button)
		# The gore row and the test switch are on the Gameplay page, the gore row between the mouse rows and the switch.
		var under: Control = menu.sensitivity_slider.get_node(menu.sensitivity_slider.focus_neighbor_bottom) as Control   # invert Y
		under = under.get_node(under.focus_neighbor_bottom) as Control
		assert_eq(under, menu.difficulty_button, "the difficulty row, above the gore row")
		under = under.get_node(under.focus_neighbor_bottom) as Control
		if exact:
			var gore: Button = under as Button
			assert_true(gore != null and gore == menu.gore_button and gore.text.begins_with(tr("UI_GORE")), "the gore row")
			assert_eq(gore.get_node(gore.focus_neighbor_top), menu.difficulty_button)
			under = gore.get_node(gore.focus_neighbor_bottom) as Control
		assert_true((under as Button).text.begins_with(tr("UI_CHILDREN_HARM")), "the children switch; exact %s" % exact)
		under = under.get_node(under.focus_neighbor_bottom) as Control
		assert_true((under as Button).text.begins_with(tr("UI_SINGLE_PRESS")), "the single timed press; exact %s" % exact)
		under = under.get_node(under.focus_neighbor_bottom) as Control
		assert_true((under as Button).text.begins_with(tr("UI_HOLD_TOGGLE")), "press instead of hold at the bench; exact %s" % exact)
		under = under.get_node(under.focus_neighbor_bottom) as Control
		var doors: Button = under as Button
		assert_true(doors != null and doors.text.begins_with(tr("UI_TEST_DOORS")), "the test switch for doors comes next; exact %s" % exact)
		assert_eq(doors.get_node(doors.focus_neighbor_bottom), menu.gameplay_back_button)
		assert_eq((menu.music_slider.get_parent().get_child(0) as Label).text, "Music volume")
		assert_eq((menu.sfx_slider.get_parent().get_child(0) as Label).text, "Effects volume")
		menu.free()
	ExactCuts.enabled = was
