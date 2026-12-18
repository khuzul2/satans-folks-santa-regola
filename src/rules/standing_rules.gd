class_name StandingRules
extends RefCounted
## Standing (hundredths) and Status (game-design.md 6).


static func clamp_standing(hundredths: int, rules: StandingTuning) -> int:
	return clampi(hundredths, rules.min_hundredths, rules.max_hundredths)


static func add(current: int, delta: int, rules: StandingTuning) -> int:
	return clamp_standing(current + delta, rules)


## Status -2..+2: standing rounded to the nearest whole, halves toward zero.
@warning_ignore("integer_division")
static func status_of(hundredths: int) -> int:
	var a: int = absi(hundredths)
	var q: int = a / 100
	if a % 100 > 50:
		q += 1
	return q if hundredths >= 0 else -q


static func price_percent(status: int, rules: StandingTuning) -> int:
	if rules.price_modifier_percent.has(status):
		return rules.price_modifier_percent[status]
	return 0


## Price in pennies after the Status modifier; rounds half up and never below 1.
@warning_ignore("integer_division")
static func adjusted_price(base: int, status: int, rules: StandingTuning) -> int:
	var scaled: int = (base * (100 + price_percent(status, rules)) + 50) / 100
	return maxi(scaled, 1) if base > 0 else 0


static func trade_refused_outside_inn(status: int, rules: StandingTuning) -> bool:
	return status <= rules.refuse_trade_status


static func doors_locked_by_day(status: int, rules: StandingTuning) -> bool:
	return status <= rules.locked_doors_status


static func watchmen_follow(status: int, rules: StandingTuning) -> bool:
	return status <= rules.locked_doors_status


static func attacked_on_sight_after_dusk(status: int, rules: StandingTuning) -> bool:
	return status <= rules.attack_on_sight_status


static func warnings_before_patrols(status: int, rules: StandingTuning) -> bool:
	return status >= rules.friendly_status


static func villagers_lie_to_inquisition(status: int, rules: StandingTuning) -> bool:
	return status >= rules.lie_status


## The scapegoat pillory: the first time Status reaches -2 through villagers, once per run,
## never after the murder of a child.
static func scapegoat_triggers(new_standing: int, scapegoat_used: bool, child_murdered: bool,
		rules: StandingTuning) -> bool:
	if scapegoat_used or child_murdered:
		return false
	return status_of(new_standing) <= rules.refuse_trade_status


## 0 none, 1 wary looks, 2 open hostility, from total sin on consecrated ground.
static func consecrated_reaction(total_sin: int, rules: StandingTuning) -> int:
	if total_sin >= rules.hostile_sin_total:
		return 2
	if total_sin >= rules.wary_sin_total:
		return 1
	return 0


static func holy_stamina_regen_multiplier(total_sin: int, on_holy_ground: bool, rules: StandingTuning) -> float:
	if on_holy_ground and total_sin >= rules.hostile_sin_total:
		return rules.holy_stamina_regen_multiplier
	return 1.0


static func priest_senses(total_sin: int, distance: float, rules: StandingTuning) -> bool:
	return total_sin >= rules.priest_sense_sin_total and distance <= rules.priest_sense_range
