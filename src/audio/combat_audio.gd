class_name CombatAudio
extends Node
## The sound of a fight (M2-14; art-direction.md 11, game-design.md 8.1: every hit has a sound).
##   play(id, position)  one cue, a random variation that is never the one before it, with a little pitch and
##                       volume jitter, 3D attenuation and occlusion by walls (a ray to the listener lowers and
##                       dulls the sound). Position Vector3.INF, or a cue with max_distance 0, plays it flat.
##   set_combat / combat_ping   "in combat": beds, the bell and the drone sink (AudioRules.duck_targets) and come
##                       back slowly when the fight is over. Cues sit on the Combat bus, which limits at -6 dBFS.
##   set_heartbeat       loops the Grievous heartbeat.
## Also listens to Bus.player_wounded (pain breath per tier, heartbeat when Grievous), Bus.parry_landed (the ring)
## and Bus.bandage_progress (cloth), so COMBAT only has to call play() for what the Bus does not announce.

signal combat_changed(in_combat: bool)

const FLAT: Vector3 = Vector3.INF

var tuning: AudioTuning
var pool: AudioPool
var in_combat: bool = false
var heartbeat_on: bool = false
var listener: Node3D = null                # null = the current camera
var plays: int = 0
var last_cue: StringName = &""
var last_stream: AudioStream = null
var last_walls: int = 0
var last_extra_db: float = 0.0
var last_flat: bool = false
var duck_db: Dictionary[StringName, float] = {}

var _flat: Array[AudioStreamPlayer] = []
var _last_variant: Dictionary[StringName, int] = {}
var _manual: bool = false
var _timeout: float = 0.0
var _hold: float = 0.0
var _beat: float = 0.0
var _points: int = 0
var _bandaging: bool = false


func setup(p_tuning: AudioTuning, p_pool: AudioPool) -> void:
	tuning = p_tuning
	pool = p_pool
	for k: StringName in AudioRules.duck_targets(tuning, false):
		duck_db[k] = 0.0
	while _flat.size() < tuning.combat_flat_voices:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "Flat%d" % _flat.size()
		add_child(p)
		_flat.append(p)
	Bus.player_wounded.connect(_on_wounded)
	Bus.parry_landed.connect(_on_parry)
	Bus.bandage_progress.connect(_on_bandage)
	Soul.effect_started.connect(_on_effect_started)


func _process(delta: float) -> void:
	step(delta)


## Advances the ducks, the "in combat" timeout and the heartbeat by `delta` seconds (tests call this directly).
func step(delta: float) -> void:
	if in_combat and not _manual:
		_timeout -= delta
		if _timeout <= 0.0:
			_end_combat()
	if not in_combat and _hold > 0.0:
		_hold -= delta
	var ducked: bool = in_combat or _hold > 0.0
	var targets: Dictionary[StringName, float] = AudioRules.duck_targets(tuning, ducked)
	for bus_name: StringName in targets:
		var now: float = AudioRules.duck_step(tuning, duck_db[bus_name], targets[bus_name], delta)
		if not is_equal_approx(now, duck_db[bus_name]):
			duck_db[bus_name] = now
			var idx: int = AudioServer.get_bus_index(bus_name)
			if idx >= 0:
				AudioServer.set_bus_volume_db(idx, now)
	if heartbeat_on:
		_beat -= delta
		if _beat <= 0.0:
			_beat = tuning.heartbeat_interval_s
			play(&"cue_heartbeat_grievous", FLAT)


func set_combat(value: bool) -> void:
	_manual = value
	if value:
		_hold = 0.0
		if not in_combat:
			in_combat = true
			combat_changed.emit(true)
	elif in_combat:
		_end_combat()


## A hit landed or something targets the player: "in combat" for combat_timeout_s more (game-design.md 8.2).
func combat_ping() -> void:
	_timeout = tuning.combat_timeout_s
	_hold = 0.0
	if not in_combat:
		in_combat = true
		combat_changed.emit(true)


func set_heartbeat(value: bool) -> void:
	if value and not heartbeat_on:
		_beat = 0.0
	heartbeat_on = value


func _end_combat() -> void:
	in_combat = false
	_manual = false
	_hold = tuning.combat_release_hold_s
	combat_changed.emit(false)


## Picks a variation of `cue` that is not the one picked before it (a single-stream cue repeats, it has no choice).
func pick(cue: AudioCue) -> AudioStream:
	if cue.streams.is_empty():
		return null
	var last: int = -1
	if _last_variant.has(cue.id):
		last = _last_variant[cue.id]
	var idx: int = AudioRules.pick_no_repeat(cue.streams.size(), last, Rng.stream(&"audio_variant"))
	_last_variant[cue.id] = idx
	return cue.streams[idx]


## Plays a cue (id with or without `cue_`). Returns the stream played, null when the cue is unknown or silent.
func play(id: StringName, position: Vector3 = FLAT) -> AudioStream:
	var cid: StringName = AudioRules.cue_id(id)
	if not Content.has_def(cid):
		Log.warn(&"audio", &"missing_cue", {"cue": cid})
		return null
	var cue: AudioCue = Content.get_def(cid) as AudioCue
	if cue == null:
		return null
	var stream: AudioStream = pick(cue)
	if stream == null:
		return null
	var jitter: float = tuning.combat_volume_jitter_db
	var extra: float = Rng.stream(&"audio_jitter").randf_range(-jitter, jitter) if jitter > 0.0 else 0.0
	last_cue = cid
	last_stream = stream
	last_walls = 0
	last_flat = position == FLAT or cue.max_distance <= 0.0
	plays += 1
	if last_flat:
		last_extra_db = extra
		_play_flat(cue, stream, extra)
		return stream
	last_walls = walls_between(position)
	extra += AudioRules.occlusion_db(tuning, last_walls)
	last_extra_db = extra
	var p: AudioStreamPlayer3D = pool.play(cue, position, stream, extra)
	if p != null and last_walls > 0:
		p.attenuation_filter_cutoff_hz = AudioRules.occlusion_cutoff_hz(tuning, last_walls)
	return stream


## Solid things between `position` and the listener (0 when there is no listener, or it is too near or too far).
func walls_between(position: Vector3) -> int:
	var node: Node3D = listener
	if node == null:
		node = get_viewport().get_camera_3d()
	if node == null:
		return 0
	var ear: Vector3 = node.global_position
	var dist: float = ear.distance_to(position)
	if dist < tuning.occlusion_min_distance_m or dist > tuning.occlusion_max_distance_m:
		return 0
	var from: Vector3 = position + (ear - position).normalized() * 0.3      # a hit on a wall must not count that wall
	var world: World3D = get_viewport().world_3d
	if world == null:
		return 0
	return AudioOcclusion.count_walls(world.direct_space_state, from, ear, AudioOcclusion.mask(), tuning.occlusion_max_walls)


func _play_flat(cue: AudioCue, stream: AudioStream, extra_db: float) -> void:
	var chosen: AudioStreamPlayer = _flat[0]
	var oldest: float = -1.0
	for p: AudioStreamPlayer in _flat:
		if not p.playing:
			chosen = p
			break
		var pos: float = p.get_playback_position()
		if pos > oldest:
			oldest = pos
			chosen = p
	chosen.stop()
	chosen.stream = ReadySounds.of(stream)
	chosen.bus = cue.bus
	chosen.volume_db = cue.volume_db + extra_db
	var pv: float = cue.pitch_variation
	chosen.pitch_scale = 1.0 + (Rng.stream(&"audio_pitch").randf_range(-pv, pv) if pv > 0.0 else 0.0)
	chosen.play()


func _on_wounded(points: int, tier: Enums.WoundTier) -> void:
	var worse: bool = points > _points
	_points = points
	set_heartbeat(tier == Enums.WoundTier.GRIEVOUS)
	if worse:
		var cue: StringName = AudioRules.pain_cue(tier)
		if cue != &"":
			play(cue, FLAT)


## The Cede to Ire is made: the roar, and the heart behind it (P2-C).
func _on_effect_started(effect_id: StringName) -> void:
	if effect_id == CedeRules.IRE_SURGE:
		play(&"cue_ire_surge", FLAT)
		play(&"cue_heartbeat_grievous", FLAT)


func _on_parry(position: Vector3) -> void:
	play(&"cue_parry_ring", position)


func _on_bandage(ratio: float) -> void:
	if ratio > 0.0 and ratio < 1.0 and not _bandaging:
		_bandaging = true
		play(&"cue_bandage", FLAT)
	elif ratio <= 0.0 or ratio >= 1.0:
		_bandaging = false
