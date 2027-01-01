class_name RiteRun
extends RefCounted
## The chant of a rite as it goes (studio/craft/plan.md 1, points 5 and 6): chant time, pauses, seeded disturbances, the
## cupped wind, the one behind, the outcome. Pure: whoever owns it feeds it each moment and shows what it says.

enum Outcome { GOING, DONE, BOTCH, STOPPED }    ## STOPPED: let go so soon that nothing came of it
enum Flame { STEADY, LEANING, GUTTERING, OUT, BLUE }
enum Event { NONE, WIND, BEHIND, CUPPED, MISSED }

const CAUSE_WIND: StringName = &"wind"
const CAUSE_TURNED: StringName = &"turned"
const CAUSE_LET_GO: StringName = &"let_go"
const CAUSE_BLOW: StringName = &"blow"
const CAUSE_ORDER: StringName = &"order"

var chant_s: float
var chanted_s: float = 0.0
var paused_s: float = 0.0                # all pauses together
var turned_s: float = 0.0                # turned away without a break
var gust_left_s: float = 0.0             # to cup the flame; 0: no gust now
var misses: int = 0
var outcome: Outcome = Outcome.GOING
var cause: StringName = &""
var moments_s: Array[float] = []         # chant time of each disturbance
var moments_wind: Array[bool] = []

var _tuning: RiteTuning
var _window_s: float
var _next: int = 0


func _init(tuning: RiteTuning, length_s: float, rng: RandomNumberGenerator, single_press: bool = false) -> void:
	_tuning = tuning
	chant_s = length_s
	_window_s = tuning.wind_window_single_s if single_press else tuning.wind_window_s
	var slots: int = tuning.moment_shares.size()
	for i: int in range(slots):
		var share: Vector2 = tuning.moment_shares[i]
		moments_s.append(length_s * rng.randf_range(share.x, share.y))
		moments_wind.append(true)
	for i: int in range(maxi(slots - tuning.wind_count, 0)):
		var free: Array[int] = []
		for k: int in range(slots):
			if moments_wind[k]:
				free.append(k)
		moments_wind[free[rng.randi_range(0, free.size() - 1)]] = false


## One moment. `chanting`: the song goes on; `cup`: the block key was pressed; `turned_deg`: how far from the candle.
func tick(delta: float, chanting: bool, cup: bool, turned_deg: float) -> Event:
	if outcome != Outcome.GOING:
		return Event.NONE
	if absf(turned_deg) > _tuning.turn_max_deg:
		turned_s += delta
		if turned_s > _tuning.turn_max_s:
			_botch(CAUSE_TURNED)
			return Event.NONE
	else:
		turned_s = 0.0
	if chanting:
		chanted_s += delta
	elif chanted_s < _tuning.chant_grace_s:
		outcome = Outcome.STOPPED
		return Event.NONE
	else:
		paused_s += delta
		if paused_s > _tuning.pause_max_s:
			_botch(CAUSE_LET_GO)
			return Event.NONE
	var event: Event = Event.NONE
	if gust_left_s > 0.0:
		if cup:
			gust_left_s = 0.0
			event = Event.CUPPED
		else:
			gust_left_s = maxf(gust_left_s - delta, 0.0)
			if gust_left_s <= 0.0:
				misses += 1
				if misses >= _tuning.misses_to_botch:
					_botch(CAUSE_WIND)
				return Event.MISSED
	elif _next < moments_s.size() and chanted_s >= moments_s[_next]:
		var wind: bool = moments_wind[_next]
		_next += 1
		if wind:
			gust_left_s = _window_s
			return Event.WIND
		return Event.BEHIND
	if chanted_s >= chant_s and gust_left_s <= 0.0 and _next >= moments_s.size():
		outcome = Outcome.DONE
	return event


## A blow landed.
func struck() -> void:
	if outcome == Outcome.GOING:
		_botch(CAUSE_BLOW)


func flame() -> Flame:
	if outcome == Outcome.DONE:
		return Flame.BLUE
	if outcome == Outcome.BOTCH:
		return Flame.OUT
	if gust_left_s > 0.0:
		return Flame.LEANING
	return Flame.GUTTERING if misses > 0 else Flame.STEADY


## 1 while all is well, towards 0 as the chanter turns away or falls silent: the flame shrinks with it.
func strength() -> float:
	var turned: float = turned_s / maxf(_tuning.turn_max_s, 0.01)
	return 1.0 - 0.6 * clampf(turned, 0.0, 1.0)


func _botch(why: StringName) -> void:
	outcome = Outcome.BOTCH
	cause = why
	gust_left_s = 0.0
