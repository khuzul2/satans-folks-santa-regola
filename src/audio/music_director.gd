class_name MusicDirector
extends Node
## The soundtrack (art-direction.md 11): child of the Audio autoload, `Audio.music`. One score at a time by
## priority (MusicRules.Priority), over the Shadow bed. MusicTriggers decides what is asked for; this node
## mixes it: every start, stop and change fades, layers of a group start on the same sample and are never
## paused while they loop. With no music files nothing plays and the synthesised drones stay.

const BED: StringName = &"shadow"
const THEME: StringName = &"theme"
const THEME_TRACK: StringName = &"01_main_theme"
const DEBUG_KEY: StringName = &"debug"

var tuning: MusicTuning
var library: MusicLibrary
var world: MusicWorld
var triggers: MusicTriggers
var ambience: AmbienceDirector = null      # its drone stems give way to the Shadow bed when the files are there
var shadow_override: int = 0               # tests; 0 = Soul.shadow()

var _scores: Array[MusicScore] = []
var _bed: MusicScore
var _theme: MusicScore = null
var _theme_manual: bool = false
var _silences: Dictionary[StringName, bool] = {}
var _paused_s: float = 0.0
var _order: int = 0


func setup(p_library: MusicLibrary = null, p_world: MusicWorld = null, p_ambience: AmbienceDirector = null) -> void:
	tuning = load(MusicTuning.PATH) as MusicTuning
	library = p_library if p_library != null else MusicLibrary.new()
	world = p_world
	ambience = p_ambience


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if tuning == null:
		setup()
	if world == null:
		world = MusicWorld.new(get_tree())
	_bed = MusicScore.new()
	_bed.key = BED
	_bed.looping = true
	if bed_available():
		for id: StringName in MusicRules.SHADOW_STEMS:
			_bed.voices.append(_voice(id, true))
			library.request(id)
		if ambience != null:
			ambience.set_drone_stems(false)
	Log.info(&"audio", &"music_files", {"shadow": "music" if bed_available() else "old drone",
			"missing": library.missing().size(), "tracks": library.ids().size()})
	triggers = MusicTriggers.new()
	triggers.name = "Triggers"
	triggers.setup(self)
	add_child(triggers)


func _exit_tree() -> void:
	library.drain()


func _process(delta: float) -> void:
	advance(delta)


## Tests call this directly (with `set_process(false)`).
func advance(delta: float) -> void:
	var paused: bool = world.paused()
	_paused_s = _paused_s + delta if paused else 0.0
	if not paused:
		triggers.tick(delta)
	_arbitrate(paused)
	_mix_bed(paused)
	_mix_theme(paused)
	for score: MusicScore in _all():
		for v: MusicVoice in score.voices:
			_step_voice(score, v, delta)
	_sweep()
	library.release_unused(delta, tuning.unload_after_s, _in_use())


func bed_available() -> bool:
	for id: StringName in MusicRules.SHADOW_STEMS:
		if not library.has(id):
			return false
	return true


# --- asking -------------------------------------------------------------------------------------------

## Asks for a score of one or more tracks (they start together). A one-shot asked for while something higher
## plays, or in silence, is dropped (false); a loop waits its turn. A missing file: false, nothing happens.
func play(key: StringName, ids: Array[StringName], priority: MusicRules.Priority, fade_in_s: float = -1.0,
		fade_out_s: float = -1.0) -> bool:
	for id: StringName in ids:
		if not library.has(id):
			return false
	if ids.is_empty():
		return false
	var loops: bool = library.loops(ids[0])
	var top: MusicScore = current()
	if not loops and (_silences_priority(priority) or (top != null and top.priority > priority)):
		return false
	_retire(key, tuning.fade_s)
	var score: MusicScore = _make(key, ids, priority, fade_in_s, fade_out_s)
	_scores.append(score)
	return true


## A short piece on top of whatever plays (an end flourish, a hit): never arbitrated.
func overlay(id: StringName) -> bool:
	if not library.has(id) or is_silenced():
		return false
	_retire(StringName("on_" + String(id)), tuning.min_fade_s)
	var score: MusicScore = _make(StringName("on_" + String(id)), [id], MusicRules.Priority.NONE, tuning.min_fade_s, -1.0)
	score.looping = false
	_scores.append(score)
	return true


func stop(key: StringName, fade_s: float = -1.0) -> void:
	_retire(key, fade_s if fade_s >= 0.0 else tuning.fade_s)


## Everything but the Shadow bed goes.
func stop_all(fade_s: float = -1.0) -> void:
	for score: MusicScore in _scores:
		_fade_away(score, fade_s if fade_s >= 0.0 else tuning.fade_s)
	stop_theme()


## The live (not fading out) score of this key, null if there is none.
func score_of(key: StringName) -> MusicScore:
	for score: MusicScore in _scores:
		if score.key == key and not score.stopping:
			return score
	return null


func has_score(key: StringName) -> bool:
	return score_of(key) != null


## The score that wins now (it may still be loading).
func current() -> MusicScore:
	var best: MusicScore = null
	for score: MusicScore in _scores:
		if score.stopping or score.priority == MusicRules.Priority.NONE:
			continue
		if best == null or score.priority > best.priority or (score.priority == best.priority and score.order > best.order):
			best = score
	return best


func current_key() -> StringName:
	var c: MusicScore = current()
	return c.key if c != null else &""


## Level (dB) asked of one layer of a score, on top of the track's mix level.
func set_layer(key: StringName, id: StringName, db: float, fade_s: float) -> void:
	var score: MusicScore = score_of(key)
	var v: MusicVoice = score.voice(id) if score != null else null
	if v != null:
		v.set_level(db, maxf(fade_s, tuning.min_fade_s))


## Puts a positional voice in the world.
func place(key: StringName, id: StringName, at: Vector3, range_m: float, unit_m: float) -> void:
	var score: MusicScore = score_of(key)
	var v: MusicVoice = score.voice(id) if score != null else null
	if v == null:
		return
	v.position = at
	var p: AudioStreamPlayer3D = v.player as AudioStreamPlayer3D
	if p != null:
		p.max_distance = range_m
		p.unit_size = unit_m
		return
	v.set_meta(&"range", range_m)
	v.set_meta(&"unit", unit_m)


## Jumps a one-shot to `to_s` with a very short crossfade (a sin cut short collapses at once).
func jump(key: StringName, to_s: float) -> void:
	var old: MusicScore = score_of(key)
	if old == null or not old.started or old.voices.is_empty():
		return
	var id: StringName = old.voices[0].id
	_fade_away(old, tuning.collapse_fade_s)
	var score: MusicScore = _make(key, [id], old.priority, tuning.collapse_fade_s, -1.0)
	score.voices[0].start_at_s = to_s
	score.voices[0].gain_db = old.voices[0].gain_db
	_scores.append(score)


func set_silence(reason: StringName, on: bool) -> void:
	if on:
		_silences[reason] = true
	else:
		_silences.erase(reason)


func is_silenced() -> bool:
	return not _silences.is_empty()


## True when music stands in for a synthesised cue (its subtitle and visuals stay; the cue is not sounded).
func covers_cue(cue_id: StringName) -> bool:
	match AudioRules.cue_id(cue_id):
		&"cue_ambush_miserere":
			return library.has(&"15_penitents")
		&"cue_ambush_lullaby":
			return library.has(&"16_three_sisters_a") and library.has(&"16_three_sisters_b") and library.has(&"16_three_sisters_c")
	return false


# --- the menu theme ------------------------------------------------------------------------------------

## The main theme as menu music (there is no main menu yet; a paused game gets it by itself).
func play_theme() -> void:
	_theme_manual = true


func stop_theme() -> void:
	_theme_manual = false


func theme_playing() -> bool:
	return _theme != null and not _theme.stopping


# --- moments with no place in the game yet (tests, the console, later tasks) ----------------------------

## Satan's final command in the Dream.
func dream_command(on: bool) -> void:
	_toggle(&"command", [&"02_inverted_church_command"], MusicRules.Priority.ENDING, on)


func ritual_begin() -> void:
	triggers.ritual_begin()


func ritual_end(success: bool) -> void:
	triggers.ritual_end(success)


func ritual_hush() -> void:
	triggers.ritual_hush()


func wolf_hunt(on: bool) -> void:
	triggers.wolf_hunt(on)


func wolf_hit() -> void:
	overlay(&"12_grey_wolf_hit")


func mass() -> bool:
	return play(&"mass", [&"17_mass"], MusicRules.Priority.PLACE)


func inquisitor(on: bool) -> void:
	_toggle(&"inquisitor", [&"19_inquisitor_base", &"19_inquisitor_drums"], MusicRules.Priority.FIGHT, on)
	if on:
		set_layer(&"inquisitor", &"19_inquisitor_drums", MusicRules.SILENT_DB, 0.0)


func inquisitor_fight(on: bool) -> void:
	set_layer(&"inquisitor", &"19_inquisitor_drums", 0.0 if on else MusicRules.SILENT_DB, tuning.drums_fade_s)


func crypt(on: bool) -> void:
	_toggle(&"crypt", [&"20_crypt"], MusicRules.Priority.PLACE, on)


func altar(on: bool) -> void:
	_toggle(&"altar", [&"20_altar_bed"], MusicRules.Priority.PLACE, on)


func cave_voices(on: bool) -> void:
	_toggle(&"cave", [&"21_cave_voices"], MusicRules.Priority.PLACE, on)


## The empty cave: the piece and its bed together.
func cave_empty(on: bool) -> void:
	_toggle(&"cave", [&"21_cave_empty", &"21_cave_empty_bed"], MusicRules.Priority.PLACE, on)


func cave_hum() -> void:
	overlay(&"21_cave_hum")


func last_fight(on: bool) -> void:
	_toggle(&"last_fight", [&"22_silver_and_fire"], MusicRules.Priority.ENDING, on)


## The near-death loop takes the last fight's place (a crossfade, never stacked).
func near_death(on: bool) -> void:
	_toggle(&"near_death", [&"22_silver_and_fire_near_death"], MusicRules.Priority.ENDING, on)


func song() -> bool:
	return play(&"song", [&"27_song"], MusicRules.Priority.ENDING)


# --- console -------------------------------------------------------------------------------------------

## `music play <id>`: the track, flat, over everything.
func debug_play(id: StringName) -> bool:
	if not play(DEBUG_KEY, [id], MusicRules.Priority.DEBUG, tuning.min_fade_s):
		return false
	var v: MusicVoice = score_of(DEBUG_KEY).voices[0]
	v.positional = false
	return true


func report() -> Array[String]:
	var out: Array[String] = []
	out.append("score: %s%s" % [current_key() if current_key() != &"" else &"(silence)",
			" [silenced: %s]" % ", ".join(PackedStringArray(_silences.keys())) if is_silenced() else ""])
	for score: MusicScore in _all():
		for v: MusicVoice in score.voices:
			if v.started:
				out.append("  %s/%s %.1f dB%s" % [score.key, v.id, v.volume_db(), " (fading out)" if score.stopping else ""])
	var missing: Array[StringName] = library.missing()
	if not missing.is_empty():
		out.append("missing files: %d of %d (first: %s)" % [missing.size(), library.ids().size(), missing[0]])
	return out


# --- inside --------------------------------------------------------------------------------------------

## Whether a silence holds a score of this priority. A ceded sin's piece is heard through bleeding out (the sin is
## offered while wounded), not through any other reason.
func _silences_priority(priority: MusicRules.Priority) -> bool:
	for reason: StringName in _silences:
		if reason != &"bleeding" or priority != MusicRules.Priority.SIN:
			return true
	return false

func _toggle(key: StringName, ids: Array[StringName], priority: MusicRules.Priority, on: bool) -> void:
	if not on:
		stop(key)
	elif not has_score(key):
		play(key, ids, priority)


func _voice(id: StringName, looping: bool) -> MusicVoice:
	var v: MusicVoice = MusicVoice.new()
	v.id = id
	v.looping = looping
	v.gain_db = library.gain_db(id)
	v.positional = library.positional(id)
	v.hush_s = tuning.pause_in_s
	return v


func _make(key: StringName, ids: Array[StringName], priority: MusicRules.Priority, fade_in_s: float,
		fade_out_s: float) -> MusicScore:
	var score: MusicScore = MusicScore.new()
	score.key = key
	score.priority = priority
	score.looping = library.loops(ids[0])
	score.fade_in_s = maxf(fade_in_s if fade_in_s >= 0.0 else tuning.fade_s, tuning.min_fade_s)
	score.fade_out_s = maxf(fade_out_s if fade_out_s >= 0.0 else tuning.fade_s, tuning.min_fade_s)
	_order += 1
	score.order = _order
	for id: StringName in ids:
		score.voices.append(_voice(id, score.looping))
		library.request(id)
	return score


func _retire(key: StringName, fade_s: float) -> void:
	for score: MusicScore in _scores:
		if score.key == key:
			_fade_away(score, fade_s)


func _fade_away(score: MusicScore, fade_s: float) -> void:
	if score.stopping:
		return
	score.stopping = true
	score.fade_out_s = maxf(fade_s, tuning.min_fade_s)


func _all() -> Array[MusicScore]:
	var out: Array[MusicScore] = [_bed]
	out.append_array(_scores)
	if _theme != null:
		out.append(_theme)
	return out


func _in_use() -> Array[StringName]:
	var out: Array[StringName] = []
	for score: MusicScore in _all():
		for v: MusicVoice in score.voices:
			out.append(v.id)
	return out


## Starts every voice of `score` on the same mix block, once all their streams are there.
func _start(score: MusicScore) -> bool:
	var streams: Array[AudioStream] = []
	for v: MusicVoice in score.voices:
		var s: AudioStream = library.stream(v.id)
		if s == null:
			return false
		streams.append(s)
	for i: int in range(score.voices.size()):
		var v: MusicVoice = score.voices[i]
		v.make(self, streams[i], library.bus(v.id))
		if v.positional and v.has_meta(&"range"):
			var p: AudioStreamPlayer3D = v.player as AudioStreamPlayer3D
			p.max_distance = v.get_meta(&"range")
			p.unit_size = v.get_meta(&"unit")
		v.level_db = v.level_to
	AudioServer.lock()
	for v: MusicVoice in score.voices:
		v.start()
	AudioServer.unlock()
	score.started = true
	for v: MusicVoice in score.voices:
		Log.info(&"audio", &"music_started", {"score": String(score.key), "file": library.path(v.id), "playing": v.playing()})
	return true


func _arbitrate(paused: bool) -> void:
	var winner: MusicScore = current()
	var usual_s: float = tuning.fade_s
	if winner != null and winner.priority >= MusicRules.Priority.SIN:
		usual_s = tuning.sin_fade_s
	var theme_on: bool = _theme_manual and not paused
	for score: MusicScore in _scores:
		if score.stopping:
			for v: MusicVoice in score.voices:
				v.set_gate(false, score.fade_out_s)
			continue
		var silenced: bool = _silences_priority(score.priority)
		var give_way_s: float = tuning.silence_fade_s if silenced else usual_s
		var on: bool = not silenced and not theme_on and (score == winner or score.priority == MusicRules.Priority.NONE)
		if on:
			if not score.started and (paused or not _start(score)):
				continue
			for v: MusicVoice in score.voices:
				v.set_gate(true, score.fade_in_s if v.gate_to <= 0.0 and v.gate <= 0.0 else minf(score.fade_in_s, tuning.fade_s))
		elif not score.looping:
			_fade_away(score, give_way_s)             # an interrupted one-shot does not come back
			for v: MusicVoice in score.voices:
				v.set_gate(false, score.fade_out_s)
		else:
			for v: MusicVoice in score.voices:
				v.set_gate(false, give_way_s)


func _mix_bed(paused: bool) -> void:
	if _bed.voices.is_empty() or (not _bed.started and (paused or not _start(_bed))):
		return
	var level: int = shadow_override if shadow_override > 0 else Soul.shadow()
	var mix: Dictionary[StringName, float] = MusicRules.shadow_mix(level, tuning.shadow_core_low_db)
	var winner: MusicScore = current()
	var duck: float = 1.0
	var duck_s: float = tuning.shadow_duck_fade_s
	if is_silenced():
		duck = 0.0
		duck_s = tuning.silence_fade_s
	elif (winner != null and winner.priority >= MusicRules.Priority.SIN and winner.key != DEBUG_KEY) or world.dreaming():
		duck = 0.0
		duck_s = tuning.sin_fade_s if winner != null and winner.priority == MusicRules.Priority.SIN else tuning.fade_s
	elif winner != null and winner.started:
		duck = db_to_linear(tuning.shadow_under_score_db)
	for v: MusicVoice in _bed.voices:
		var db: float = mix[v.id]
		var on: bool = db > MusicRules.SILENT_DB
		v.set_gate(on, tuning.shadow_fade_s)
		if on:
			if v.gate <= 0.0:
				v.level_db = db
				v.level_to = db
			else:
				v.set_level(db, tuning.shadow_fade_s)
		if not is_equal_approx(v.duck_to, duck):
			v.duck_to = duck
			v.duck_s = duck_s / maxf(absf(duck - v.duck), 0.001) if duck_s > 0.0 else tuning.min_fade_s


func _mix_theme(paused: bool) -> void:
	var want: bool = (_theme_manual or (paused and _paused_s >= tuning.theme_delay_s)) and library.has(THEME_TRACK)
	if want:
		if _theme == null or _theme.stopping:
			if _theme != null:
				_theme.free_voices()
			_theme = _make(THEME, [THEME_TRACK], MusicRules.Priority.NONE, tuning.theme_fade_in_s, tuning.theme_fade_out_s)
			_theme.voices[0].level_db = tuning.theme_db
			_theme.voices[0].level_to = tuning.theme_db
		if not _theme.started and not _start(_theme):
			return
		_theme.voices[0].set_gate(true, tuning.theme_fade_in_s)
	elif _theme != null:
		_theme.stopping = true
		_theme.voices[0].set_gate(false, tuning.theme_fade_out_s)


## Pause: everything but the theme hushes; loops run on silently, one-shots are held where they are.
func _step_voice(score: MusicScore, v: MusicVoice, delta: float) -> void:
	var paused: bool = _paused_s > 0.0
	if score.key != THEME:
		v.hush_to = 0.0 if paused else 1.0
		v.hush_s = tuning.pause_out_s if paused else tuning.pause_in_s
	v.step(delta)
	if not v.started:
		return
	var held: bool = score.key != THEME and not score.looping and v.hush <= 0.0
	if v.player.get("stream_paused") != held:
		v.player.set("stream_paused", held)
	if not held:
		v.elapsed_s += delta
	if v.positional:
		_occlude(v, delta)
	v.apply()


## A positional piece behind walls is quieter and duller (the same rule as the fight's sounds).
func _occlude(v: MusicVoice, delta: float) -> void:
	var wait: float = v.get_meta(&"occlusion_wait", 0.0)
	wait -= delta
	if wait <= 0.0:
		wait = tuning.occlusion_check_s
		var walls: int = world.walls_between(v.position)
		v.occlusion_to = AudioRules.occlusion_db(Audio.tuning, walls)
		v.set_meta(&"cutoff_to", AudioRules.occlusion_cutoff_hz(Audio.tuning, walls) if walls > 0 else AudioPool.DEFAULT_CUTOFF_HZ * 4.0)
	v.set_meta(&"occlusion_wait", wait)
	v.occlusion_db = move_toward(v.occlusion_db, v.occlusion_to, tuning.occlusion_glide_db_per_s * delta)
	var to: float = v.get_meta(&"cutoff_to", AudioPool.DEFAULT_CUTOFF_HZ * 4.0)
	v.cutoff_hz = lerpf(v.cutoff_hz, to, clampf(delta * 8.0, 0.0, 1.0))


func _sweep() -> void:
	var keep: Array[MusicScore] = []
	for score: MusicScore in _scores:
		if (score.stopping and (not score.started or score.silent())) or score.finished():
			score.free_voices()
		else:
			keep.append(score)
	_scores = keep
	if _theme != null and _theme.stopping and (not _theme.started or _theme.voices[0].gate <= 0.0):
		_theme.free_voices()
		_theme = null
