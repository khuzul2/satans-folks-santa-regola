class_name BellTower
extends Node
## The church bell (game-design.md 2). On Bus.bell_rang it strikes the tower position: Midnight is one
## soft stroke, every other bell a short peal of full strokes (counts and spacing in AudioTuning:
## Prime 3, Mass 5, Sext 3, Vespers 7, Compline 4, spaced 3.5 s so each long tail overlaps the next).
## Distance attenuation comes from the 3D player; the valley echo from the "Bells" bus (delay + reverb).

const FULL: StringName = &"cue_bell_full"
const MIDNIGHT: StringName = &"cue_bell_midnight"

signal stroke(bell: Enums.Bell, index: int)

var pool: AudioPool
var tuning: AudioTuning
var strokes_played: int = 0
var last_bell: int = -1
var last_stroke_stream: AudioStream = null

var _due: Array[float] = []                  # seconds until each queued stroke
var _cues: Array[AudioCue] = []
var _bells: Array[int] = []
var _index: Array[int] = []


func setup(p_pool: AudioPool, p_tuning: AudioTuning) -> void:
	pool = p_pool
	tuning = p_tuning


func _ready() -> void:
	Bus.bell_rang.connect(ring)


func _process(delta: float) -> void:
	advance(delta)


## Starts a bell: queues its strokes, the first one at once.
func ring(bell: Enums.Bell) -> void:
	var n: int = tuning.bell_strokes[int(bell)]
	var cue: AudioCue = Content.get_def(MIDNIGHT if bell == Enums.Bell.MIDNIGHT else FULL) as AudioCue
	if cue == null:
		return
	last_bell = int(bell)
	for i: int in range(n):
		_due.append(float(i) * tuning.stroke_interval_s)
		_cues.append(cue)
		_bells.append(int(bell))
		_index.append(i)
	advance(0.0)


func pending() -> int:
	return _due.size()


func advance(delta: float) -> void:
	var i: int = 0
	while i < _due.size():
		_due[i] -= delta
		if _due[i] <= 0.0:
			_strike(_cues[i], _bells[i] as Enums.Bell, _index[i])
			_due.remove_at(i)
			_cues.remove_at(i)
			_bells.remove_at(i)
			_index.remove_at(i)
		else:
			i += 1


func _strike(cue: AudioCue, bell: Enums.Bell, index: int) -> void:
	var p: AudioStreamPlayer3D = pool.play(cue, tuning.bell_position)
	if p != null:
		last_stroke_stream = p.stream
	strokes_played += 1
	stroke.emit(bell, index)
