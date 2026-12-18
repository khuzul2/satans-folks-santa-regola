class_name DeedRules
extends RefCounted
## Booking a deed (game-design.md 6, 10): repeat limits, cap groups, seen or unseen.
## Pure: the caller (Soul, M3-03) owns the dictionaries and applies the result with commit().
##
## memory: Dictionary[String, float]   key -> last booked day (or floor of the absolute hour for
##                                     PER_HOUR); for ONCE and PER_SUBJECT the value is 1.
## group_totals: Dictionary[StringName, int]   cap_group -> Shadow points already booked.


static func memory_key_for(def: DeedDef, subject_id: StringName) -> String:
	match def.repeat:
		Enums.DeedRepeat.PER_SUBJECT, Enums.DeedRepeat.PER_SUBJECT_AND_DAY:
			return "%s|%s" % [def.id, subject_id]
	return String(def.id)


## `seen` is true when someone saw it or evidence that points to the player was found.
## `now_hours` is absolute in-game hours (day * 24 + hour), used for PER_HOUR.
static func book(def: DeedDef, subject_id: StringName, seen: bool, day: int, now_hours: float,
		memory: Dictionary[String, float], group_totals: Dictionary[StringName, int]) -> DeedBooking:
	var b: DeedBooking = DeedBooking.new()
	b.deed_id = def.id
	b.cap_group = def.cap_group
	var key: String = memory_key_for(def, subject_id)
	var has_last: bool = memory.has(key)
	var last: float = memory[key] if has_last else 0.0
	match def.repeat:
		Enums.DeedRepeat.ONCE, Enums.DeedRepeat.PER_SUBJECT:
			if has_last:
				return b
			b.memory_value = 1.0
		Enums.DeedRepeat.PER_SUBJECT_AND_DAY, Enums.DeedRepeat.PER_DAY:
			if has_last and roundi(last) == day:
				return b
			b.memory_value = float(day)
		Enums.DeedRepeat.PER_HOUR:
			var hour_index: float = floorf(now_hours)
			if has_last and last == hour_index:
				return b
			b.memory_value = hour_index
		Enums.DeedRepeat.ALWAYS:
			b.memory_value = 0.0
	b.memory_key = key if def.repeat != Enums.DeedRepeat.ALWAYS else ""

	var points: int = def.points_seen if seen else def.points_unseen
	if def.cap > 0 and def.cap_group != &"":
		var used: int = group_totals[def.cap_group] if group_totals.has(def.cap_group) else 0
		var remaining: int = maxi(def.cap - used, 0)
		if remaining == 0 and points > 0:
			b.memory_key = ""
			return b
		points = mini(points, remaining)
	b.booked = true
	b.shadow_points = points
	b.standing_delta = def.standing if seen else 0
	return b


## Writes what book() decided into the caller's dictionaries.
static func commit(b: DeedBooking, memory: Dictionary[String, float], group_totals: Dictionary[StringName, int]) -> void:
	if not b.booked:
		return
	if b.memory_key != "":
		memory[b.memory_key] = b.memory_value
	if b.cap_group != &"" and b.shadow_points > 0:
		var used: int = group_totals[b.cap_group] if group_totals.has(b.cap_group) else 0
		group_totals[b.cap_group] = used + b.shadow_points
