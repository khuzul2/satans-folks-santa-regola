class_name Brew
extends RefCounted
## The pure progress of one brew (game-design.md 9.1, studio/craft/plan.md): its steps, each with its clock and its judgement,
## done or missed. No nodes, no input, no inventory: StateBrew feeds it what the player did in a tick and shows what it says.
## A step is its intro (nothing judged), the work and its outro. A missed step is counted once; the brew always goes on.

enum Stage { INTRO, WORK, OUTRO, DONE }

const GRIND: StringName = &"grind"
const HEAT: StringName = &"heat"
const POUR: StringName = &"pour"

## Events of one tick, in the order they happened.
const E_STEP: StringName = &"step"              ## a step begins (its line is shown)
const E_GROUND: StringName = &"ground"          ## the grinding is done: from here on what went into the mortar is lost
const E_MISSED: StringName = &"missed"          ## the step being worked was missed
const E_STROKE: StringName = &"stroke"          ## the pestle comes down on its beat
const E_BEAT: StringName = &"beat"              ## a press landed on the beat
const E_BOIL: StringName = &"boil_over"
const E_SPILL: StringName = &"spill"
const E_SET: StringName = &"poured"             ## the pouring stopped
const E_END: StringName = &"end"                ## the brew is finished

var tuning: CraftTuning
var single: bool = false             # one timed press a step instead of the held or repeated action
var toggle: bool = false             # a press starts a held action and the next one stops it
var steps: Array[StringName] = []
var index: int = 0
var stage: Stage = Stage.INTRO
var clock: float = 0.0               # seconds in this stage
var total: float = 0.0
var missed: int = 0
var ground: bool = false

var fine: float = 0.0                # grind: 0 whole .. 1 fine
var stroke_clock: float = 0.0        # grind: seconds since the last stroke of the pestle
var heat: float = 0.0                # heat: how hot the pan is, 0..1
var glow: float = 0.0                # heat: how hard the coals are blown, 0..1
var off_s: float = 0.0               # heat: seconds boiled over or cold
var fill: float = 0.0                # pour: share of the vial
var pouring: bool = false
var blowing: bool = false

var _failed: bool = false            # this step is already counted
var _latch: bool = false             # hold-or-toggle: the action is on
var _armed: bool = false             # pour and blow: the button was up once since the work began
var _taken: bool = false             # single: the one press is spent
var _beat_done: bool = false         # this stroke has had its press
var _poured: bool = false            # tipped at least once
var _boiling: bool = false
var _events: Array[StringName] = []


func _init(p_tuning: CraftTuning, p_steps: Array[StringName], p_single: bool = false, p_toggle: bool = false) -> void:
	tuning = p_tuning
	steps = p_steps.duplicate()
	if steps.is_empty():
		steps = [GRIND, HEAT, POUR] as Array[StringName]
	single = p_single
	toggle = p_toggle
	_begin_step()


func is_done() -> bool:
	return stage == Stage.DONE


## The step being worked; empty when the brew is done.
func step_id() -> StringName:
	return &"" if is_done() else steps[index]


## `stir`: radians the mouse or the stick went round in this tick. `press`: the use key went down. `held`: it is down.
func tick(delta: float, stir: float, press: bool, held: bool) -> Array[StringName]:
	_events = []
	if is_done():
		return _events
	clock += delta
	total += delta
	match stage:
		Stage.INTRO:
			if clock >= tuning.intro_of(step_id()):
				stage = Stage.WORK
				clock = 0.0
				_armed = not held
		Stage.WORK:
			match step_id():
				GRIND:
					_grind(delta, stir, press)
				HEAT:
					_heat(delta, press, held)
				POUR:
					_pour(delta, press, held)
				_:
					_end_step()
		Stage.OUTRO:
			_rest(delta)
			if clock >= tuning.outro_of(step_id()):
				index += 1
				if index >= steps.size():
					stage = Stage.DONE
					_events.append(E_END)
				else:
					_begin_step()
	return _events


func _begin_step() -> void:
	stage = Stage.INTRO
	clock = 0.0
	stroke_clock = 0.0
	_failed = false
	_latch = false
	_armed = false
	_taken = false
	_beat_done = false
	_poured = false
	_boiling = false
	pouring = false
	blowing = false
	if step_id() == HEAT:
		heat = tuning.heat_single_start if single else tuning.heat_start
		off_s = 0.0
	_events.append(E_STEP)


func _end_step() -> void:
	stage = Stage.OUTRO
	clock = 0.0
	pouring = false
	blowing = false
	if step_id() == GRIND and not ground:
		ground = true
		_events.append(E_GROUND)


func _miss() -> void:
	if _failed:
		return
	_failed = true
	missed += 1
	_events.append(E_MISSED)


## Between the work of two steps the coals sink and the glow dies.
func _rest(delta: float) -> void:
	glow = move_toward(glow, 0.0, tuning.heat_glow_rate * delta)


func _grind(delta: float, stir: float, press: bool) -> void:
	var before: int = floori(stroke_clock / tuning.grind_beat_s + 0.5)
	stroke_clock += delta
	var nearest: int = floori(stroke_clock / tuning.grind_beat_s + 0.5)
	if nearest != before:
		_beat_done = false                       # the window of the next stroke opens half way to it
	if floori(stroke_clock / tuning.grind_beat_s) != floori((stroke_clock - delta) / tuning.grind_beat_s):
		_events.append(E_STROKE)
	if single:
		fine = minf(fine + delta / tuning.grind_s, 1.0)
		if press and not _taken:
			_taken = true
			if fine < 1.0:
				_miss()                          # too early: the hands go on until it is fine
			else:
				_end_step()
				return
		if fine >= 1.0 and _failed:
			_end_step()
		elif clock >= tuning.grind_limit_s:
			_miss()
			_end_step()
		return
	fine += minf(absf(stir), tuning.grind_rad_cap_per_s * delta) / tuning.grind_rad_full
	if press and not _beat_done and nearest > 0 and absf(stroke_clock - float(nearest) * tuning.grind_beat_s) <= tuning.grind_beat_window_s:
		_beat_done = true
		fine += tuning.grind_beat_gain
		_events.append(E_BEAT)
	fine = minf(fine, 1.0)
	if fine >= 0.9999:
		fine = 1.0
		_end_step()
	elif clock >= tuning.grind_limit_s:
		_miss()
		_end_step()


func _heat(delta: float, press: bool, held: bool) -> void:
	if single:
		_heat_single(delta, press)
	else:
		if not held:
			_armed = true
		if toggle:
			if press:
				_latch = not _latch
			blowing = _latch
		else:
			blowing = held and _armed
		glow = move_toward(glow, 1.0 if blowing else 0.0, tuning.heat_glow_rate * delta)
		heat = clampf(heat + lerpf(-tuning.heat_fall_per_s, tuning.heat_rise_per_s, glow) * delta, 0.0, 1.0)
	var boiled: bool = heat > tuning.heat_boil
	if boiled and not _boiling:
		_events.append(E_BOIL)
	_boiling = boiled
	if boiled or (heat < tuning.heat_cold and clock > tuning.heat_warm_s and not (single and not _taken)):
		off_s += delta
		if off_s > tuning.heat_off_limit_s:
			_miss()
	if clock >= tuning.heat_s:
		if single and not _taken:
			_miss()
		_end_step()


## The coals catch and the pan heats by itself until the one press holds it where it is.
func _heat_single(delta: float, press: bool) -> void:
	var simmer: float = (tuning.heat_simmer_lo + tuning.heat_simmer_hi) * 0.5
	if press and not _taken:
		_taken = true
		if heat < tuning.heat_simmer_lo or heat > tuning.heat_simmer_hi:
			_miss()
	if _taken:
		heat = move_toward(heat, simmer, tuning.heat_rise_per_s * delta)
		glow = move_toward(glow, 0.35, tuning.heat_glow_rate * delta)
	else:
		heat = clampf(heat + tuning.heat_single_rise_per_s * delta, 0.0, 1.0)
		glow = move_toward(glow, 1.0, tuning.heat_glow_rate * delta)
		if off_s > tuning.heat_off_limit_s:
			_taken = true                        # boiled over: the pan is drawn off the worst of the coals
	blowing = not _taken


func _pour(delta: float, press: bool, held: bool) -> void:
	var want: bool = false
	if single:
		want = not _taken and clock >= tuning.pour_single_delay_s
		if press and not _taken and _poured:
			_taken = true
			want = false
	elif toggle:
		if press:
			_latch = not _latch
		want = _latch
	else:
		if not held:
			_armed = true
		want = held and _armed
	if want:
		pouring = true
		_poured = true
		fill += tuning.pour_per_s * delta
		if fill >= tuning.pour_spill:
			fill = tuning.pour_spill
			_events.append(E_SPILL)
			_miss()
			_end_step()
			return
	elif _poured:
		if absf(fill - tuning.pour_line) > tuning.pour_band:
			_miss()
		_events.append(E_SET)
		_end_step()
		return
	if clock >= tuning.pour_limit_s:
		_miss()
		_end_step()
