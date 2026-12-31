class_name WolfPackRules
extends RefCounted
## When the packs are out, how big they are, where they wander and how they come back (game-design.md 3, 8.6). Pure:
## no scene access; the choices are seeded from the valley seed and the run. A pack's saved entry holds plain values:
## key (which valley and run it belongs to), wolves (alive), refill (the day it is full again, -1 = none), x, z (where it
## is), way (the way point it makes for), turn (+1 or -1: which way round its loop).


static func seeded(parts: Array) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(["wolf_packs", parts])
	return rng


static func key_of(valley_seed: int, run: int) -> int:
	return hash(["wolf_packs", valley_seed, run])


static func pack_size(valley_seed: int, run: int, pack: int, t: WolfPackTuning) -> int:
	return seeded([valley_seed, run, pack, "size"]).randi_range(t.size_min, t.size_max)


static func is_night(hour: float, t: WolfPackTuning) -> bool:
	return hour >= t.hour_from or hour < t.hour_to


static func may_be_out(hour: float, shadow: int, opening_over: bool, t: WolfPackTuning) -> bool:
	return opening_over and shadow >= t.min_shadow and is_night(hour, t)


## The entries of `state` are made (or made anew for another valley or run) in place: one a territory.
static func ensure(state: Array[Dictionary], valley_seed: int, run: int, t: WolfPackTuning) -> void:
	var key: int = key_of(valley_seed, run)
	while state.size() < t.territories.size():
		state.append({})
	for i: int in range(t.territories.size()):
		var e: Dictionary = state[i]
		if e.has("key") and JsonUtil.to_int(e["key"]) == key:
			continue
		var rng: RandomNumberGenerator = seeded([valley_seed, run, i, "start"])
		var loop: PackedVector2Array = t.territories[i]
		var at: int = rng.randi_range(0, loop.size() - 1)
		var turn: int = 1 if rng.randf() < 0.5 else -1
		e["key"] = key
		e["wolves"] = pack_size(valley_seed, run, i, t)
		e["refill"] = -1
		e["x"] = loop[at].x
		e["z"] = loop[at].y
		e["way"] = posmod(at + turn, loop.size())
		e["turn"] = turn


static func wolves(e: Dictionary) -> int:
	return JsonUtil.to_int(e["wolves"])


static func place_of(e: Dictionary) -> Vector2:
	return Vector2(JsonUtil.to_float(e["x"]), JsonUtil.to_float(e["z"]))


static func set_place(e: Dictionary, at: Vector2) -> void:
	e["x"] = at.x
	e["z"] = at.y


## A wolf of the pack is dead on `day`: the pack is full again `refill_nights` nights on.
static func kill_one(e: Dictionary, day: int, t: WolfPackTuning) -> void:
	e["wolves"] = maxi(wolves(e) - 1, 0)
	e["refill"] = day + t.refill_nights


static func refill_due(e: Dictionary, day: int) -> bool:
	var due: int = JsonUtil.to_int(e["refill"])
	return due >= 0 and day >= due


static func refill(e: Dictionary, day: int, size: int) -> void:
	if refill_due(e, day):
		e["wolves"] = size
		e["refill"] = -1


static func way_of(e: Dictionary, loop: PackedVector2Array) -> Vector2:
	return loop[posmod(JsonUtil.to_int(e["way"]), loop.size())]


## The next way point: on round the loop, now and then back the way it came.
static func next_way(e: Dictionary, loop: PackedVector2Array, rng: RandomNumberGenerator) -> void:
	var turn: int = JsonUtil.to_int(e["turn"])
	if rng.randf() < 0.15:
		turn = -turn
	e["turn"] = turn
	e["way"] = posmod(JsonUtil.to_int(e["way"]) + turn, loop.size())


## The way point nearest `at`: the pack makes for it again after it was away from its loop.
static func rejoin(e: Dictionary, loop: PackedVector2Array, at: Vector2) -> void:
	var best: int = 0
	for i: int in range(loop.size()):
		if loop[i].distance_squared_to(at) < loop[best].distance_squared_to(at):
			best = i
	e["way"] = best


## Moves the pack's point `metres` along its way. True when it has come to the way point (the next one is chosen).
static func wander(e: Dictionary, loop: PackedVector2Array, metres: float, rng: RandomNumberGenerator) -> bool:
	var at: Vector2 = place_of(e)
	var to: Vector2 = way_of(e, loop)
	set_place(e, at.move_toward(to, metres))
	if at.distance_to(to) > metres:
		return false
	next_way(e, loop, rng)
	return true


static func on_ground(p: Vector2, t: WolfPackTuning) -> bool:
	for r: Rect2 in t.ground:
		if r.has_point(p):
			return true
	return false


## Places to trot off to from `from`, away from the player, the best first: far enough from the well, on ground, and no way
## there in a straight line passes nearer the well than it may.
static func ways_off(from: Vector2, player: Vector2, t: WolfPackTuning) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var away: Vector2 = from - player
	away = away.normalized() if away.length() > 0.1 else from.normalized()
	var floor_m: float = minf(from.length(), t.roam_keepout_m) - 0.1
	for reach: float in [t.leave_m, t.leave_m * 0.5]:
		for deg: float in [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 120.0, -120.0]:
			var p: Vector2 = from + away.rotated(deg_to_rad(deg)) * reach
			if p.length() >= t.roam_keepout_m and on_ground(p, t) and p.distance_to(player) > from.distance_to(player) \
					and Geometry2D.get_closest_point_to_segment(Vector2.ZERO, from, p).length() >= floor_m:
				out.append(p)
	return out


## `p` pushed out from the well to the roaming distance.
static func keep_out(p: Vector2, t: WolfPackTuning) -> Vector2:
	if p.length() >= t.roam_keepout_m:
		return p
	return (p.normalized() if p.length() > 0.1 else Vector2.DOWN) * t.roam_keepout_m
