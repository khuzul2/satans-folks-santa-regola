class_name WoundTrack
extends RefCounted
## Wound points 0..9 of the player (game-design.md 8.3). Pure.


static func tier(points: int, rules: CombatTuning) -> Enums.WoundTier:
	if points >= rules.wound_points_max:
		return Enums.WoundTier.DEAD
	if points >= rules.wound_grievous_from:
		return Enums.WoundTier.GRIEVOUS
	if points >= rules.wound_major_from:
		return Enums.WoundTier.MAJOR
	if points >= rules.wound_minor_from:
		return Enums.WoundTier.MINOR
	if points >= 1:
		return Enums.WoundTier.GLANCING
	return Enums.WoundTier.UNHURT


## Points after a hit of this severity. A hit that starts below Grievous never passes
## wound_cap_from_below, so Grievous is always a moment and never a surprise death.
static func add_hit(points: int, severity: int, rules: CombatTuning) -> int:
	var sev: int = maxi(severity, 0)
	var after: int = points + sev
	if points < rules.wound_grievous_from:
		after = mini(after, rules.wound_cap_from_below)
	return mini(after, rules.wound_points_max)


static func is_dead(points: int, rules: CombatTuning) -> bool:
	return points >= rules.wound_points_max


static func is_grievous(points: int, rules: CombatTuning) -> bool:
	return tier(points, rules) == Enums.WoundTier.GRIEVOUS


## Seconds left to live in Grievous, given seconds spent in it.
static func bleed_out_left(seconds_in_grievous: float, rules: CombatTuning) -> float:
	return maxf(rules.bleed_out_s - seconds_in_grievous, 0.0)


static func bled_out(seconds_in_grievous: float, rules: CombatTuning) -> bool:
	return seconds_in_grievous >= rules.bleed_out_s


## The emergency bandage: Grievous only, one charge, not twice in one night.
static func can_bandage(points: int, has_charge: bool, used_this_night: bool, rules: CombatTuning) -> bool:
	return is_grievous(points, rules) and has_charge and not used_this_night


static func bandage_duration_s(black_veins_stage2: bool, rules: CombatTuning) -> float:
	return rules.bandage_s_black_veins if black_veins_stage2 else rules.bandage_s


static func bandage_result_points(rules: CombatTuning) -> int:
	return rules.wound_after_bandage


## Glancing wounds fade 1 point per glancing_fade_s outside combat. The caller resets its
## timer whenever the points change or combat starts. Only tiers 1-2 fade.
static func points_after_fade(points: int, seconds_out_of_combat: float, rules: CombatTuning) -> int:
	if tier(points, rules) != Enums.WoundTier.GLANCING:
		return points
	var steps: int = floori(seconds_out_of_combat / rules.glancing_fade_s)
	return maxi(points - steps, 0)


## True healing at the inn room: down to inn_heal_to points (never raises).
static func points_after_inn(points: int, rules: CombatTuning) -> int:
	return mini(points, rules.inn_heal_to)


static func points_after_herbalist(_points: int) -> int:
	return 0


static func stamina_regen_multiplier(points: int, rules: CombatTuning) -> float:
	var t: Enums.WoundTier = tier(points, rules)
	if t == Enums.WoundTier.MINOR:
		return rules.minor_regen_multiplier
	return 1.0


static func max_stamina_multiplier(points: int, rules: CombatTuning) -> float:
	var t: Enums.WoundTier = tier(points, rules)
	if t == Enums.WoundTier.MAJOR:
		return rules.major_max_stamina_multiplier
	return 1.0


static func speed_multiplier(points: int, rules: CombatTuning) -> float:
	var t: Enums.WoundTier = tier(points, rules)
	if t == Enums.WoundTier.MAJOR:
		return rules.major_speed_multiplier
	if t == Enums.WoundTier.GRIEVOUS:
		return rules.grievous_speed_multiplier
	return 1.0


static func can_sprint(points: int, rules: CombatTuning) -> bool:
	return tier(points, rules) != Enums.WoundTier.GRIEVOUS


static func leaves_blood_drops(points: int, rules: CombatTuning) -> bool:
	return points >= rules.wound_minor_from


static func steady_bleeding_trail(points: int, rules: CombatTuning) -> bool:
	return points >= rules.wound_major_from
