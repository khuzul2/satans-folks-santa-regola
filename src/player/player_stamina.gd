class_name PlayerStamina
extends RefCounted
## Stamina (game-design.md 8.2): regenerates after a delay, winded at 0. Pure; Player owns one.

var value: float = 100.0
var winded_left: float = 0.0
var since_spend: float = 999.0
var _tuning: PlayerTuning


func _init(tuning: PlayerTuning, start_value: float) -> void:
	_tuning = tuning
	value = clampf(start_value, 0.0, tuning.stamina_max)


func is_winded() -> bool:
	return winded_left > 0.0


func ratio() -> float:
	return value / _tuning.stamina_max


## True when the amount was available (a dodge with less than the cost left still goes, down to 0).
func can_spend() -> bool:
	return value > 0.0 and not is_winded()


func spend(amount: float) -> void:
	value = maxf(value - amount, 0.0)
	since_spend = 0.0
	if value <= 0.0:
		winded_left = _tuning.winded_s


## A full bar and breath again (the Cede to Ire).
func refill() -> void:
	value = _tuning.stamina_max
	winded_left = 0.0


## `regen_mult`: Soul.modifier(&"stamina_regen") times the wound factor. `max_factor`: wound cap.
func tick(delta: float, regen_mult: float, max_factor: float) -> void:
	since_spend += delta
	if winded_left > 0.0:
		winded_left = maxf(winded_left - delta, 0.0)
	var cap: float = _tuning.stamina_max * max_factor
	if value > cap:
		value = cap
	else:
		var regen_s: float = minf(delta, since_spend - _tuning.stamina_regen_delay_s)
		if regen_s > 0.0 and value < cap:
			value = minf(value + _tuning.stamina_regen_per_s * regen_mult * regen_s, cap)
