extends TestCase
## The MusicDirector with fake streams and a stub game: every trigger, the silences, pause, and no files.

const STEP: float = 0.1
const LENGTH_S: float = 40.0

var _d: MusicDirector
var _w: MusicStubWorld
var _missing: bool = false
var _table: MusicLibrary = MusicLibrary.new()     # which tracks loop (never bound into the library under test: a cycle)


func before_each() -> void:
	Game.new_game(1)
	_missing = false
	_w = MusicStubWorld.new()
	_d = _make()


func after_each() -> void:
	_d.queue_free()
	Clock.hold(&"last_night", false)
	Audio.set_combat(false)


func _make() -> MusicDirector:
	var lib: MusicLibrary = MusicLibrary.new()
	lib.source = _fake
	var d: MusicDirector = MusicDirector.new()
	d.setup(lib, _w)
	(Engine.get_main_loop() as SceneTree).root.add_child(d)
	d.set_process(false)
	return d


func _fake(id: StringName) -> AudioStream:
	if _missing:
		return null
	var s: AudioStreamWAV = AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_8_BITS
	s.mix_rate = 100
	var data: PackedByteArray = PackedByteArray()
	var seconds: float = 20.0 if String(id).begins_with("06_sin") else LENGTH_S
	data.resize(int(seconds * 100.0))
	s.data = data
	if _table.loops(id):
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = data.size()
	return s


func _run(seconds: float) -> void:
	for i: int in range(ceili(seconds / STEP)):
		_d.advance(STEP)


func _level(key: StringName, id: StringName) -> float:
	var s: MusicScore = _d.score_of(key)
	if s == null or not s.started:
		return MusicRules.SILENT_DB
	return s.voice(id).volume_db()


func _bed(id: StringName) -> float:
	return _d._bed.voice(id).volume_db()


func _heard(key: StringName, id: StringName) -> bool:
	return _level(key, id) > -60.0


func _held(v: MusicVoice) -> bool:
	var held: bool = v.player.get("stream_paused")
	return held


func _shadow_at(level: int) -> void:
	var old: int = Soul.shadow()
	Game.state.run.shadow_start = level
	Bus.shadow_changed.emit(old, level)


func _wave(type_id: StringName) -> MusicWave:
	var v: MusicWave = MusicWave.new()
	v.id = 11
	v.type_id = type_id
	v.in_tell = true
	v.from = Vector3(500.0, 0.0, 540.0)
	v.marks = [Vector3(505.0, 0.0, 500.0), Vector3(495.0, 0.0, 500.0), Vector3(500.0, 0.0, 505.0)]
	return v


func test_the_shadow_layers_follow_the_shadow() -> void:
	_run(7.0)
	assert_true(_bed(&"03_shadow_layer1") > -1.0, "Shadow 1 plays layer 1")
	assert_eq(_bed(&"03_shadow_layer2"), MusicRules.SILENT_DB)
	for v: MusicVoice in _d._bed.voices:
		assert_true(v.playing(), "%s runs, silent or not (in step)" % v.id)
	_shadow_at(5)
	_run(3.0)
	assert_true(_bed(&"03_shadow_layer5") > -20.0 and _bed(&"03_shadow_layer5") < -0.5, "fading in over 6 s")
	_d.stop_all(0.1)
	_run(20.0)
	assert_almost(_bed(&"03_shadow_layer6"), -8.0, 0.1)
	_d.shadow_override = 6
	_d.stop_all(0.1)                      # the sun-goes-black stroke of that rise would hold the bed down
	_run(7.0)
	assert_almost(_bed(&"03_shadow_layer6_wail"), 0.0, 0.1)
	Game.new_game(2)
	_d.shadow_override = 0
	_run(7.0)
	assert_eq(_bed(&"03_shadow_layer3"), MusicRules.SILENT_DB, "a new run starts over")


func test_one_score_at_a_time_and_what_comes_back() -> void:
	_d.crypt(true)
	_run(4.0)
	assert_true(_heard(&"crypt", &"20_crypt"))
	assert_true(_bed(&"03_shadow_layer1") < -5.0, "the bed sinks under a score")
	assert_false(_d.play(&"road", [&"04_south_road"], MusicRules.Priority.CUE), "a cue under a place is dropped")
	_d.inquisitor(true)
	_run(4.0)
	assert_true(_heard(&"inquisitor", &"19_inquisitor_base"))
	assert_false(_heard(&"inquisitor", &"19_inquisitor_drums"))
	assert_false(_heard(&"crypt", &"20_crypt"))
	assert_true(_d.score_of(&"crypt").voices[0].playing(), "a loop runs on, muted")
	_d.inquisitor_fight(true)
	_run(3.0)
	assert_true(_heard(&"inquisitor", &"19_inquisitor_drums"))
	_d.inquisitor(false)
	_run(5.0)
	assert_true(_heard(&"crypt", &"20_crypt"), "the loop resumes")
	_d.stop(&"crypt")
	_run(4.0)
	assert_true(_d.play(&"road", [&"04_south_road"], MusicRules.Priority.CUE))
	_run(1.0)
	_d.crypt(true)
	_run(5.0)
	_d.crypt(false)
	_run(5.0)
	assert_false(_d.has_score(&"road"), "an interrupted one-shot does not come back")
	_d.ritual_begin()
	_run(4.0)
	assert_true(_heard(&"circle", &"10_circle_base"))
	assert_false(_heard(&"circle", &"10_circle_drums"))
	_run(14.0)
	assert_true(_heard(&"circle", &"10_circle_drums"), "drums after 14 s")
	Bus.ritual_finished.emit(&"r1", true)
	_run(0.2)
	assert_true(_d.has_score(&"on_10_circle_succeeds"))


func test_no_fade_is_a_step() -> void:
	_d.crypt(true)
	_run(5.0)
	_d.crypt(false)
	var v: MusicVoice = _d._scores[0].voices[0]
	var last: float = v.gate
	for i: int in range(60):
		_d.advance(1.0 / 60.0)
		assert_true(last - v.gate < 0.02, "the fade-out is gradual")
		last = v.gate


func test_south_road_once() -> void:
	_w.stage = int(OpeningDirector.Stage.ARRIVAL)
	_w.is_loading = true
	_run(8.0)
	assert_false(_d.has_score(&"road"), "not while loading")
	_w.is_loading = false
	_run(2.0)
	assert_false(_d.has_score(&"road"), "a few seconds in")
	_run(3.0)
	assert_true(_d.has_score(&"road"))
	_run(LENGTH_S + 5.0)
	assert_false(_d.has_score(&"road"), "once")


func test_dream() -> void:
	_run(7.0)
	_w.in_dream = true
	_run(4.0)
	assert_true(_heard(&"dream", &"02_inverted_church"))
	assert_eq(_bed(&"03_shadow_layer1"), MusicRules.SILENT_DB, "no Shadow bed in the dream")
	_w.in_dream = false
	_run(5.0)
	assert_false(_d.has_score(&"dream"))


func test_inn_and_ballad() -> void:
	_w.places[&"poi_inn"] = Vector3(18.0, 0.0, 92.0)
	_w.position = Vector3(18.0, 0.0, 100.0)
	Clock.set_hour(18.5)
	Game.state.valley.world_seed = _seed_for_ballad(false)
	_run(4.0)
	assert_true(_heard(&"inn", &"05_inn"))
	var v: MusicVoice = _d.score_of(&"inn").voices[0]
	assert_true(v.player is AudioStreamPlayer3D, "placed in the room")
	var clear: float = v.volume_db()
	_w.walls = 1
	_run(2.0)
	assert_true(v.volume_db() < clear - 2.0, "muffled outside")
	_w.position = Vector3(18.0, 0.0, 200.0)
	_run(5.0)
	assert_false(_d.has_score(&"inn"), "short range")
	_w.position = Vector3(18.0, 0.0, 100.0)
	Clock.set_hour(22.5)
	_run(1.0)
	assert_false(_d.has_score(&"inn"), "shut at 22:00")
	Game.state.valley.world_seed = _seed_for_ballad(true)
	Clock.set_hour(19.5)
	_run(2.0)
	assert_true(_d.has_score(&"ballad"), "the ballad instead")
	assert_false(_d.has_score(&"inn"))
	_run(LENGTH_S)
	assert_true(_d.has_score(&"inn"), "once; then the usual")


func _seed_for_ballad(want: bool) -> int:
	for s: int in range(1, 100):
		if MusicRules.some_evening(s, Game.state.valley.run_number, Clock.day(), "ballad", _d.tuning.ballad_one_in) == want:
			return s
	return 0


func test_each_sin_and_its_collapse() -> void:
	var seen: Array[StringName] = []
	for sin_id: int in [Enums.Sin.IRE, Enums.Sin.AVARICE, Enums.Sin.PRIDE, Enums.Sin.LUST, Enums.Sin.LUST]:
		Bus.sin_ceded.emit(sin_id, 1, sin_id == Enums.Sin.PRIDE)
		_run(1.0)
		seen.append(_d.score_of(&"sin").voices[0].id)
		_d.stop(&"sin", 0.1)
		_run(1.0)
	assert_eq(seen.slice(0, 3), [&"06_sin_ire", &"06_sin_avarice", &"06_sin_pride"])
	assert_ne(seen[3], seen[4], "Lust's takes alternate")
	Bus.sin_ceded.emit(Enums.Sin.IRE, 2, false)
	_run(1.0)
	assert_eq(_bed(&"03_shadow_layer1"), MusicRules.SILENT_DB, "nothing under a sin")
	_run(3.0)
	Soul.effect_ended.emit(CedeRules.IRE_SURGE)
	_run(0.2)
	var v: MusicVoice = _d.score_of(&"sin").voices[0]
	assert_true(v.elapsed_s >= 12.0, "jumped to the collapse (%.1f)" % v.elapsed_s)
	_run(10.0)
	assert_false(_d.has_score(&"sin"))


func test_dusk_and_dawn() -> void:
	var seed_value: int = 0
	for s: int in range(1, 100):
		if MusicRules.some_evening(s, Game.state.valley.run_number, Clock.day(), "dusk", _d.tuning.dusk_one_in):
			seed_value = s
			break
	Game.state.valley.world_seed = seed_value
	Bus.bell_rang.emit(Enums.Bell.VESPERS)
	_run(_d.tuning.dusk_delay_s + 1.0)
	assert_true(_d.has_score(&"dusk"))
	assert_true(String(_d.score_of(&"dusk").voices[0].id).begins_with("07_dusk_act1"))
	_d.stop(&"dusk", 0.1)
	Clock.set_hour(23.0)
	Audio.set_combat(true)
	Audio.set_combat(false)
	Bus.phase_changed.emit(Enums.Phase.DAWN)
	_run(3.0)
	assert_true(_d.has_score(&"dawn"), "first light after a night with a fight")
	_d.stop(&"dawn", 0.1)
	Bus.phase_changed.emit(Enums.Phase.DAWN)
	_run(3.0)
	assert_false(_d.has_score(&"dawn"), "a quiet night: no dawn music")


func test_a_night_in_the_yard_has_no_dawn() -> void:
	Clock.set_hour(23.0)
	_w.valley = false
	Audio.set_combat(true)
	Audio.set_combat(false)
	_run(0.2)
	_w.valley = true
	Bus.phase_changed.emit(Enums.Phase.DAWN)
	_run(3.0)
	assert_false(_d.has_score(&"dawn"))


func test_leaving_the_yard_does_not_start_the_run_over() -> void:
	_w.stage = int(OpeningDirector.Stage.ARRIVAL)
	_run(6.0)
	_d.stop(&"road", 0.1)
	_run(1.0)
	Game.state.run = RunState.from_dict(Game.state.run.to_dict())
	_run(8.0)
	assert_false(_d.has_score(&"road"), "the south road is heard once in a run")


func test_the_sun_goes_black() -> void:
	_run(1.0)
	_shadow_at(3)
	_run(1.5)
	assert_false(_d.has_score(&"sun"), "after the stroke")
	_run(1.0)
	assert_eq(_d.score_of(&"sun").voices[0].id, &"09_sun_goes_black_level3")


func test_ambush_men_from_the_first_blow() -> void:
	_w.ambush = _wave(&"brigands")
	_run(10.0)
	assert_false(_d.has_score(&"fight"), "nothing during the tell")
	_w.ambush.blow = true
	_w.ambush.alive = 2
	_run(2.0)
	assert_true(_heard(&"fight", &"11_ambush_men_base"))
	assert_false(_heard(&"fight", &"11_ambush_men_drums"))
	_w.ambush.close = 3
	_w.ambush.alive = 5
	_run(3.0)
	assert_true(_heard(&"fight", &"11_ambush_men_drums"), "the fight grows")
	_w.ambush.close = 1
	_run(3.0)
	assert_true(_heard(&"fight", &"11_ambush_men_drums"), "hysteresis")
	_run(6.0)
	assert_false(_heard(&"fight", &"11_ambush_men_drums"))
	_w.ambush.done = true
	_run(0.2)
	assert_true(_d.has_score(&"on_11_ambush_men_end"))
	assert_false(_d.has_score(&"fight"))
	_run(2.0)
	assert_true(_d._scores.all(func(s: MusicScore) -> bool: return s.key != &"fight"), "out in 1 s")


func test_ambush_things_start_when_three_are_close() -> void:
	_w.ambush = _wave(&"revived")
	_w.ambush.close = 3
	_w.ambush.alive = 3
	_run(2.0)
	assert_true(_heard(&"fight", &"14_ambush_things_base"))
	_w.ambush = null
	_run(5.0)
	assert_false(_d.has_score(&"fight"), "the wave was dismissed")


func test_penitents_miserere() -> void:
	_w.ambush = _wave(&"penitents")
	_run(4.0)
	assert_true(_heard(&"penitents", &"15_penitents"))
	var v: MusicVoice = _d.score_of(&"penitents").voices[0]
	var far: float = v.position.distance_to(_w.position)
	_w.ambush.tell_progress = 0.9
	_run(0.2)
	assert_true(v.position.distance_to(_w.position) < far - 10.0, "comes nearer")
	_w.ambush.blow = true
	_run(2.0)
	assert_false(_d.has_score(&"penitents"))
	assert_true(_heard(&"fight", &"11_ambush_men_base"))
	assert_true(_d.covers_cue(&"ambush_miserere"), "the synthesised miserere is not sounded too")
	assert_false(_d.covers_cue(&"bell_full"))


func test_three_sisters() -> void:
	_w.ambush = _wave(&"sisters")
	_run(5.0)
	assert_true(_heard(&"sisters", &"16_three_sisters_a"))
	assert_false(_heard(&"sisters", &"16_three_sisters_b"), "from afar only one")
	_w.ambush.in_tell = false
	_w.ambush.blow = true
	_w.ambush.close = 5
	_w.ambush.sisters = [Vector3(505.0, 0.0, 500.0), Vector3(495.0, 0.0, 500.0), Vector3(500.0, 0.0, 505.0)]
	_run(3.0)
	assert_true(_heard(&"sisters", &"16_three_sisters_c"))
	assert_false(_d.has_score(&"fight"), "no other fight music")
	_w.ambush.sisters[0] = Vector3.INF
	_run(3.0)
	assert_false(_heard(&"sisters", &"16_three_sisters_a"), "a dead sister is silent")
	assert_true(_heard(&"sisters", &"16_three_sisters_b"))


func test_wolf() -> void:
	_run(1.0)
	assert_false(_d.has_score(&"wolf"))
	_w.wolf = true
	_run(4.0)
	assert_true(_heard(&"wolf", &"12_grey_wolf_base"))
	assert_false(_heard(&"wolf", &"12_grey_wolf_drums"))
	_d.wolf_hunt(true)
	_d.wolf_hit()
	_run(3.0)
	assert_true(_heard(&"wolf", &"12_grey_wolf_drums"))
	assert_true(_d.has_score(&"on_12_grey_wolf_hit"))
	_d.wolf_hunt(false)
	_w.wolf = false
	_run(4.0)
	assert_false(_d.has_score(&"wolf"))


func test_village() -> void:
	_w.position = Vector3(10.0, 0.0, 5.0)
	Clock.set_hour(12.0)
	_run(2.0)
	assert_eq(_d.score_of(&"village").voices[0].id, &"28_village_day")
	_run(LENGTH_S + 1.0)
	assert_false(_d.has_score(&"village"))
	Game.state.time.day += 1
	_run(5.0)
	assert_false(_d.has_score(&"village"), "twenty minutes of silence")
	_d.triggers.village_cooldown_s = 0.0
	_d.shadow_override = 5
	Game.state.run.shadow_start = 5
	_run(1.0)
	assert_eq(_d.score_of(&"village").voices[0].id, &"28_village_fallen")


func test_mass_in_the_church() -> void:
	_w.places[&"poi_church"] = Vector3(0.0, 0.0, -38.0)
	_w.position = Vector3(0.0, 0.0, -36.0)
	Bus.bell_rang.emit(Enums.Bell.MASS)
	_run(_d.tuning.mass_delay_s + 1.0)
	assert_true(_heard(&"mass", &"17_mass"))


func test_death_and_endings() -> void:
	_w.dead = true
	Bus.run_ended.emit(Enums.RunEnd.DEATH)
	_run(_d.tuning.death_delay_s + 4.0)
	assert_true(_heard(&"death", &"13_bone_die"))
	_w.dead = false
	_run(5.0)
	assert_false(_d.has_score(&"death"), "out when the player lives again")
	Game.state.run.ending = int(Enums.Ending.PRINCE)
	Bus.ending_begun.emit(Enums.Ending.PRINCE)
	_run(LENGTH_S + 6.0)
	assert_true(_heard(&"ending", &"23_unfinished_mass_chant"))
	Bus.player_wounded.emit(2, Enums.WoundTier.GLANCING)
	_run(0.3)
	assert_false(_heard(&"ending", &"23_unfinished_mass_chant"), "a blow cuts the chant")
	assert_true(_heard(&"ending", &"23_unfinished_mass_base"))
	_run(7.0)
	assert_true(_heard(&"ending", &"23_unfinished_mass_chant"))
	Bus.run_ended.emit(Enums.RunEnd.ENDING)
	_run(1.0)
	assert_eq(_d.score_of(&"epilogue").voices[0].id, &"26_epilogue_prince")


func test_silence_when_bleeding_out_and_for_a_child() -> void:
	_d.crypt(true)
	_run(7.0)
	_w.bleeding = true
	_run(3.0)
	assert_false(_heard(&"crypt", &"20_crypt"))
	assert_eq(_bed(&"03_shadow_layer1"), MusicRules.SILENT_DB)
	assert_false(_d.song(), "no one-shot starts in silence")
	_w.bleeding = false
	_run(5.0)
	assert_true(_heard(&"crypt", &"20_crypt"), "back when bandaged")
	_d.triggers._child_dead = true           # no child actor in the content yet to die
	_run(3.0)
	assert_false(_heard(&"crypt", &"20_crypt"))
	Bus.bell_rang.emit(Enums.Bell.SEXT)
	_run(5.0)
	assert_true(_heard(&"crypt", &"20_crypt"), "until the next bell")


func test_a_sin_is_heard_while_bleeding_out() -> void:
	_d.crypt(true)
	_run(7.0)
	_w.bleeding = true
	_run(3.0)
	Bus.sin_ceded.emit(Enums.Sin.IRE, 1, false)
	_run(3.0)
	assert_eq(_d.score_of(&"sin").voices[0].id, &"06_sin_ire")
	assert_true(_heard(&"sin", &"06_sin_ire"), "ceded while bleeding")
	assert_false(_heard(&"crypt", &"20_crypt"))
	assert_eq(_bed(&"03_shadow_layer1"), MusicRules.SILENT_DB)
	assert_false(_d.song(), "nothing else starts")
	assert_false(_d.overlay(&"12_grey_wolf_hit"))
	_run(LENGTH_S)
	assert_false(_d.has_score(&"sin"))
	assert_false(_heard(&"crypt", &"20_crypt"), "the silence is back after it")
	assert_eq(_bed(&"03_shadow_layer1"), MusicRules.SILENT_DB)


func test_bleeding_does_not_cut_a_sin_but_a_child_does() -> void:
	Bus.sin_ceded.emit(Enums.Sin.IRE, 1, false)
	_run(2.0)
	_w.bleeding = true
	_run(3.0)
	assert_true(_heard(&"sin", &"06_sin_ire"), "begun before the bleeding")
	Soul.effect_ended.emit(CedeRules.IRE_SURGE)
	_run(1.0)
	assert_true(_heard(&"sin", &"06_sin_ire"), "its collapse too")
	_d.triggers._child_dead = true
	_run(3.0)
	assert_false(_heard(&"sin", &"06_sin_ire"), "a child's death silences it")
	Bus.sin_ceded.emit(Enums.Sin.IRE, 2, false)
	_run(1.0)
	assert_false(_d.has_score(&"sin"), "and none starts")


func test_pause_brings_the_theme_and_resume_returns() -> void:
	_d.crypt(true)
	_d.play(&"road", [&"27_song"], MusicRules.Priority.ENDING)
	_run(5.0)
	var song: MusicVoice = _d.score_of(&"road").voices[0]
	_w.is_paused = true
	_run(0.5)
	assert_eq(song.volume_db(), MusicRules.SILENT_DB, "hushed within 0.3 s")
	assert_true(_held(song))
	var at: float = song.elapsed_s
	assert_false(_d.theme_playing())
	_run(5.0)
	assert_true(_d.theme_playing())
	assert_almost(_d._theme.voices[0].volume_db(), _d.tuning.theme_db, 0.1)
	assert_almost(song.elapsed_s, at, 0.001, "a one-shot is held")
	_w.is_paused = false
	_run(2.0)
	assert_false(_d.theme_playing())
	assert_false(_held(song))
	assert_true(song.volume_db() > -20.0)


func test_without_files_nothing_plays_and_the_drones_stay() -> void:
	_d.queue_free()
	_missing = true
	var ambience: AmbienceDirector = AmbienceDirector.new()
	ambience.setup(Audio.tuning, Audio.pool)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(ambience)
	var lib: MusicLibrary = MusicLibrary.new()
	lib.source = _fake
	_d = MusicDirector.new()
	_d.setup(lib, _w, ambience)
	tree.root.add_child(_d)
	_d.set_process(false)
	_w.ambush = _wave(&"sisters")
	_w.in_dream = true
	Bus.sin_ceded.emit(Enums.Sin.IRE, 1, false)
	_d.play_theme()
	_run(5.0)
	assert_eq(_d.get_child_count(), 1, "no player was made (only the triggers)")
	assert_eq(_d.current_key(), &"")
	assert_false(_d.covers_cue(&"ambush_lullaby"))
	ambience.advance(30.0)
	assert_true(ambience.is_playing(&"cue_drone_1"), "the synthesised drone as before")
	assert_true("\n".join(_d.report()).contains("missing files: 75 of 75"))
	ambience.queue_free()


func test_with_files_the_drone_gives_way_and_the_console_plays() -> void:
	var ambience: AmbienceDirector = AmbienceDirector.new()
	ambience.setup(Audio.tuning, Audio.pool)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(ambience)
	ambience.set_drone_stems(false)
	ambience.advance(30.0)
	assert_false(ambience.is_playing(&"cue_drone_1"))
	ambience.queue_free()
	assert_true(_d.debug_play(&"17_mass"))
	_run(1.0)
	assert_true(_heard(&"debug", &"17_mass"))
	assert_true("\n".join(_d.report()).contains("17_mass"))
	_d.stop_all(0.1)
	_run(1.0)
	assert_eq(_d.current_key(), &"")
