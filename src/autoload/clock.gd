extends Node
## Autoload Clock (architecture.md 5). Stub with the real API: a constant-rate clock over
## Game.state.time. The piecewise clock, bells and weather are M1-13.

const HOURS_PER_REAL_S: float = 24.0 / 1200.0     # M1-13: provisional, one cycle in 1,200 s
const DIALOGUE_SCALE: float = 0.25                # M1-13: provisional
const DAY_ROLLOVER_HOUR: float = 5.0
const DAWN_START: float = 5.0                     # M1-13: provisional phase edges
const DAY_START: float = 7.0
const DUSK_START: float = 18.0
const NIGHT_START: float = 20.0

var _dialogue: bool = false
var _last_phase: Enums.Phase = Enums.Phase.DUSK


func _ready() -> void:
	_last_phase = phase()


func _process(delta: float) -> void:
	advance(delta)


## Advances by `real_s` real seconds (tests call this directly).
func advance(real_s: float) -> void:
	if Game.state.time.held_by != &"":
		return
	var rate: float = HOURS_PER_REAL_S * (DIALOGUE_SCALE if _dialogue else 1.0)
	_add_hours(real_s * rate)


func now_hours() -> float:
	return Game.state.time.hour


func absolute_hours() -> float:
	var since: float = fposmod(Game.state.time.hour - DAY_ROLLOVER_HOUR, 24.0)
	return Game.state.time.day * 24.0 + since


func day() -> int:
	return Game.state.time.day


func phase() -> Enums.Phase:
	var h: float = Game.state.time.hour
	if h >= DAWN_START and h < DAY_START:
		return Enums.Phase.DAWN
	if h >= DAY_START and h < DUSK_START:
		return Enums.Phase.DAY
	if h >= DUSK_START and h < NIGHT_START:
		return Enums.Phase.DUSK
	return Enums.Phase.NIGHT


func set_dialogue(active: bool) -> void:
	_dialogue = active


func hold(reason: StringName, active: bool) -> void:
	var t: TimeState = Game.state.time
	if active:
		t.held_by = reason
	elif t.held_by == reason:
		t.held_by = &""


## Captures, tests and the Dream only.
func set_hour(hour: float) -> void:
	var t: TimeState = Game.state.time
	t.hour = fposmod(hour, 24.0)
	_after_move()


func _add_hours(h: float) -> void:
	var t: TimeState = Game.state.time
	var since: float = fposmod(t.hour - DAY_ROLLOVER_HOUR, 24.0)
	var days: int = floori((since + h) / 24.0)
	t.hour = fposmod(t.hour + h, 24.0)
	for i: int in days:
		t.day += 1
		Bus.day_started.emit(t.day)
	_after_move()


func _after_move() -> void:
	var p: Enums.Phase = phase()
	if p != _last_phase:
		_last_phase = p
		Bus.phase_changed.emit(p)
