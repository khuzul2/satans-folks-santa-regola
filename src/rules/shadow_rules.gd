class_name ShadowRules
extends RefCounted
## Satan's Shadow from points (game-design.md 10, 11, 2). Never falls.


## Shadow level 1..max_level for a point total. Thresholds: points needed for 2, 3, 4, 5.
static func level_for_points(points: int, rules: ShadowTuning) -> int:
	var level: int = rules.start_level
	for threshold: int in rules.thresholds:
		if points >= threshold:
			level += 1
	return mini(level, rules.max_level)


## Points after a deed: they only ever rise.
static func add_points(current: int, gained: int) -> int:
	return current + maxi(gained, 0)


static func points_for_level(level: int, rules: ShadowTuning) -> int:
	var idx: int = level - rules.start_level - 1
	if idx < 0:
		return 0
	if idx >= rules.thresholds.size():
		return rules.thresholds[rules.thresholds.size() - 1]
	return rules.thresholds[idx]


## Sum of the Shadow points of persistent deeds (crypt, cave, book, relic, Miclet woken).
static func persistent_points(deeds: Array[DeedDef]) -> int:
	var total: int = 0
	for d: DeedDef in deeds:
		total += d.points_unseen
	return total


## Points at the start of the next run: the larger of the persistent deeds and half the
## previous total (rounded down), capped (GD 11).
@warning_ignore("integer_division")
static func legacy_start_points(persistent: int, previous_total: int, rules: ShadowTuning) -> int:
	var half: int = previous_total / rules.legacy_carry_divisor
	return mini(maxi(persistent, half), rules.legacy_start_cap)


## Chance of a break-in after room_break_in_after_s in the inn room (GD 2).
static func room_break_in_chance(level: int, major_wound: bool, rules: ShadowTuning) -> float:
	if level < rules.room_break_in_min_shadow:
		return 0.0
	var idx: int = mini(level - rules.room_break_in_min_shadow, rules.room_break_in_chance.size() - 1)
	var chance: float = rules.room_break_in_chance[idx]
	if major_wound:
		chance += rules.room_break_in_major_bonus
	return clampf(chance, 0.0, 1.0)


static func inquisitor_pairs(letter_stolen_or_priest_dead: bool, rules: ShadowTuning) -> int:
	return rules.pairs_delayed if letter_stolen_or_priest_dead else rules.pairs_normal


static func inquisitor_arrival_delay_days(letter_stolen_or_priest_dead: bool, rules: ShadowTuning) -> int:
	return rules.delayed_arrival_days if letter_stolen_or_priest_dead else 0


static func curfew_active(level: int, rules: ShadowTuning) -> bool:
	return level >= rules.curfew_shadow
