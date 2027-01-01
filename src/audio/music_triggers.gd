class_name MusicTriggers
extends Node
## What the game asks of the soundtrack: listens to Bus and Soul, looks at MusicWorld every frame and asks
## the MusicDirector for scores. `tick()` is not called while the game is paused.

var director: MusicDirector
var tuning: MusicTuning

var village_cooldown_s: float = 0.0
var _later: Array[Dictionary] = []           # {"left": float, "do": Callable}
var _run: Array[int] = []                    # which game and run this memory belongs to
var _takes: Dictionary[String, int] = {}
var _road_done: bool = false
var _road_s: float = 0.0
var _ballad_day: int = -1
var _village_day: int = -1
var _mass_left_s: float = 0.0
var _fought: bool = false
var _child_dead: bool = false
var _sin_id: int = -1
var _sin_track: StringName
var _wounds: int = 0
var _chant_cut_s: float = 0.0
var _ritual: bool = false
var _ritual_s: float = 0.0
var _hunt: bool = false
var _death_player: int = 0
var _death_seen: bool = false
var _inn_at_s: float = 0.0                   # where the inn's piece was, so it goes on from there
var _wave_id: int = 0
var _fight_on: bool = false
var _drums: bool = false
var _quiet_s: float = 0.0
var _penitents_done: bool = false


func setup(p_director: MusicDirector) -> void:
	director = p_director
	tuning = p_director.tuning
	Bus.sin_ceded.connect(_on_sin)
	Soul.effect_ended.connect(_on_effect_ended)
	Bus.bell_rang.connect(_on_bell)
	Bus.phase_changed.connect(_on_phase)
	Bus.shadow_changed.connect(_on_shadow)
	Bus.actor_died.connect(_on_actor_died)
	Bus.player_wounded.connect(_on_wounded)
	Bus.ritual_finished.connect(_on_ritual_finished)
	Bus.ending_begun.connect(_on_ending)
	Bus.run_ended.connect(_on_run_ended)
	if Audio.combat != null:
		Audio.combat.combat_changed.connect(_on_combat)


func tick(delta: float) -> void:
	var run: Array[int] = [Game.state.get_instance_id(), Game.state.valley.run_number]
	if _run != run:                       # not the run state itself: leaving the combat yard puts a copy of it back
		_reset_run(run)
	_tick_later(delta)
	village_cooldown_s = maxf(village_cooldown_s - delta, 0.0)
	director.set_silence(&"bleeding", director.world.bleeding_out())
	director.set_silence(&"child", _child_dead)
	_tick_dream()
	_tick_wave(delta)
	_tick_wolf()
	_tick_death()
	_tick_ritual(delta)
	_tick_chant(delta)
	_tick_road(delta)
	_tick_inn()
	_tick_mass(delta)
	_tick_village()


## A new game or a loaded save: the run's own memory and music start over.
func _reset_run(run: Array[int]) -> void:
	var first: bool = _run.is_empty()
	_run = run
	if first:
		return
	director.stop_all()
	_later.clear()
	_road_done = false
	_road_s = 0.0
	_ballad_day = -1
	_village_day = -1
	village_cooldown_s = 0.0
	_mass_left_s = 0.0
	_fought = false
	_child_dead = false
	_wounds = 0
	_ritual = false
	_hunt = false
	_death_player = 0
	_wave_id = 0
	_fight_on = false


func _after(seconds: float, what: Callable) -> void:
	_later.append({"left": seconds, "do": what})


func _tick_later(delta: float) -> void:
	var due: Array[Callable] = []
	var keep: Array[Dictionary] = []
	for e: Dictionary in _later:
		var left: float = e["left"]
		e["left"] = left - delta
		if left - delta <= 0.0:
			var what: Callable = e["do"]
			due.append(what)
		else:
			keep.append(e)
	_later = keep
	for what: Callable in due:
		what.call()


## Two takes alternate: never the same twice running.
func _take(name: String, takes: Array[StringName]) -> StringName:
	var last: int = _takes[name] if _takes.has(name) else -1
	var i: int = AudioRules.pick_no_repeat(takes.size(), last, Rng.stream(&"audio_variant"))
	_takes[name] = i
	return takes[i]


func _day() -> int:
	return Clock.day()


func _some_evening(what: String, one_in: int) -> bool:
	return MusicRules.some_evening(Game.state.valley.world_seed, Game.state.valley.run_number, _day(), what, one_in)


# --- places and set moments ---------------------------------------------------------------------------

func _tick_dream() -> void:
	if not director.world.dreaming():
		director.stop(&"dream")
	elif not director.has_score(&"dream"):
		director.play(&"dream", [&"02_inverted_church"], MusicRules.Priority.PLACE)


func _tick_road(delta: float) -> void:
	if _road_done or director.world.opening_stage() != int(OpeningDirector.Stage.ARRIVAL):
		return
	if director.world.loading() or not director.world.player_exists():
		return
	_road_s += delta
	if _road_s >= tuning.road_delay_s:
		_road_done = director.play(&"road", [&"04_south_road"], MusicRules.Priority.CUE)


func _near(at: Vector3, range_m: float) -> bool:
	var p: Vector3 = director.world.player_position()
	return at != Vector3.INF and p != Vector3.INF and p.distance_to(at) <= range_m


func _tick_inn() -> void:
	var at: Vector3 = director.world.place_point(&"poi_inn", tuning.inn_offset)
	var hour: float = Clock.now_hours()
	var open: bool = hour >= tuning.inn_from_hour and hour < tuning.inn_to_hour
	var there: bool = open and _near(at, tuning.inn_range_m) and not director.world.loading()
	if not there:
		_leave_inn()
		director.stop(&"ballad")
		return
	if _ballad_day != _day() and hour >= tuning.ballad_from_hour and _some_evening("ballad", tuning.ballad_one_in):
		if director.play(&"ballad", [&"18_ballad"], MusicRules.Priority.PLACE):
			_ballad_day = _day()
			_leave_inn()
	if director.has_score(&"ballad"):
		director.place(&"ballad", &"18_ballad", at, tuning.inn_range_m, tuning.inn_unit_m)
		return
	if not director.has_score(&"inn") and director.play(&"inn", [&"05_inn"], MusicRules.Priority.PLACE):
		director.score_of(&"inn").voices[0].start_at_s = _inn_at_s
	director.place(&"inn", &"05_inn", at, tuning.inn_range_m, tuning.inn_unit_m)


func _leave_inn() -> void:
	var score: MusicScore = director.score_of(&"inn")
	if score == null:
		return
	var v: MusicVoice = score.voices[0]
	if score.started:
		var loop_s: float = director.library.loop_start_s(&"05_inn")
		_inn_at_s = v.elapsed_s
		if v.elapsed_s >= v.length_s and v.length_s > loop_s:
			_inn_at_s = loop_s + fmod(v.elapsed_s - loop_s, v.length_s - loop_s)
	director.stop(&"inn")


func _tick_mass(delta: float) -> void:
	var at: Vector3 = director.world.place_point(&"poi_church", tuning.mass_offset)
	if _mass_left_s > 0.0:
		_mass_left_s -= delta
		if _near(at, tuning.mass_range_m) and director.mass():
			_mass_left_s = 0.0
	if director.has_score(&"mass"):
		director.place(&"mass", &"17_mass", at, tuning.mass_range_m * 1.5, tuning.mass_unit_m)
		if not _near(at, tuning.mass_range_m * 1.5):
			director.stop(&"mass")


func _tick_village() -> void:
	if village_cooldown_s > 0.0 and not director.has_score(&"village"):
		return
	if director.has_score(&"village"):
		village_cooldown_s = tuning.village_cooldown_s      # the silence counts from its end
		return
	if _village_day == _day() or director.current() != null or Clock.phase() != Enums.Phase.DAY:
		return
	var w: MusicWorld = director.world
	if not w.in_valley() or w.loading() or w.in_combat() or w.indoors() or w.dreaming():
		return
	var p: Vector3 = w.player_position()
	if p == Vector3.INF or Vector2(p.x, p.z).length() > tuning.village_radius_m:
		return
	var id: StringName = MusicRules.village_track(Soul.shadow(), tuning.village_fallen_shadow)
	if director.play(&"village", [id], MusicRules.Priority.CUE):
		_village_day = _day()
		village_cooldown_s = tuning.village_cooldown_s


func _on_bell(bell: Enums.Bell) -> void:
	_child_dead = false
	director.set_silence(&"child", false)
	if bell == Enums.Bell.VESPERS and _some_evening("dusk", tuning.dusk_one_in):
		_after(tuning.dusk_delay_s, _play_dusk)
	elif bell == Enums.Bell.MASS:
		_after(tuning.mass_delay_s, func() -> void: _mass_left_s = tuning.mass_window_s)


func _play_dusk() -> void:
	var w: MusicWorld = director.world
	if w.in_valley() and not w.indoors() and not w.in_combat() and _wave_id == 0:
		var takes: Array[StringName] = MusicRules.takes("dusk", Soul.shadow())
		director.play(&"dusk", [_take("dusk%d" % MusicRules.act(Soul.shadow()), takes)], MusicRules.Priority.CUE)


func _on_phase(phase: Enums.Phase) -> void:
	if phase == Enums.Phase.DUSK:
		_fought = false
	elif phase == Enums.Phase.DAWN and _fought:
		_fought = false
		_after(tuning.dawn_delay_s, _play_dawn)


func _play_dawn() -> void:
	var w: MusicWorld = director.world
	if w.in_valley() and not w.in_combat() and _wave_id == 0:
		var takes: Array[StringName] = MusicRules.takes("dawn", Soul.shadow())
		director.play(&"dawn", [_take("dawn%d" % MusicRules.act(Soul.shadow()), takes)], MusicRules.Priority.CUE)


func _on_combat(in_combat: bool) -> void:
	if in_combat and Clock.phase() == Enums.Phase.NIGHT and director.world.in_valley():     # the yard is practice, not a night
		_fought = true


func _on_shadow(old_level: int, new_level: int) -> void:
	var id: StringName = MusicRules.sun_track(new_level)
	if new_level > old_level and id != &"":
		director.library.request(id)
		_after(tuning.sun_delay_s, func() -> void: director.play(&"sun", [id], MusicRules.Priority.STINGER, tuning.min_fade_s))


# --- sins, silence, death, endings --------------------------------------------------------------------

func _on_sin(sin_id: Enums.Sin, _value: int, _forced: bool) -> void:
	var tracks: Array[StringName] = MusicRules.sin_tracks(sin_id)
	var id: StringName = _take("sin%d" % int(sin_id), tracks)
	if director.play(&"sin", [id], MusicRules.Priority.SIN, tuning.sin_in_s, tuning.sin_fade_s):
		_sin_id = int(sin_id)
		_sin_track = id


## The effect is over before the piece turns: go to the collapse now. A longer effect lets the piece end.
func _on_effect_ended(effect_id: StringName) -> void:
	var score: MusicScore = director.score_of(&"sin")
	if score == null or not score.started or MusicRules.sin_of_effect(effect_id) != _sin_id:
		return
	var turn: float = director.library.collapse_s(_sin_track)
	if turn >= 0.0 and score.voices[0].elapsed_s < turn - 0.1:
		director.jump(&"sin", turn)


func _on_actor_died(actor_id: StringName, _killer: StringName, _witnesses: int) -> void:
	var base: StringName = StringName(String(actor_id).get_slice("#", 0))
	if Content.has_def(base):
		var def: ActorDef = Content.get_def(base) as ActorDef
		if def != null and def.age_group == Enums.AgeGroup.CHILD:
			_child_dead = true
			director.set_silence(&"child", true)


func _on_wounded(points: int, _tier: Enums.WoundTier) -> void:
	if points > _wounds and director.current_key() == &"ending":
		_chant_cut_s = tuning.chant_cut_s
		director.set_layer(&"ending", &"23_unfinished_mass_chant", MusicRules.SILENT_DB, tuning.min_fade_s)
	_wounds = points


func _tick_chant(delta: float) -> void:
	if _chant_cut_s <= 0.0:
		return
	_chant_cut_s -= delta
	if _chant_cut_s <= 0.0:
		director.set_layer(&"ending", &"23_unfinished_mass_chant", 0.0, tuning.drums_fade_s)


func _on_ending(ending: Enums.Ending) -> void:
	if not tuning.ending_tracks.has(int(ending)):
		return
	var id: StringName = tuning.ending_tracks[int(ending)]
	var ids: Array[StringName] = [id]
	if id == &"23_unfinished_mass_base":
		ids.append(&"23_unfinished_mass_chant")
	elif id == &"25_last_night_base":
		ids.append_array([&"25_last_night_church", &"25_last_night_baron"])
	for t: StringName in ids:
		director.library.request(t)
	# the sun goes black for the last time first
	var sun: StringName = MusicRules.sun_track(6)
	var wait: float = tuning.sun_delay_s + director.library.seconds(sun) + tuning.ending_after_sun_s if director.library.has(sun) else 0.0
	_after(wait, func() -> void: director.play(&"ending", ids, MusicRules.Priority.ENDING))


func _on_run_ended(cause: Enums.RunEnd) -> void:
	if cause == Enums.RunEnd.DEATH:
		if _death_player != 0:
			return
		_death_player = maxi(director.world.player_id(), 1)
		_death_seen = false
		director.library.request(&"13_bone_die")
		_after(tuning.death_delay_s, func() -> void:
			if _death_player != 0:
				director.play(&"death", [&"13_bone_die"], MusicRules.Priority.ENDING))
	elif cause == Enums.RunEnd.ENDING and tuning.epilogue_tracks.has(Game.state.run.ending):
		director.stop(&"ending")
		director.play(&"epilogue", [tuning.epilogue_tracks[Game.state.run.ending]], MusicRules.Priority.ENDING)


## The die rolls until the player is someone else, or alive again (the yard rebuilds; a new run resets all).
func _tick_death() -> void:
	if _death_player == 0:
		return
	var w: MusicWorld = director.world
	var dead: bool = w.player_dead()
	_death_seen = _death_seen or dead
	if (w.player_exists() and w.player_id() != _death_player and _death_player != 1) or (_death_seen and not dead):
		_death_player = 0
		director.stop(&"death")


# --- the circle and the wolf --------------------------------------------------------------------------

func ritual_begin() -> void:
	if director.play(&"circle", [&"10_circle_base", &"10_circle_drums"], MusicRules.Priority.RITUAL):
		director.set_layer(&"circle", &"10_circle_drums", MusicRules.SILENT_DB, 0.0)
	director.library.request(&"10_circle_succeeds")
	director.library.request(&"10_circle_breaks")
	_ritual = true
	_ritual_s = 0.0


func ritual_end(success: bool) -> void:
	if not _ritual:
		return
	_ritual = false
	var audible: bool = director.current_key() == &"circle"
	director.stop(&"circle", tuning.fight_end_fade_s)
	if audible:
		director.overlay(&"10_circle_succeeds" if success else &"10_circle_breaks")


## The chant was let go before it was a rite: the circle's music goes, with no sting.
func ritual_hush() -> void:
	if not _ritual:
		return
	_ritual = false
	director.stop(&"circle", tuning.fight_end_fade_s)


func _on_ritual_finished(_ritual_id: StringName, success: bool) -> void:
	ritual_end(success)


func _tick_ritual(delta: float) -> void:
	if not _ritual:
		return
	_ritual_s += delta
	if _ritual_s >= tuning.circle_drums_after_s:
		director.set_layer(&"circle", &"10_circle_drums", 0.0, tuning.drums_fade_s)


func wolf_hunt(on: bool) -> void:
	_hunt = on


## The base is there while the wolf is watched (or hunts); the drums only while it hunts.
func _tick_wolf() -> void:
	if not (_hunt or director.world.wolf_watched()):
		director.stop(&"wolf")
		return
	if not director.has_score(&"wolf"):
		if not director.play(&"wolf", [&"12_grey_wolf_base", &"12_grey_wolf_drums"], MusicRules.Priority.STINGER):
			return
		director.set_layer(&"wolf", &"12_grey_wolf_drums", MusicRules.SILENT_DB, 0.0)
	director.set_layer(&"wolf", &"12_grey_wolf_drums", 0.0 if _hunt else MusicRules.SILENT_DB, tuning.drums_fade_s)


# --- night ambushes -----------------------------------------------------------------------------------

func _tick_wave(delta: float) -> void:
	var wave: MusicWave = director.world.wave()
	if wave == null or director.world.player_dead():
		if _wave_id != 0:
			_end_fight(false)
			_wave_id = 0
		return
	if wave.id != _wave_id:
		_end_fight(false)
		_wave_id = wave.id
		_fight_on = false
		_drums = false
		_quiet_s = 0.0
		_penitents_done = false
		_preload_wave(wave)
	if Clock.phase() == Enums.Phase.NIGHT and director.world.in_valley():
		_fought = true
	if wave.done:
		_end_fight(true)
		return
	if MusicRules.fight_kind(wave.type_id) == MusicRules.KIND_SISTERS:
		_tick_sisters(wave)
		return
	if not _fight_on and (wave.blow or wave.close >= tuning.close_count):
		_begin_fight(wave)
	if not _fight_on:
		if wave.type_id == &"penitents":
			_tick_penitents(wave)
		return
	if director.has_score(&"fight"):
		var base: String = String(director.score_of(&"fight").voices[0].id).trim_suffix("_base")
		var next: Array = MusicRules.drums(_drums, _quiet_s, delta, wave.close, wave.elite_alive, wave.bursts_in >= 2, wave.alive, tuning)
		_drums = next[0]
		_quiet_s = next[1]
		director.set_layer(&"fight", StringName(base + "_drums"), 0.0 if _drums else MusicRules.SILENT_DB, tuning.drums_fade_s)


func _fight_stem(wave: MusicWave) -> String:
	return "11_ambush_men" if MusicRules.fight_kind(wave.type_id) == MusicRules.KIND_MEN else "14_ambush_things"


func _preload_wave(wave: MusicWave) -> void:
	if MusicRules.fight_kind(wave.type_id) == MusicRules.KIND_SISTERS:
		return
	for part: String in ["_base", "_drums", "_end"]:
		director.library.request(StringName(_fight_stem(wave) + part))


func _begin_fight(wave: MusicWave) -> void:
	var stem: String = _fight_stem(wave)
	var ids: Array[StringName] = [StringName(stem + "_base"), StringName(stem + "_drums")]
	_fight_on = true
	director.stop(&"penitents", tuning.fight_end_fade_s)
	_penitents_done = true
	if director.play(&"fight", ids, MusicRules.Priority.FIGHT, tuning.fight_fade_in_s):
		director.set_layer(&"fight", ids[1], MusicRules.SILENT_DB, 0.0)


## The Miserere comes on from their gate during the tell, and stops at the first blow.
func _tick_penitents(wave: MusicWave) -> void:
	var p: Vector3 = director.world.player_position()
	if _penitents_done or p == Vector3.INF or wave.from == Vector3.INF:
		return
	if not director.has_score(&"penitents"):
		if not director.play(&"penitents", [&"15_penitents"], MusicRules.Priority.FIGHT):
			return
	var dir: Vector3 = Vector3(wave.from.x - p.x, 0.0, wave.from.z - p.z).normalized()
	var progress: float = wave.tell_progress if wave.in_tell else 1.0
	var at: Vector3 = p + dir * lerpf(tuning.penitent_far_m, tuning.penitent_near_m, progress) + Vector3.UP * tuning.sister_height_m
	director.place(&"penitents", &"15_penitents", at, tuning.penitent_range_m, tuning.penitent_unit_m)


## Three voices, one on each sister: only the first is heard in the tell; a dead sister's voice stops.
func _tick_sisters(wave: MusicWave) -> void:
	var ids: Array[StringName] = [&"16_three_sisters_a", &"16_three_sisters_b", &"16_three_sisters_c"]
	if not director.has_score(&"sisters"):
		if not director.play(&"sisters", ids, MusicRules.Priority.FIGHT, tuning.fade_s):
			return
		for i: int in range(1, ids.size()):
			director.set_layer(&"sisters", ids[i], MusicRules.SILENT_DB, 0.0)
	_fight_on = true
	for i: int in range(ids.size()):
		var at: Vector3 = Vector3.INF
		var dead: bool = false
		if i < wave.sisters.size():
			at = wave.sisters[i]
			dead = at == Vector3.INF
		elif i < wave.marks.size():
			at = wave.marks[i]
		if at != Vector3.INF:
			director.place(&"sisters", ids[i], at + Vector3.UP * tuning.sister_height_m, tuning.sister_range_m, tuning.sister_unit_m)
		var heard: bool = not dead and (i == 0 or not wave.in_tell)
		director.set_layer(&"sisters", ids[i], wave.lullaby_db if heard else MusicRules.SILENT_DB, tuning.drums_fade_s)


func _end_fight(cleared: bool) -> void:
	var score: MusicScore = director.score_of(&"fight")
	if cleared and score != null and director.current() == score and score.started:
		director.overlay(StringName(String(score.voices[0].id).trim_suffix("_base") + "_end"))
	var fade_s: float = tuning.fight_end_fade_s if cleared else tuning.fade_s
	for key: StringName in [&"fight", &"sisters", &"penitents"]:
		director.stop(key, fade_s)
	_fight_on = false
	_penitents_done = true
