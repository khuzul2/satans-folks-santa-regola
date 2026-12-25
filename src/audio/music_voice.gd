class_name MusicVoice
extends RefCounted
## One player and its envelopes. Its volume is gain + level + occlusion + the equal-power gate (in or out) +
## duck (the Shadow under a score) + hush (pause). Every envelope moves at a rate, so nothing ever steps.

var id: StringName
var player: Node = null                 # AudioStreamPlayer or AudioStreamPlayer3D, made when the stream is there
var positional: bool = false
var gain_db: float = 0.0
var length_s: float = 0.0               # of the stream
var looping: bool = false
var started: bool = false
var elapsed_s: float = 0.0              # playback position by the director's own clock
var start_at_s: float = 0.0

var gate: float = 0.0
var gate_to: float = 0.0
var gate_s: float = 1.0
var level_db: float = 0.0
var level_to: float = 0.0
var level_rate: float = 1.0             # dB per second
var duck: float = 1.0                   # linear
var duck_to: float = 1.0
var duck_s: float = 1.0
var hush: float = 1.0                   # linear
var hush_to: float = 1.0
var hush_s: float = 0.3

var position: Vector3 = Vector3.ZERO
var occlusion_db: float = 0.0
var occlusion_to: float = 0.0
var cutoff_hz: float = 20500.0


func playing() -> bool:
	return started and player != null and player.get("playing") == true


## Level (dB) that plays now; SILENT_DB when it is out.
func volume_db() -> float:
	var out: float = gain_db + level_db + occlusion_db + MusicRules.presence_db(gate)
	out += linear_to_db(maxf(duck, 0.0001)) + linear_to_db(maxf(hush, 0.0001))
	return maxf(out, MusicRules.SILENT_DB)


func silent() -> bool:
	return gate <= 0.0 or duck <= 0.0 or hush <= 0.0


## Asks for the gate to open or close over `seconds`.
func set_gate(open: bool, seconds: float) -> void:
	gate_to = 1.0 if open else 0.0
	gate_s = seconds


func set_level(db: float, seconds: float) -> void:
	if is_equal_approx(db, level_to):
		return
	level_to = db
	level_rate = absf(db - level_db) / maxf(seconds, 0.001)


func step(delta: float) -> void:
	gate = move_toward(gate, gate_to, delta / maxf(gate_s, 0.001))
	level_db = move_toward(level_db, level_to, level_rate * delta)
	duck = move_toward(duck, duck_to, delta / maxf(duck_s, 0.001))
	hush = move_toward(hush, hush_to, delta / maxf(hush_s, 0.001))


## True once a one-shot has played to its end.
func finished() -> bool:
	return started and not looping and elapsed_s >= length_s


func apply() -> void:
	if player == null:
		return
	player.set("volume_db", volume_db())
	if positional:
		player.set("global_position", position)
		player.set("attenuation_filter_cutoff_hz", cutoff_hz)


## Makes the player under `parent` (not yet playing). False while there is no stream.
func make(parent: Node, stream: AudioStream, bus: StringName) -> void:
	length_s = stream.get_length()
	if positional:
		var p3: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		p3.stream = stream
		p3.bus = bus
		player = p3
	else:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.stream = stream
		p.bus = bus
		player = p
	player.name = String(id)
	parent.add_child(player)


func start() -> void:
	apply()
	elapsed_s = start_at_s
	player.call("play", start_at_s)
	started = true


func free_player() -> void:
	if player != null and is_instance_valid(player):
		player.call("stop")
		player.queue_free()
	player = null
	started = false
