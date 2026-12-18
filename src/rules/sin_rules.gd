class_name SinRules
extends RefCounted
## Cede to Sin counters and temptation checks (game-design.md 4).


static func add_cede(level: int, rules: SinTuning) -> int:
	return mini(level + 1, rules.sin_max)


static func is_brink(level: int, rules: SinTuning) -> bool:
	return level >= rules.brink_at


## Ceding to a sin that is already on the Brink is Surrender.
static func is_surrender(level: int, rules: SinTuning) -> bool:
	return level >= rules.brink_at


## Added Ire by a murder (delta, not the new level). A deed never takes a sin past sin_max.
## A villager stains once per cycle; a child adds more, at once, every time.
static func murder_ire_delta(ire_level: int, is_child: bool, stained_this_cycle: bool, rules: SinTuning) -> int:
	var want: int = 0
	if is_child:
		want = rules.child_murder_ire
	elif not stained_this_cycle:
		want = rules.murder_ire
	return clampi(want, 0, rules.sin_max - ire_level)


## True when the murder uses up the once-per-cycle stain of villagers.
static func murder_consumes_cycle_stain(is_child: bool, stained_this_cycle: bool) -> bool:
	return not is_child and not stained_this_cycle


## Trait stage from one sin: 0 none, 1 from trait_stage1_at, 2 from trait_stage2_at.
static func trait_stage(level: int, rules: SinTuning) -> int:
	if level >= rules.trait_stage2_at:
		return 2
	if level >= rules.trait_stage1_at:
		return 1
	return 0


static func temptation_possible_for_sin(level: int, rules: SinTuning) -> bool:
	return level >= rules.temptation_min_sin


## Band width as a share of the needle track: 60% - 8% x (sin - 2) - 5% x (Shadow - 3).
static func band_width(sin_level: int, shadow: int, rules: SinTuning) -> float:
	var s: int = clampi(sin_level, rules.temptation_min_sin, rules.sin_max)
	var h: int = clampi(shadow, rules.temptation_min_shadow, rules.temptation_max_shadow)
	return rules.band_base - rules.band_per_sin * float(s - rules.temptation_min_sin) \
			- rules.band_per_shadow * float(h - rules.temptation_min_shadow)


## Whether a check may start now. `blocked` is dialogue, bandaging or a ritual (it waits).
static func can_start_temptation(sin_level: int, shadow: int, seconds_since_last: float,
		checks_this_cycle: int, blocked: bool, rules: SinTuning) -> bool:
	if blocked:
		return false
	if shadow < rules.temptation_min_shadow or shadow > rules.temptation_max_shadow:
		return false
	if sin_level < rules.temptation_min_sin:
		return false
	if seconds_since_last < rules.temptation_cooldown_s:
		return false
	return checks_this_cycle < rules.temptations_per_day


static func temptation_failed(seconds_outside_band: float, rules: SinTuning) -> bool:
	return seconds_outside_band >= rules.fail_after_s
