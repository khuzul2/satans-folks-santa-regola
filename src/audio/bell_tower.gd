class_name BellTower
extends Node
## The church bell (game-design.md 2). On Bus.bell_rang it strikes the tower position: Midnight is one
## soft stroke, every other bell a short peal of full strokes (counts and spacing in AudioTuning:
## Prime 3, Mass 5, Sext 3, Vespers 7, Compline 4, spaced 3.5 s so each long tail overlaps the next).
## Distance attenuation comes from the 3D player; the valley echo from the "Bells" bus (delay + reverb).
## On All Souls (game-design.md 2) it also tolls the dead by day after Mass: slow single strokes, once. That is no bell of
## the day: it sends no Bus.bell_rang and no `stroke`, so nothing reacts to it.

const FULL: StringName = &"cue_bell_full"
const MIDNIGHT: StringName = &"cue_bell_midnight"

signal stroke(bell: Enums.Bell, index: int)
signal knell(index: int)

var pool: AudioPool
var tuning: AudioTuning
var strokes_played: int = 0
var last_bell: int = -1
var last_stroke_stream: AudioStream = null

var _due: Array[float] = []                  # seconds until each queued stroke
var _cues: Array[AudioCue] = []
var _bells: Array[int] = []
var _index: Array[int] = []
var knell_left: int = 0
var _knell_in_s: float = 0.0
var _knell_day: int = -1                     # the day it has tolled on
var _seen_day: int = -1
var _seen_hour: float = -1.0


func setup(p_pool: AudioPool, p_tuning: AudioTuning) -> void:
	pool = p_pool
	tuning = p_tuning


func _ready() -> void:
	Bus.bell_rang.connect(ring)


func _process(delta: float) -> void:
	advance(delta)
	advance_knell(delta, Game.state.time.day, ValleyCalendar.run_day_of(Game.state), Clock.now_hours(),
			Game.state.run.flags.has(NextRun.RUN_OVER))


## The All Souls tolling: it begins only when the clock walks past the knell's hour (a jump does not ring).
func advance_knell(delta: float, day: int, run_day: int, hour: float, run_over: bool = false) -> void:
	var walked: bool = day == _seen_day and _seen_hour < tuning.knell_hour and hour >= tuning.knell_hour \
			and hour - _seen_hour <= tuning.knell_max_step_h
	_seen_day = day
	_seen_hour = hour
	if walked and day != _knell_day and not run_over and ValleyCalendar.is_all_souls(run_day):
		_knell_day = day
		knell_left = tuning.knell_strokes
		_knell_in_s = 0.0
	if knell_left <= 0:
		return
	if run_over or day != _knell_day or hour < tuning.knell_hour or hour > tuning.knell_latest_hour:
		knell_left = 0
		return
	_knell_in_s -= delta
	if _knell_in_s > 0.0:
		return
	_knell_in_s = tuning.knell_interval_s
	knell_left -= 1
	var cue: AudioCue = Content.get_def(FULL) as AudioCue
	if cue != null and pool != null:
		var p: AudioStreamPlayer3D = pool.play(cue, tuning.bell_position)
		if p != null:
			last_stroke_stream = p.stream
	strokes_played += 1
	knell.emit(tuning.knell_strokes - knell_left - 1)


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
