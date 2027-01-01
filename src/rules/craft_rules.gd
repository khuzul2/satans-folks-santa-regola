class_name CraftRules
extends RefCounted
## Potions (game-design.md 9.1, studio/craft/plan.md). Pure: values in, values out.


## How many a brew of `full` gives with `missed` missed steps: the share, rounded down, never under one.
static func yield_of(full: int, missed: int, weak_share: float) -> int:
	return full if missed <= 0 else maxi(floori(float(full) * weak_share), 1)


## Where half a yield would be nothing, the thing is weak instead.
static func is_weak(full: int, missed: int, weak_share: float) -> bool:
	return missed > 0 and floori(float(full) * weak_share) < 1


## Ingredient -> how many are missing for one brew. Empty = it can be brewed.
static func lacking(inputs: Dictionary[StringName, int], carried: Dictionary[StringName, int]) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for id: StringName in inputs:
		var have: int = carried[id] if carried.has(id) else 0
		if have < inputs[id]:
			out[id] = inputs[id] - have
	return out


## How many of `held` are weak: never more than are carried.
static func weak_held(weak: int, held: int) -> int:
	return clampi(weak, 0, maxi(held, 0))


## The weak ones are used last.
static func takes_weak(weak: int, held: int) -> bool:
	return held > 0 and held - weak_held(weak, held) <= 0


## A full number of hits, shots or seconds, or its share for a weak thing; never under one.
static func amount(full: int, weak: bool, weak_share: float) -> int:
	return maxi(floori(float(full) * weak_share), 1) if weak else full


static func is_grown(picked: Dictionary[StringName, int], spot: StringName, today: int, regrow_days: int) -> bool:
	return not picked.has(spot) or today >= picked[spot] + regrow_days


## `hours`: [from, to) on the 24 h clock, over midnight when from > to; equal ends = always.
static func in_hours(now_h: float, from_h: float, to_h: float) -> bool:
	if is_equal_approx(from_h, to_h):
		return true
	if from_h < to_h:
		return now_h >= from_h and now_h < to_h
	return now_h >= from_h or now_h < to_h
