class_name MicletRules
extends RefCounted
## When the grey wolf may be seen, where it may stand and why it goes (game-design.md 8.7). Pure: everything is seeded from
## the valley seed, the run, the night and the slot, so one seed gives the same nights and the same places.

const LEAVE_BLOCKED: StringName = &"blocked"      # an ambush, a fight, a talk, a roof
const LEAVE_NONE: StringName = &""
const LEAVE_FLOOR: StringName = &"floor"          # too close: gone at once
const LEAVE_NEAR: StringName = &"near"
const LEAVE_APPROACH: StringName = &"approach"
const LEAVE_LANTERN: StringName = &"lantern"
const LEAVE_SHOT: StringName = &"shot"
const LEAVE_PATIENCE: StringName = &"patience"
const LEAVE_FAR: StringName = &"far"


static func is_night(hour: float, t: MicletTuning) -> bool:
	return hour >= t.night_from_hour or hour < t.night_to_hour


## The hour counted on through midnight (01:00 = 25).
static func night_hour(hour: float) -> float:
	return hour + 24.0 if hour < 12.0 else hour


static func night_key(run: int, day: int) -> int:
	return run * 100000 + day


static func seeded(valley_seed: int, run: int, day: int, slot: int, what: String) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([valley_seed, run, day, slot, "miclet", what])
	return rng


## How many sightings this night allows: 1 at Shadow 1 (and once a run), 1 or 2 at Shadow 2, none below or above.
static func quota(shadow: int, valley_seed: int, run: int, day: int, t: MicletTuning) -> int:
	if shadow == 1:
		return 1
	if shadow == 2:
		return 2 if seeded(valley_seed, run, day, 0, "count").randf() < t.s2_two_chance else 1
	return 0


## Shadow 1 has one sighting a run: whether this night may be the one. Seeded, so it is not simply the first night out.
static func s1_night(valley_seed: int, run: int, day: int, t: MicletTuning) -> bool:
	return seeded(valley_seed, run, day, 0, "s1_night").randf() < t.s1_night_chance


## The night hour from which sighting number `slot` of this night may happen.
static func open_hour(shadow: int, valley_seed: int, run: int, day: int, slot: int, t: MicletTuning) -> float:
	var roll: float = seeded(valley_seed, run, day, slot, "hour").randf()
	if shadow == 1:
		return t.night_from_hour + roll * t.s1_open_spread_h
	return t.night_from_hour + float(slot) * t.s2_slot_gap_h + roll * t.s2_open_spread_h


static func seen_tonight(state: MicletState, run: int, day: int) -> int:
	return state.night_count if state.night_key == night_key(run, day) else 0


static func may_appear(state: MicletState, shadow: int, valley_seed: int, run: int, day: int, hour: float, t: MicletTuning) -> bool:
	if not state.opening_over:
		return false                     # never during the opening (game-design.md 8.7)
	if not state.present or state.dead or state.driven_off_until > float(day) * 24.0 + fposmod(hour - 5.0, 24.0):
		return false
	if not is_night(hour, t):
		return false
	if shadow == 1 and (state.first_seen_run == run or not s1_night(valley_seed, run, day, t)):
		return false
	var n: int = seen_tonight(state, run, day)
	if n >= quota(shadow, valley_seed, run, day, t):
		return false
	return night_hour(hour) >= open_hour(shadow, valley_seed, run, day, n, t)


## Books a sighting at the moment the player sees it.
static func record(state: MicletState, shadow: int, run: int, day: int) -> void:
	var key: int = night_key(run, day)
	state.night_count = seen_tonight(state, run, day) + 1
	state.night_key = key
	if shadow == 1:
		state.first_seen_run = run


## The seeded places (x, z) beside the ways a player walks, shuffled: the ones tried first.
static func way_spots(valley_seed: int, run: int, day: int, slot: int, t: MicletTuning) -> PackedVector2Array:
	var rng: RandomNumberGenerator = seeded(valley_seed, run, day, slot, "ways")
	var out: PackedVector2Array = PackedVector2Array()
	for route: PackedVector2Array in t.routes:
		for i: int in range(route.size() - 1):
			var along: Vector2 = route[i + 1] - route[i]
			var side: Vector2 = along.normalized().orthogonal()
			var walked: float = 0.0
			while walked < along.length():
				var p: Vector2 = route[i] + along.normalized() * walked + side * rng.randf_range(-t.route_side_m, t.route_side_m)
				if p.length() >= t.village_keepout_m:
					out.append(p)
				walked += t.route_step_m
	for i: int in range(out.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var swap: Vector2 = out[i]
		out[i] = out[j]
		out[j] = swap
	return out


## The seeded places (x, z) off the ways, in the order they are tried.
static func spots(valley_seed: int, run: int, day: int, slot: int, t: MicletTuning) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	add_spots(out, seeded(valley_seed, run, day, slot, "spots"), t.spot_count, t)
	return out


## Draws `count` more of those places into `out` from their generator: the director makes the list a piece at a time.
static func add_spots(out: PackedVector2Array, rng: RandomNumberGenerator, count: int, t: MicletTuning) -> void:
	var total: float = 0.0
	for r: Rect2 in t.haunts:
		total += r.get_area()
	var upto: int = mini(out.size() + count, t.spot_count)
	while out.size() < upto and total > 0.0:
		var pick: float = rng.randf() * total
		var rect: Rect2 = t.haunts[0]
		for r: Rect2 in t.haunts:
			rect = r
			pick -= r.get_area()
			if pick <= 0.0:
				break
		var p: Vector2 = Vector2(rng.randf_range(rect.position.x, rect.end.x), rng.randf_range(rect.position.y, rect.end.y))
		if p.length() >= t.village_keepout_m:
			out.append(p)


## Seconds a leaving takes, from the turn to nothing.
static func leave_s(t: MicletTuning) -> float:
	return t.turn_s + t.fade_s


## Why the wolf goes now, or LEAVE_NONE. `closing` is the player's speed toward it (m/s), `walked` how much nearer the player
## has come since seeing it, `watched_s` how long it has been looked at.
static func leave_reason(distance: float, closing: float, walked: float, lit_for_s: float, shot: bool, watched_s: float,
		patience_s: float, t: MicletTuning) -> StringName:
	if distance < t.floor_m:
		return LEAVE_FLOOR
	# while it goes, the player keeps coming and it draws off: what is left between them must not fall under the floor
	var run_up: float = maxf(closing, 0.0) * leave_s(t) - t.leave_speed * t.fade_s
	if distance <= maxf(t.near_m, t.floor_m + run_up + t.closing_margin_m):
		return LEAVE_NEAR
	if shot:
		return LEAVE_SHOT
	if walked >= t.approach_m:
		return LEAVE_APPROACH
	if lit_for_s >= t.lantern_beat_s:
		return LEAVE_LANTERN
	if watched_s >= patience_s:
		return LEAVE_PATIENCE
	if distance > t.far_gone_m:
		return LEAVE_FAR
	return LEAVE_NONE
