class_name WoundBlood
extends RefCounted
## The blood bar behind each wound point (P2-C; game-design.md 8.3). Pure.
## Every wound point is backed by a bar of `per_point` damage. A blow drains the bar; when it empties a wound point is added and the
## bar refills, with the overflow carried into the next bar, so a heavy blow can cross several points and a weak one needs several.
## `blood` is the bar that is left, 1 = full. Tiers, thresholds and the cap below Grievous stay WoundTrack's and CombatTuning's.


class Step extends RefCounted:
	var points: int = 0
	var blood: float = 1.0


## Points and bar after `damage` lands on `points` with `blood` left in the current bar.
static func drain(points: int, blood: float, damage: float, per_point: float, rules: CombatTuning) -> Step:
	var out: Step = Step.new()
	var pp: float = maxf(per_point, 0.001)
	var x: float = float(points) + (1.0 - clampf(blood, 0.0, 1.0)) + maxf(damage, 0.0) / pp
	var whole: int = floori(x + 0.00001)
	var after: int = whole
	if points < rules.wound_grievous_from:
		after = mini(after, rules.wound_cap_from_below)      # never a surprise death from below Grievous
	after = mini(after, rules.wound_points_max)
	out.points = after
	out.blood = 1.0 if after != whole or after >= rules.wound_points_max else clampf(1.0 - (x - float(whole)), 0.0, 1.0)
	if out.blood > 0.99999:
		out.blood = 1.0
	return out


## The damage a blow is worth to the blood: its own damage, or a bare severity x the bar. `severity` and `severity_before_block`
## scale it when a block took some of the blow away.
static func blow_damage(damage: float, severity: int, severity_before_block: int, per_point: float) -> float:
	var sev0: int = maxi(severity_before_block, 1)
	if damage <= 0.0:
		return float(maxi(severity, 0)) * per_point
	return damage * float(clampi(severity, 0, sev0)) / float(sev0)
