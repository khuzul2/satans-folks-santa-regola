class_name VillageProbe
extends RefCounted
## What goes wrong in a village day, looked for every physics tick (tools/playtest/village_day, the integration test).
## Call `sample()` after each physics frame; `report()` gives the numbers.

const STALL_S: float = 3.0
const STALL_M: float = 0.5
const WANT_M: float = 0.3
const DOOR_SLOW_S: float = 12.0
const CHECK_EVERY: int = 6
const INSIDE_R: float = 0.18
const TOGETHER_M: float = 0.5
const TOGETHER_S: float = 1.5
const CHEST_M: float = 0.8
const MAX_LOG: int = 40
const REACH_M: float = 6.0               # a little one out of doors is this near the parent, or this near their own door
const DOOR_REACH_M: float = 6.0
const ALONE_S: float = 3.0
const VESPERS_H: float = 18.0
const EVENING_H: float = 20.0
const MORNING_H: float = 6.0               # they go to the first Mass with the house
const UNDER: int = 13


class Track:
	var seen: bool = false
	var live: bool = false
	var was_at: Vector3 = Vector3.ZERO
	var anchor: Vector3 = Vector3.ZERO
	var anchor_s: float = 0.0
	var door_s: float = 0.0
	var alone_s: float = 0.0
	var inside_s: float = 0.0
	var gap_n: int = 0
	var gap_sum: float = 0.0
	var gap_max: float = 0.0
	var gap_max_at: String = ""


var slice: VillageSlice
var tracks: Dictionary[StringName, Track] = {}
var issues: Dictionary[String, int] = {}             # kind -> how often
var log_lines: Dictionary[String, Array] = {}        # kind -> the first of them
var ticks: int = 0
var game_s: float = 0.0
var director_us: Array[int] = []
var tick_us: Array[int] = []
var most_bodies: int = 0
var beside_max: float = 0.0                          # farthest a little one was from the parent they were with
var beside_sum: float = 0.0
var beside_n: int = 0
var child_s: float = 0.0                             # child seconds out of doors
var _pairs: Dictionary[String, float] = {}
var _last_us: int = 0
var _terrain: Array[RID] = []


func _init(p_slice: VillageSlice) -> void:
	slice = p_slice
	for n: Node in slice.world.get_node("Chunks").find_children("*", "StaticBody3D", true, false) if slice.world.has_node("Chunks") else []:
		_terrain.append((n as StaticBody3D).get_rid())


static func clock_text() -> String:
	var h: float = Clock.now_hours()
	return "%02d:%02d" % [int(h), int(fposmod(h, 1.0) * 60.0)]


func note(kind: String, text: String) -> void:
	issues[kind] = issues.get(kind, 0) + 1
	if not log_lines.has(kind):
		log_lines[kind] = []
	if log_lines[kind].size() < MAX_LOG:
		log_lines[kind].append("%s %s" % [clock_text(), text])


func _v(p: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _space() -> PhysicsDirectSpaceState3D:
	return slice.get_world_3d().direct_space_state


## A clear line from the camera to the chest of somebody at `at`, inside the view.
func in_view(at: Vector3) -> bool:
	if slice.director.unseen(at):
		return false
	var cam: Camera3D = slice.get_viewport().get_camera_3d()
	if cam == null:
		return false
	for h: float in [1.5, 0.9]:
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(cam.global_position, at + Vector3.UP * h, Layers.WORLD | Layers.DOOR)
		if _space().intersect_ray(q).is_empty():
			return true
	return false


## `dt`: game seconds since the last sample.
func sample(dt: float) -> void:
	var d: VillageDirector = slice.director
	ticks += 1
	game_s += dt
	director_us.append(d.last_usec)
	var now: int = Time.get_ticks_usec()
	if _last_us > 0:
		tick_us.append(now - _last_us)
	_last_us = now
	var bodies: Array[CombatActor] = []
	var names: Array[StringName] = []
	for id: StringName in d.people():
		var t: Track = tracks.get(id)
		if t == null:
			t = Track.new()
			tracks[id] = t
		var a: CombatActor = d.body_of(id)
		if a == null or not a.visible:
			if t.live and ticks > 2 and in_view(t.was_at):
				note("gone_in_view", "%s at %s" % [id, _v(t.was_at)])
			t.live = false
			continue
		var at: Vector3 = a.global_position
		if not t.live:
			if t.seen and in_view(at):
				note("appeared_in_view", "%s at %s" % [id, _v(at)])
			t.anchor = at
			t.anchor_s = 0.0
			t.was_at = at
		t.live = true
		t.seen = true
		bodies.append(a)
		names.append(id)
		_gap(id, t, a)
		_headway(id, t, a, dt)
		_child(id, t, a, dt)
		if (ticks + names.size()) % CHECK_EVERY == 0:
			_solids(id, t, a, dt * CHECK_EVERY)
			t.was_at = at
	most_bodies = maxi(most_bodies, bodies.size())
	if ticks % CHECK_EVERY == 0:
		_together(names, bodies, dt * CHECK_EVERY)


func _gap(id: StringName, t: Track, a: CombatActor) -> void:
	var d: VillageDirector = slice.director
	if d.at_door(id):
		return
	var slot: PlaceSlot = d.slot_of(id)
	var gap: float = _flat(a.global_position, d.rule_position(id))
	t.gap_n += 1
	t.gap_sum += gap
	if gap > t.gap_max:
		t.gap_max = gap
		t.gap_max_at = "%s %s>%s %.2f at %s" % [clock_text(), slot.from_place, slot.to_place, slot.progress, _v(a.global_position)]


## Families (plan-children): little ones by their parent or their door, nobody under 13 out from Vespers, no child from 20:00.
func _child(id: StringName, t: Track, a: CombatActor, dt: float) -> void:
	var d: VillageDirector = slice.director
	var p: VillageDirector.Person = d._by_id[id]
	if not p.child:
		return
	child_s += dt
	if d.at_door(id):
		return
	var h: float = Clock.now_hours()
	if (h >= EVENING_H or h < MORNING_H) or (h >= VESPERS_H and p.age < UNDER):
		t.alone_s += dt
		if t.alone_s > ALONE_S:
			note("child_out_late", "%s age %d at %s %s>%s" % [id, p.age, _v(a.global_position), p.slot.from_place, p.slot.to_place])
			t.alone_s = -60.0
		return
	if p.age >= VillageChildren.LITTLE_UNDER:
		return
	var home: PlaceDef = d.home_of(id)
	var parent: StringName = d.parent_of(id)
	var near_door: bool = home != null and _flat(a.global_position, home.outside) < DOOR_REACH_M
	var parent_out: bool = parent != &"" and d.body_of(parent) != null
	var gap: float = _flat(a.global_position, d.position_of(parent)) if parent_out else INF
	if p.with_parent and parent_out and p.slot.from_place == p.slot.to_place:
		beside_max = maxf(beside_max, gap)
		beside_sum += gap
		beside_n += 1
	if near_door or gap <= REACH_M:
		t.alone_s = 0.0
		return
	t.alone_s += dt
	if t.alone_s > ALONE_S:
		note("little_alone", "%s %.1f m from %s at %s %s>%s with=%s" % [id, gap, parent, _v(a.global_position), p.slot.from_place,
				p.slot.to_place, p.with_parent])
		t.alone_s = -10.0


func _headway(id: StringName, t: Track, a: CombatActor, dt: float) -> void:
	var d: VillageDirector = slice.director
	var brain: VillagerBrain = a.brain as VillagerBrain
	var slot: PlaceSlot = d.slot_of(id)
	if d.at_door(id):
		t.door_s += dt
		if t.door_s > DOOR_SLOW_S:
			var who: VillageDirector.Person = d._by_id[id]
			var door: Door = d.door_of(who.door)
			note("slow_door", "%s %s>%s at %s phase %s %s" % [id, slot.from_place, slot.to_place, _v(a.global_position),
					VillageDirector.Phase.keys()[who.phase], _what(door) if door != null else "-"])
			for i: int in range(a.get_slide_collision_count()):
				var c: KinematicCollision3D = a.get_slide_collision(i)
				note("slow_door_hit", "%s %s normal %s at %s inside %s" % [id, _what(c.get_collider() as Node), _v(c.get_normal()),
						_v(c.get_position()), _v(who.inside)])
			t.door_s = 0.0
	else:
		t.door_s = 0.0
	var wants: bool = brain != null and brain.goal != Vector3.INF and _flat(a.global_position, brain.goal) > WANT_M \
			and not brain.routine_paused and not brain.provoked
	if not wants or _flat(a.global_position, t.anchor) > STALL_M:
		t.anchor = a.global_position
		t.anchor_s = 0.0
		return
	t.anchor_s += dt
	if t.anchor_s > STALL_S:
		note("stall", "%s %s>%s %.2f at %s goal %s" % [id, slot.from_place, slot.to_place, slot.progress, _v(a.global_position), _v(brain.goal)])
		t.anchor_s = 0.0


func _solids(id: StringName, t: Track, a: CombatActor, dt: float) -> void:
	if a.seated:
		return                                  # on a bench, on purpose
	var at: Vector3 = a.global_position
	var space: PhysicsDirectSpaceState3D = _space()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = INSIDE_R
	capsule.height = 1.0
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.collision_mask = Layers.WORLD | Layers.DOOR
	q.exclude = _terrain
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.9)
	var hits: Array[Dictionary] = space.intersect_shape(q, 2)
	if not hits.is_empty():
		var body: Node = hits[0]["collider"]
		var sl: PlaceSlot = slice.director.slot_of(id)
		note("in_door_leaf" if body is Door else "inside_solid", "%s in %s at %s %s>%s door=%s" % [id, _what(body), _v(at), sl.from_place,
				sl.to_place, slice.director.at_door(id)])
	if t.live and _flat(t.was_at, at) < 2.0 and _flat(t.was_at, at) > 0.02:
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(t.was_at + Vector3.UP * CHEST_M, at + Vector3.UP * CHEST_M,
				Layers.WORLD | Layers.DOOR, _terrain)
		var hit: Dictionary = space.intersect_ray(ray)
		if not hit.is_empty():
			var wall: Node = hit["collider"]
			var door: Door = wall as Door
			var kind: String = "through_wall"
			if door != null:
				kind = "through_open_leaf" if door.is_open() else "through_shut_door"
			note(kind, "%s through %s at %s" % [id, _what(wall), _v(at)])
	var down: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 3.0, Layers.WORLD)
	var floor_hit: Dictionary = space.intersect_ray(down)
	var floor_y: float = -INF
	if not floor_hit.is_empty():
		var point: Vector3 = floor_hit["position"]
		floor_y = point.y
	if at.y - floor_y > 0.45 and not a.is_on_floor():
		t.inside_s += dt
		if t.inside_s > 1.0:
			note("fall_or_float", "%s %.2f over the floor at %s" % [id, at.y - floor_y, _v(at)])
			t.inside_s = 0.0
	else:
		t.inside_s = 0.0
	var ground: float = HeightField.shared().height_at(at.x, at.z)
	if at.y < ground - 0.6:
		note("under_ground", "%s %.2f under at %s" % [id, ground - at.y, _v(at)])


## A short name of a solid, and for a door its state and who is where.
func _what(n: Node) -> String:
	var door: Door = n as Door
	if door == null:
		return str(n.get_path()).right(60)
	return "%s(%s%s)" % [door.door_id, Enums.DoorState.keys()[door.state()], "" if door.is_settled() else " moving"]


func _together(names: Array[StringName], bodies: Array[CombatActor], dt: float) -> void:
	var near: Dictionary[String, float] = {}
	for i: int in range(bodies.size()):
		for k: int in range(i + 1, bodies.size()):
			if _flat(bodies[i].global_position, bodies[k].global_position) >= TOGETHER_M:
				continue
			var key: String = "%s+%s" % [names[i], names[k]]
			near[key] = _pairs.get(key, 0.0) + dt
			if near[key] >= TOGETHER_S and near[key] - dt < TOGETHER_S:
				var s: PlaceSlot = slice.director.slot_of(names[i])
				var other: PlaceSlot = slice.director.slot_of(names[k])
				note("two_in_one", "%s at %s (%s>%s, %s>%s)" % [key, _v(bodies[i].global_position), s.from_place, s.to_place,
						other.from_place, other.to_place])
	_pairs = near


## Doors that are not shut, or a house door that should be locked and is not. `user`ed ones are left out.
func doors_at_night() -> void:
	for n: Node in slice.world.find_children("*", "AnimatableBody3D", true, false):
		var door: Door = n as Door
		if door == null:
			continue
		if door.state() == Enums.DoorState.OPEN:
			note("door_open_at_night", String(door.door_id))
		elif door.locked and door.state() == Enums.DoorState.CLOSED:
			note("door_unlocked_at_night", String(door.door_id))


## Everybody out of doors now, by where they are going.
func outdoors() -> String:
	var d: VillageDirector = slice.director
	var out: Dictionary[String, int] = {}
	for id: StringName in d.people():
		var slot: PlaceSlot = d.slot_of(id)
		if d.body_of(id) == null and d.is_indoors(id):
			continue
		var key: String = String(slot.to_place) if slot.from_place == slot.to_place else "walking to %s" % slot.to_place
		out[key] = out.get(key, 0) + 1
	return str(out)


func report() -> Dictionary:
	var gap_max: float = 0.0
	var gap_sum: float = 0.0
	var gap_n: int = 0
	var worst: Array[Array] = []
	for id: StringName in tracks:
		var t: Track = tracks[id]
		gap_sum += t.gap_sum
		gap_n += t.gap_n
		gap_max = maxf(gap_max, t.gap_max)
		if t.gap_n > 0:
			worst.append([t.gap_max, t.gap_sum / t.gap_n, "%s %s" % [id, t.gap_max_at]])
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return {"ticks": ticks, "game_s": game_s, "gap_max": gap_max, "gap_mean": gap_sum / maxf(gap_n, 1.0), "worst": worst.slice(0, 8),
			"issues": issues, "log": log_lines, "most_bodies": most_bodies,
			"director_us_mean": _mean(director_us), "director_us_p99": _pct(director_us, 0.99), "director_us_max": _pct(director_us, 1.0),
			"tick_us_mean": _mean(tick_us), "tick_us_p99": _pct(tick_us, 0.99),
			"child_s": child_s, "beside_max": beside_max, "beside_mean": beside_sum / maxf(beside_n, 1.0)}


static func _mean(a: Array[int]) -> float:
	var total: float = 0.0
	for v: int in a:
		total += v
	return total / maxf(a.size(), 1.0)


static func _pct(a: Array[int], f: float) -> int:
	if a.is_empty():
		return 0
	var s: Array[int] = a.duplicate()
	s.sort()
	return s[mini(int(s.size() * f), s.size() - 1)]
