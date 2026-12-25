extends TestCase
## M1-14b: ambience by phase and weather, the bell tower, footsteps, and the one-shot pool, against the
## real autoloads (Content, Clock, Bus, Audio) and real streams.

const PLAYER: String = "res://scenes/player/player.tscn"

var _tree: SceneTree
var _nodes: Array[Node] = []


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)


func after_each() -> void:
	for n: Node in _nodes:
		if is_instance_valid(n):
			n.queue_free()
	_nodes.clear()
	Audio.set_indoors(false)


func _director() -> AmbienceDirector:
	var d: AmbienceDirector = AmbienceDirector.new()
	d.setup(Audio.tuning, Audio.pool)
	_tree.root.add_child(d)
	_nodes.append(d)
	return d


func _settle(d: AmbienceDirector) -> void:
	d.advance(30.0)


func test_cues_exist_and_load() -> void:
	var ids: Array[StringName] = [&"cue_step_mud", &"cue_step_stone", &"cue_step_grass", &"cue_step_wood", &"cue_step_snow",
		&"cue_step_water", &"cue_door_open", &"cue_door_close", &"cue_lock_pick", &"cue_bell_full", &"cue_bell_midnight",
		&"cue_crow", &"cue_dog_bark", &"cue_drone_1", &"cue_drone_6", &"cue_bed_forest_day", &"cue_bed_rain_roof"]
	for id: StringName in ids:
		var cue: AudioCue = Content.get_def(id) as AudioCue
		assert_not_null(cue, String(id))
		if cue != null:
			assert_false(cue.streams.is_empty(), "%s has streams" % id)
			for s: AudioStream in cue.streams:
				assert_not_null(s, "%s stream loads" % id)
	assert_eq(Content.errors.size(), 0, "content loaded without errors")


func test_ambience_changes_with_phase() -> void:
	var d: AmbienceDirector = _director()
	Clock.set_hour(12.0)
	_settle(d)
	var day: Array[StringName] = d.active_layers()
	assert_true(day.has(&"cue_bed_forest_day"))
	assert_true(d.is_playing(&"cue_bed_forest_day"), "day bed is audible and playing")
	assert_false(d.is_playing(&"cue_bed_night_crickets"))
	Clock.set_hour(22.0)
	_settle(d)
	var night: Array[StringName] = d.active_layers()
	assert_true(night.has(&"cue_bed_night_crickets"))
	assert_true(night.has(&"cue_bed_wind"))
	assert_false(night.has(&"cue_bed_forest_day"))
	assert_true(d.is_playing(&"cue_bed_night_crickets"))
	assert_false(d.is_playing(&"cue_bed_forest_day"), "faded out and stopped")
	assert_ne(day, night)


func test_ambience_crossfades_not_jumps() -> void:
	var d: AmbienceDirector = _director()
	Clock.set_hour(12.0)
	_settle(d)
	var before: float = d.current_db(&"cue_bed_forest_day")
	Clock.set_hour(22.0)
	d.advance(1.0)
	var mid: float = d.current_db(&"cue_bed_forest_day")
	assert_true(mid < before and mid > Audio.tuning.silent_db, "fading, one second in")
	assert_true(d.current_db(&"cue_bed_night_crickets") > Audio.tuning.silent_db)
	d.advance(Audio.tuning.crossfade_s * 0.5 - 1.0)   # halfway: both layers at equal power (-3 dB)
	assert_almost(d.current_db(&"cue_bed_forest_day"), before - 3.01, 0.05)
	assert_almost(d.current_db(&"cue_bed_night_crickets"), d.target_db(&"cue_bed_night_crickets") - 3.01, 0.05)


func test_weather_and_roof() -> void:
	var d: AmbienceDirector = _director()
	Clock.set_hour(12.0)
	_settle(d)
	assert_false(d.active_layers().has(&"cue_bed_rain_ground"))
	Game.state.time.weather = Enums.Weather.RAIN
	Bus.weather_changed.emit(Enums.Weather.RAIN)
	_settle(d)
	assert_true(d.active_layers().has(&"cue_bed_rain_ground"))
	assert_false(d.active_layers().has(&"cue_bed_rain_roof"))
	d.set_indoors(true)
	_settle(d)
	assert_true(d.active_layers().has(&"cue_bed_rain_roof"))
	assert_false(d.active_layers().has(&"cue_bed_rain_ground"))
	assert_false(d.is_playing(&"cue_bed_rain_ground"))
	assert_true(d.is_playing(&"cue_bed_rain_roof"))
	Game.state.time.weather = Enums.Weather.STORM
	Bus.weather_changed.emit(Enums.Weather.STORM)
	d.set_indoors(false)
	_settle(d)
	assert_true(d.active_layers().has(&"cue_bed_storm"))


func test_shadow_drone_stacks() -> void:
	var d: AmbienceDirector = _director()
	for s: int in [1, 3, 6]:
		Game.state.run.shadow_start = s
		Bus.shadow_changed.emit(s - 1, s)
		_settle(d)
		for i: int in range(1, 7):
			assert_eq(d.is_playing(AudioRules.drone_id(i)), i <= s, "stem %d at Shadow %d" % [i, s])
		assert_eq(d.is_playing(&"cue_drone_rumble"), s >= 3)
	assert_eq(d.shadow_strokes, 3, "every rise is announced by one stroke")


func test_bell_strokes_for_each_bell() -> void:
	var t: AudioTuning = Audio.tuning
	for b: int in range(6):
		var tower: BellTower = BellTower.new()
		tower.setup(Audio.pool, t)
		_tree.root.add_child(tower)
		_nodes.append(tower)
		Bus.bell_rang.emit(b as Enums.Bell)
		var want: int = t.bell_strokes[b]
		assert_eq(tower.strokes_played + tower.pending(), want, "bell %d queues %d strokes" % [b, want])
		for i: int in range(want):
			tower.advance(t.stroke_interval_s)
		assert_eq(tower.strokes_played, want, "bell %d struck %d times" % [b, want])
		assert_eq(tower.pending(), 0)
	assert_eq(t.bell_strokes[Enums.Bell.MIDNIGHT], 1, "midnight is one stroke")


func test_bell_uses_tower_position_and_cue() -> void:
	var tower: BellTower = BellTower.new()
	tower.setup(Audio.pool, Audio.tuning)
	_tree.root.add_child(tower)
	_nodes.append(tower)
	Bus.bell_rang.emit(Enums.Bell.MIDNIGHT)
	var p: AudioStreamPlayer3D = Audio.pool.last_player
	assert_not_null(p)
	assert_almost(p.global_position.z, Audio.tuning.bell_position.z, 0.001)
	assert_almost(p.global_position.x, Audio.tuning.bell_position.x, 0.001)
	assert_eq(p.bus, &"Bells")
	assert_true(AudioServer.get_bus_index(&"Bells") >= 0, "Bells bus exists")
	assert_true(AudioServer.get_bus_effect_count(AudioServer.get_bus_index(&"Bells")) >= 2, "valley echo and reverb")
	var cue: AudioCue = Content.get_def(&"cue_bell_midnight") as AudioCue
	assert_eq(p.stream, cue.streams[0], "midnight stroke is the soft bell")


func test_footstep_never_repeats_over_200_steps() -> void:
	var fp: FootstepPlayer = FootstepPlayer.new()
	fp.setup(Audio.pool, Audio.tuning)
	_tree.root.add_child(fp)
	_nodes.append(fp)
	var surfaces: Array[Enums.Surface] = [Enums.Surface.MUD, Enums.Surface.GRASS, Enums.Surface.STONE,
		Enums.Surface.WOOD, Enums.Surface.SNOW, Enums.Surface.WATER]
	for s: Enums.Surface in surfaces:
		var last_stream: AudioStream = null
		var last_idx: int = -1
		for i: int in range(200):
			var idx: int = fp.play_step(s, Vector3.ZERO, FootstepPlayer.Stance.WALK)
			assert_true(idx >= 0)
			assert_ne(idx, last_idx, "surface %d step %d repeats" % [s, i])
			assert_ne(Audio.pool.last_stream, last_stream, "same file twice in a row, surface %d" % s)
			last_idx = idx
			last_stream = Audio.pool.last_stream


func test_footstep_volume_by_stance() -> void:
	var fp: FootstepPlayer = FootstepPlayer.new()
	fp.setup(Audio.pool, Audio.tuning)
	_tree.root.add_child(fp)
	_nodes.append(fp)
	fp.play_step(Enums.Surface.STONE, Vector3.ZERO, FootstepPlayer.Stance.CROUCH)
	var crouch: float = Audio.pool.last_player.volume_db
	fp.play_step(Enums.Surface.STONE, Vector3.ZERO, FootstepPlayer.Stance.SPRINT)
	var sprint: float = Audio.pool.last_player.volume_db
	assert_true(sprint > crouch + 6.0, "sprint louder than crouch")


func test_player_footsteps_are_played_by_the_audio_autoload() -> void:
	var p: Player = (load(PLAYER) as PackedScene).instantiate() as Player
	_tree.root.add_child(p)
	_nodes.append(p)
	var before: int = Audio.footsteps.steps_played
	p.footstep.emit(Vector3.ZERO, 4.0, Enums.Surface.WOOD)
	assert_eq(Audio.footsteps.steps_played, before + 1)
	assert_eq(Audio.pool.last_player.bus, &"World")


func test_play_at_uses_the_pool_without_allocating() -> void:
	var pool: AudioPool = Audio.pool
	var players: int = pool.player_count()
	var children: int = pool.get_child_count()
	var objects: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	assert_eq(players, Audio.tuning.pool_size)
	assert_eq(children, players)
	var plays: int = pool.plays
	for i: int in range(100):
		Audio.play_at(&"cue_bell_full" if i % 3 == 0 else &"cue_door_open", Vector3(i, 0, 0))
	assert_eq(pool.plays, plays + 100)
	assert_eq(pool.player_count(), players, "no player created after warm-up")
	assert_eq(pool.get_child_count(), children)
	assert_eq(Performance.get_monitor(Performance.OBJECT_NODE_COUNT), objects, "no node allocated")
	assert_true(pool.steals > 0, "long bell tails force stealing the oldest player")
	assert_true(pool.playing_count() <= players)
	assert_eq(Audio.last_cue, &"cue_door_open" if 99 % 3 != 0 else &"cue_bell_full")


func test_play_at_unknown_cue_is_harmless() -> void:
	var plays: int = Audio.pool.plays
	Audio.play_at(&"cue_does_not_exist", Vector3.ZERO)
	assert_eq(Audio.pool.plays, plays)
	assert_eq(Audio.last_cue, &"cue_does_not_exist")


## Recorded animals and voices (tools/audio/make_voices.py).
const VOICE_ONE_SHOTS: Array[StringName] = [
	&"cue_wolf_growl", &"cue_wolf_snarl", &"cue_villager_pain", &"cue_villager_pain_f", &"cue_villager_death",
	&"cue_villager_flee", &"cue_dog_bark", &"cue_ambush_whisper", &"cue_goat", &"cue_sheep", &"cue_pig_grunt",
	&"cue_pig_squeal", &"cue_hen", &"cue_hen_alarm", &"cue_rooster", &"cue_cow", &"cue_cow_far", &"cue_horse_snort",
	&"cue_wolf_howl", &"cue_bear_growl", &"cue_bear_roar", &"cue_scream_f", &"cue_weep", &"cue_cough", &"cue_cough_f",
	&"cue_wheeze", &"cue_laugh_witch", &"cue_laugh_old_man", &"cue_greet", &"cue_shout_stop", &"cue_chant",
	&"cue_crowd_panic"]
const VOICE_BEDS: Array[StringName] = [&"cue_bed_mob", &"cue_bed_murmur_large", &"cue_bed_murmur_medium", &"cue_bed_murmur_small"]


func test_recorded_voice_cues_load() -> void:
	for id: StringName in VOICE_ONE_SHOTS + VOICE_BEDS:
		var cue: AudioCue = Content.get_def(id) as AudioCue
		assert_not_null(cue, String(id))
		if cue == null:
			continue
		assert_false(cue.streams.is_empty(), "%s has streams" % id)
		for s: AudioStream in cue.streams:
			var ogg: AudioStreamOggVorbis = s as AudioStreamOggVorbis
			assert_not_null(ogg, "%s stream loads" % id)
			if ogg == null:
				continue
			assert_eq(ogg.loop, VOICE_BEDS.has(id), "%s: only the beds loop" % id)
			assert_true(ogg.resource_path.begins_with("res://assets/audio/voices/"), "%s uses the recordings" % id)


func test_the_thrall_cries_with_a_womans_voice() -> void:
	var thrall: ArchetypeDef = Content.get_def(&"arch_thrall") as ArchetypeDef
	assert_not_null(thrall)
	assert_eq(thrall.cue_pain, &"villager_pain_f")
	assert_true(Content.has_def(&"cue_villager_pain_f"))
