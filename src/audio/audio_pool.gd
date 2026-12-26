class_name AudioPool
extends Node
## Pool of 3D one-shot players (architecture.md 5: Audio is thin, logic lives here). All players are
## allocated once in warm_up(); play() reuses a finished one, or steals the oldest when all are busy,
## so no node is ever created while the game runs. Variants of a cue never repeat back to back.

const DEFAULT_CUTOFF_HZ: float = 5000.0      # AudioStreamPlayer3D's own distance filter; occlusion lowers it

var tuning: AudioTuning
var plays: int = 0
var steals: int = 0
var last_player: AudioStreamPlayer3D = null
var last_stream: AudioStream = null

var _players: Array[AudioStreamPlayer3D] = []
var _last_variant: Dictionary[StringName, int] = {}


func setup(p_tuning: AudioTuning) -> void:
	tuning = p_tuning
	warm_up(tuning.pool_size)


func warm_up(count: int) -> void:
	while _players.size() < count:
		var p: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		p.name = "Shot%d" % _players.size()
		add_child(p)
		_players.append(p)


func player_count() -> int:
	return _players.size()


func playing_count() -> int:
	var n: int = 0
	for p: AudioStreamPlayer3D in _players:
		if p.playing:
			n += 1
	return n


## Plays `cue` at a world position. `stream` overrides the variant pick (a caller that picks its own,
## like FootstepPlayer); `extra_db` is added to the cue's volume. Returns the player used (null: silent cue).
func play(cue: AudioCue, position: Vector3, stream: AudioStream = null, extra_db: float = 0.0) -> AudioStreamPlayer3D:
	var chosen: AudioStream = stream
	if chosen == null:
		if cue.streams.is_empty():
			return null
		var last: int = -1
		if _last_variant.has(cue.id):
			last = _last_variant[cue.id]
		var idx: int = AudioRules.pick_no_repeat(cue.streams.size(), last, Rng.stream(&"audio_variant"))
		_last_variant[cue.id] = idx
		chosen = cue.streams[idx]
	var p: AudioStreamPlayer3D = _acquire()
	p.stream = ReadySounds.of(chosen)
	p.bus = cue.bus
	p.volume_db = cue.volume_db + extra_db
	p.max_distance = cue.max_distance
	p.unit_size = maxf(cue.max_distance * tuning.unit_size_ratio, 1.0)
	var pv: float = cue.pitch_variation
	p.pitch_scale = 1.0 + (Rng.stream(&"audio_pitch").randf_range(-pv, pv) if pv > 0.0 else 0.0)
	p.attenuation_filter_cutoff_hz = DEFAULT_CUTOFF_HZ
	p.global_position = position
	p.play()
	plays += 1
	last_player = p
	last_stream = chosen
	return p


func _acquire() -> AudioStreamPlayer3D:
	var oldest: AudioStreamPlayer3D = _players[0]
	var oldest_pos: float = -1.0
	for p: AudioStreamPlayer3D in _players:
		if not p.playing:
			return p
		var pos: float = p.get_playback_position()
		if pos > oldest_pos:
			oldest_pos = pos
			oldest = p
	steals += 1
	oldest.stop()
	return oldest
