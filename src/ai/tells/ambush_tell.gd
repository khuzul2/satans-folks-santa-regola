class_name AmbushTell
extends RefCounted
## The tell of a night ambush (game-design.md 8.8): what the player sees and hears before a wave strikes. Every sound has a visual twin
## and a subtitle (the director says the lines). One voice is the type's `tell_cue`, coming nearer from the bearing of the wave
## (`tell_start_m` to `tell_end_m`); a second voice (`tell_cue2`) may come from the marks, the places the visual twins stand and the
## bodies come from. Subclasses add the visual twin: eyes, moving torches, heaving graves; the moaning of the Struck has the mist.

var director: WaveDirector
var type: AmbushType
var marks: Array[Vector3] = []            # where the visual twins stand: the first ones are the gates the bursts come through
var plays: Array[int] = [0, 0]            # sounds played by voice, for tests
var shown: float = 1.0                    # LOOK-8: how much of the visible balls shows while a reveal is live (1 = all)

var _left_s: Array[float] = [0.0, 0.0]


static func create(kind: AmbushType.Tell) -> AmbushTell:
	match kind:
		AmbushType.Tell.EYES:
			return TellEyes.new()
		AmbushType.Tell.TORCHES:
			return TellTorches.new()
		AmbushType.Tell.BELL:
			return TellBell.new()
		AmbushType.Tell.CROWS:
			return TellCrows.new()
		AmbushType.Tell.CANDLES:
			return TellCandles.new()
		AmbushType.Tell.LIGHTS:
			return TellLights.new()
	return AmbushTell.new()


func begin(d: WaveDirector, t: AmbushType) -> void:
	director = d
	type = t
	marks = director.mark_spots(maxi(type.tell_visuals, 0))
	_left_s = [0.0, 0.0]
	_begin()


## Called every physics frame of the tell; `progress` 0..1.
func tick(delta: float, progress: float) -> void:
	_left_s[0] -= delta
	if type.tell_cue != &"" and _left_s[0] <= 0.0:
		_left_s[0] = _every(type.tell_every_s, director.tuning.tell_moan_every_s) * director.tell_scale
		plays[0] += 1
		var dist: float = lerpf(_dist(type.tell_start_m, director.tuning.tell_moan_start_m), _dist(type.tell_end_m, director.tuning.tell_moan_end_m), progress)
		var from: Vector3 = _bearing_point(dist, 0.5)
		if director.bell_at != Vector3.INF and String(type.tell_cue).begins_with("bell"):
			from = director.bell_at                  # a bell hangs where it hangs
		director.play_tell(type.tell_cue, from, type.tell_cue_db + director.tuning.tell_moan_db, type.tell_unit_m)
	_left_s[1] -= delta
	if type.tell_cue2 != &"" and _left_s[1] <= 0.0:
		_left_s[1] = maxf(type.tell_cue2_every_s, 0.2) * director.tell_scale
		plays[1] += 1
		var at: Vector3 = _bearing_point(lerpf(26.0, 14.0, progress), 0.8)
		if type.tell_cue2_at_marks and not marks.is_empty():
			at = marks[plays[1] % marks.size()]
		director.play_tell(type.tell_cue2, at + Vector3.UP, type.tell_cue2_db, type.tell_unit_m)
	_tick(delta, progress)


## The tell is over: the visual twins that must go, go.
func finish() -> void:
	_finish()


## The director is done with this wave (or freed): everything the tell changed in the world is put back.
func cleanup() -> void:
	_cleanup()


## LOOK-8: fades the visual twins that would stand out as bare balls of light; takes hold at the next `tick`.
func set_shown(k: float) -> void:
	shown = clampf(k, 0.0, 1.0)


## How many visual twins show now (tests, the proof harness).
func visible_marks() -> int:
	return 0


func _begin() -> void:
	pass


func _tick(_delta: float, _progress: float) -> void:
	pass


func _finish() -> void:
	pass


func _cleanup() -> void:
	pass


func _every(own: float, base: float) -> float:
	return own if own > 0.0 else base


func _dist(own: float, base: float) -> float:
	return own if own > 0.0 else base


## A point `dist` metres from the player, toward the first gate with a little scatter (`spread` radians).
func _bearing_point(dist: float, spread: float) -> Vector3:
	var p: Vector3 = director.player.global_position
	var gates: Array[Vector3] = director.gates()
	var dir: Vector3 = (gates[0] - p) if not gates.is_empty() else Vector3.FORWARD
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	dir = dir.rotated(Vector3.UP, director.rng().randf_range(-spread, spread))
	return p + dir * dist
