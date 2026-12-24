extends TestCase
## The pure music decisions and the track table.

var _t: MusicTuning = load(MusicTuning.PATH) as MusicTuning


func _sounding(level: int) -> Dictionary[StringName, float]:
	var out: Dictionary[StringName, float] = {}
	var mix: Dictionary[StringName, float] = MusicRules.shadow_mix(level, -8.0)
	for id: StringName in mix:
		if mix[id] > MusicRules.SILENT_DB:
			out[id] = mix[id]
	return out


func test_shadow_layer_table() -> void:
	for level: int in [0, 1, 2, 3, 4]:
		var s: Dictionary[StringName, float] = _sounding(level)
		assert_eq(s.size(), maxi(level, 1), "Shadow %d" % level)
		for i: int in range(maxi(level, 1)):
			assert_eq(s.get(MusicRules.SHADOW_STEMS[i], -1.0), 0.0, "layer %d at Shadow %d" % [i + 1, level])
	var five: Dictionary[StringName, float] = _sounding(5)
	assert_eq(five.size(), 6)
	assert_eq(five[&"03_shadow_layer6"], -8.0, "the core drums are low at 5")
	var six: Dictionary[StringName, float] = _sounding(6)
	assert_eq(six.size(), 7)
	assert_eq(six[&"03_shadow_layer6"], 0.0)
	assert_true(six.has(&"03_shadow_layer6_wail"))


func test_priorities_are_in_order() -> void:
	var order: Array[int] = [MusicRules.Priority.CUE, MusicRules.Priority.PLACE, MusicRules.Priority.STINGER,
			MusicRules.Priority.RITUAL, MusicRules.Priority.FIGHT, MusicRules.Priority.ENDING, MusicRules.Priority.SIN]
	for i: int in range(1, order.size()):
		assert_true(order[i] > order[i - 1])


func test_takes_and_acts() -> void:
	assert_eq([MusicRules.act(1), MusicRules.act(2), MusicRules.act(3), MusicRules.act(4), MusicRules.act(5), MusicRules.act(6)],
			[1, 1, 2, 2, 3, 3])
	assert_eq(MusicRules.takes("dusk", 3), [&"07_dusk_act2_a", &"07_dusk_act2_b"] as Array[StringName])
	assert_eq(MusicRules.takes("dawn", 1), [&"08_dawn_act1"] as Array[StringName])
	assert_eq(MusicRules.takes("dawn", 4), [&"08_dawn_act2_a", &"08_dawn_act2_b"] as Array[StringName])
	assert_eq(MusicRules.sun_track(1), &"")
	assert_eq(MusicRules.sun_track(4), &"09_sun_goes_black_level4")
	assert_eq(MusicRules.village_track(4, 5), &"28_village_day")
	assert_eq(MusicRules.village_track(5, 5), &"28_village_fallen")


func test_some_evenings_are_deterministic() -> void:
	var yes: int = 0
	for day: int in range(300):
		var a: bool = MusicRules.some_evening(1, 1, day, "dusk", 2)
		assert_eq(a, MusicRules.some_evening(1, 1, day, "dusk", 2))
		yes += 1 if a else 0
	assert_true(yes > 110 and yes < 190, "about every second evening (%d of 300)" % yes)


func _on(r: Array) -> bool:
	var on: bool = r[0]
	return on


func test_drums_have_hysteresis() -> void:
	var r: Array = MusicRules.drums(false, 0.0, 0.1, 1, false, false, 8, _t)
	assert_false(_on(r))
	r = MusicRules.drums(false, 0.0, 0.1, 3, false, false, 3, _t)
	assert_true(_on(r), "three close by")
	r = MusicRules.drums(false, 0.0, 0.1, 0, true, false, 1, _t)
	assert_true(_on(r), "an elite")
	r = MusicRules.drums(false, 0.0, 0.1, 0, false, true, 5, _t)
	assert_true(_on(r), "the second burst")
	r = MusicRules.drums(true, 0.0, 0.1, 2, false, true, 5, _t)
	assert_true(_on(r), "two close: still on")
	var on: bool = true
	var quiet: float = 0.0
	for i: int in range(40):
		r = MusicRules.drums(on, quiet, 0.1, 1, false, true, 1, _t)
		on = _on(r)
		quiet = r[1]
	assert_true(on, "small, but not for long enough")
	for i: int in range(20):
		r = MusicRules.drums(on, quiet, 0.1, 1, false, true, 1, _t)
		on = _on(r)
		quiet = r[1]
	assert_false(on)


func test_table_is_whole() -> void:
	var lib: MusicLibrary = MusicLibrary.new()
	assert_eq(lib.ids().size(), 75)
	for id: StringName in MusicRules.SHADOW_STEMS:
		assert_true(lib.ids().has(id), "%s" % id)
		assert_true(lib.loops(id))
		assert_eq(lib.bus(id), &"Drone")
	assert_eq(lib.bus(&"05_inn"), &"Music")
	assert_true(lib.positional(&"05_inn"))
	assert_almost(lib.collapse_s(&"06_sin_ire"), 12.0)
	for table: Dictionary in [_t.ending_tracks, _t.epilogue_tracks]:
		assert_eq(table.size(), 4)
		for k: int in table:
			assert_true(lib.ids().has(table[k]), "%s" % table[k])
	assert_true(AudioServer.get_bus_index(&"Music") >= 0, "the Music bus")


## Only on a machine that has the composer's files (never in the repository).
func test_the_real_files_load_and_loop_inside() -> void:
	var lib: MusicLibrary = MusicLibrary.new()
	if lib.missing().size() == lib.ids().size():
		return
	assert_eq(lib.missing(), [] as Array[StringName], "all or none")
	for id: StringName in lib.ids():
		if not lib.has(id):
			continue
		var s: AudioStreamOggVorbis = load(lib.path(id)) as AudioStreamOggVorbis
		assert_not_null(s, "%s loads" % id)
		if s == null:
			continue
		assert_almost(s.get_length(), lib.seconds(id), 0.1, "%s length" % id)
		assert_true(lib.loop_start_s(id) < s.get_length(), "%s loop start inside the file" % id)
		assert_true(lib.collapse_s(id) < s.get_length(), "%s collapse inside the file" % id)
