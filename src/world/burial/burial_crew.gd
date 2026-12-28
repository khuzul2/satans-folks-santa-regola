class_name BurialCrew
extends RefCounted
## The two who dig (studio/village/plan-graves.md), for BurialDirector: chosen from the village, called from home with spades,
## held by the grave and moved about the churchyard by hand: digging, lowering, filling, and the others into the common grave.
## Their work is what changes the graves while anybody looks (the director's `on_*`). All points are in the church's frame.

## Logical clips of the work, merged into every villager's archetype (VillageDirector). Where the library lacks one, a clip of
## the day's work stands in.
const CLIPS: Dictionary[StringName, StringName] = {
	&"mourn": &"Mourn", &"mourn_b": &"Mourn_B", &"mourn_c": &"Mourn_C",
	&"dig": &"Dig", &"dig_in": &"Dig_In_Pit", &"dig_lean": &"Dig_Lean", &"pit_climb": &"Pit_Climb_Out", &"fill_in": &"Fill_In",
	&"dig_r": &"Dig_R", &"dig_in_r": &"Dig_In_Pit_R", &"fill_in_r": &"Fill_In_R",        # the same, thrown to the other hand
	&"lift_head": &"Lift_Head", &"lift_feet": &"Lift_Feet", &"carry_head": &"Carry_Head", &"carry_feet": &"Carry_Feet",
	&"lower_head": &"Lower_Head", &"lower_feet": &"Lower_Feet", &"swing_head": &"Swing_Head", &"swing_feet": &"Swing_Feet",
}
const STAND_INS: Dictionary[StringName, StringName] = {
	&"dig": &"act_plant", &"dig_in": &"act_plant", &"fill_in": &"act_harvest", &"dig_lean": &"idle", &"pit_climb": &"idle",
	&"dig_r": &"act_plant", &"dig_in_r": &"act_plant", &"fill_in_r": &"act_harvest",
	&"lift_head": &"act_pick", &"lift_feet": &"act_pick", &"carry_head": &"walk", &"carry_feet": &"walk",
	&"lower_head": &"act_pick", &"lower_feet": &"act_pick", &"swing_head": &"act_reach", &"swing_feet": &"act_reach",
}
const REST_A: Vector2 = Vector2(-0.45, 1.85)     # in the grave's frame: where the two wait, at its foot
const REST_B: Vector2 = Vector2(0.45, 1.85)
const SPADE: String = "res://scenes/props/burial/spade_held.tscn"
const DIG_CUE: StringName = &"burial_dig"
const EARTH_CUE: StringName = &"burial_earth"
const LIFT_S: float = 2.6            # where the clips are missing
const LOWER_S: float = 9.0
const SWING_S: float = 5.6
const DOWN_S: float = 7.0
const RELEASE_S: float = 3.8
const BLEND_S: float = 0.6           # from the end of the carry onto the place of the set-down
const CLIMBS_M: float = 1.5          # how high Pit_Climb_Out takes a man
## The places for the clips of the work at the common grave, in its own frame (x, z, yaw as GravePit.STANDS): at its two ends,
## along its length, so that the earth flies to the heap on -Z.
const COMMON_STANDS: Dictionary[StringName, Vector3] = {
	&"Dig": Vector3(-2.9, 0.0, -90.0), &"Dig_R": Vector3(2.9, 0.0, 90.0), &"Dig_Lean": Vector3(-2.95, 0.35, -90.0),
	&"Dig_In_Pit": Vector3(-1.3, 0.0, -90.0), &"Pit_Climb_Out": Vector3(-1.3, 0.0, 90.0),
}


class Digger:
	var id: StringName
	var body: CombatActor
	var held: bool = false
	var late: bool = false                   # the clock was set: to be put there at once, when the village can
	var clip: StringName = &""
	var at: Vector2 = Vector2.ZERO           # churchyard point they are sent to
	var y: float = 0.0                       # below the ground in the pit
	var cycle: int = -1                      # of the clip in hand: a marker passed once each time
	var bite_cycle: int = -1
	var timer_s: float = 0.0
	var lean_left_s: float = 0.0
	var spade: Node3D
	var climbs_s: float = -1.0               # climbing out of the pit: how long
	var stood: Transform3D                   # ...and from where
	var deep_m: float = 0.0
	var in_common: bool = false              # which pit he went down into


var diggers: Array[Digger] = []
var replaced: bool = false                   # one replacement a morning
var used: Array[StringName] = []
var off: bool = false                        # nobody more comes: the rest is done unseen

var _dir: BurialDirector
var _carry_t: float = 0.0
var _carry_step: int = 0                     # 0 go to it, 1 lift, 2 walk, 3 onto the place, 4 set down
var _own_carry: bool = false
var _mid: Transform3D                        # the pair's frame while carried
var _from_at: Array[Transform3D] = []        # where the two stood as the carry ended
var _done_release: bool = false
var _thrown_s: float = -1.0
var _pair: BurialPair
var _lean_clock_s: float = 0.0


func _init(director: BurialDirector) -> void:
	_dir = director


func candidates() -> Array[BurialRules.Candidate]:
	var village: VillageDirector = VillageDirector.current()
	var out: Array[BurialRules.Candidate] = []
	if village == null:
		return out
	for id: StringName in village.people():
		var c: BurialRules.Candidate = BurialRules.Candidate.new()
		c.id = id
		c.male = village.looks.sex_of(id) == "m"
		c.grown = village.is_grown(id)
		c.named = String(id).begins_with("npc_")
		c.mother = village.has_infant(id)
		c.watch = village.is_watch(id)
		c.house = village.house_of(id)
		var home: PlaceDef = village.home_of(id)
		c.walk_m = home.position.distance_to(_dir.world(BurialRules.common_site().at)) if home != null else 0.0
		out.append(c)
	return out


## The households of those who died the day before.
func dead_houses() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in Game.state.valley.dead_npcs:
		if Game.state.valley.dead_npcs[id] == Clock.day() - 1 and Content.has_def(id):
			var def: ActorDef = Content.actor(id)
			if def.schedule_id != &"" and Content.has_def(def.schedule_id):
				out.append(ScheduleRules.home_place(Content.schedule(def.schedule_id)))
	return out


## Who digs this morning: two of the list, fewer where there are fewer.
func pick() -> Array[StringName]:
	var order: Array[StringName] = BurialRules.choose_diggers(candidates(), dead_houses(), Game.state.valley.world_seed, Clock.day())
	return order.slice(0, 2)


## Sends for the diggers, and for a replacement once, when one has been lost.
func muster(arrived: bool, within_s: float) -> void:
	var village: VillageDirector = VillageDirector.current()
	if village == null or off:
		return
	if diggers.is_empty() and used.is_empty():
		for id: StringName in pick():
			_add(id)
	for i: int in range(diggers.size() - 1, -1, -1):
		var d: Digger = diggers[i]
		if village.people().has(d.id):
			continue
		_drop(i)                                       # dead
		_replace()
	for d: Digger in diggers:
		d.late = d.late or (arrived and not d.held)
		if not d.held and not village.is_summoned(d.id):
			var at: Vector2 = _wait_spot(diggers.find(d))
			var to: Vector3 = _dir.world(at)
			if village.summon(d.id, to, _dir.facing(at, _dir.grave()), d.late, within_s):
				d.at = at
				d.late = false


func _add(id: StringName) -> void:
	var d: Digger = Digger.new()
	d.id = id
	diggers.append(d)
	used.append(id)


func _replace() -> void:
	if replaced:
		off = diggers.is_empty()
		return
	replaced = true
	var order: Array[StringName] = BurialRules.choose_diggers(candidates(), dead_houses(), Game.state.valley.world_seed, Clock.day())
	for id: StringName in order:
		if not used.has(id):
			_add(id)
			return
	off = diggers.is_empty()


## Struck or driven off: they let go of everything and run; one of them is replaced once.
func flee() -> void:
	for i: int in range(diggers.size() - 1, -1, -1):
		var body: CombatActor = diggers[i].body
		var was_held: bool = diggers[i].held
		_drop(i)
		if was_held and body != null and is_instance_valid(body) and body.body != CombatActor.Body.DEAD:
			BurialDirector.scare(body)
	_end_carry(true)
	_replace()


## Everybody back to their day, for now: the morning's two are sent for again when it goes on (after an ambush, or when the
## player comes near).
func dismiss() -> void:
	for d: Digger in diggers:
		_let_off(d)
	_end_carry(true)


func _let_off(d: Digger) -> void:
	var village: VillageDirector = VillageDirector.current()
	_take_spade(d)
	if village != null:
		village.release(d.id)
		village.dismiss(d.id)
	d.held = false
	d.climbs_s = -1.0
	d.y = 0.0
	d.body = null
	d.clip = &""


func _drop(i: int) -> void:
	_let_off(diggers[i])
	diggers.remove_at(i)


func held_count() -> int:
	var n: int = 0
	for d: Digger in diggers:
		n += 1 if d.held else 0
	return n


func holds(a: CombatActor) -> bool:
	for d: Digger in diggers:
		if d.held and d.body == a:
			return true
	return false


func tick(delta: float) -> void:
	var village: VillageDirector = VillageDirector.current()
	if village == null:
		return
	_lean_clock_s += delta
	if _thrown_s >= 0.0:
		_thrown_s -= delta
		if _thrown_s < 0.0:
			_thrown_s = 0.0
			_land()
	for i: int in range(diggers.size() - 1, -1, -1):
		var d: Digger = diggers[i]
		if d.held:
			if d.body == null or not is_instance_valid(d.body) or d.body.body == CombatActor.Body.DEAD:
				_drop(i)
				_replace()
		elif village.has_come(d.id):
			var a: CombatActor = village.hold(d.id)
			if a != null:
				d.held = true
				d.body = a
				d.at = Vector2(_dir.to_local(a.global_position).x, _dir.to_local(a.global_position).z)
				_give_spade(d)
	_work(delta)


func _give_spade(d: Digger) -> void:
	if d.spade != null or not ResourceLoader.exists(SPADE):
		return
	d.spade = (load(SPADE) as PackedScene).instantiate() as Node3D
	d.body.add_child(d.spade)              # the spade finds his hands itself (SpadeHeld)


func _take_spade(d: Digger) -> void:
	if d.spade != null and is_instance_valid(d.spade):
		d.spade.get_parent().remove_child(d.spade)
		d.spade.queue_free()
	d.spade = null


func _wait_spot(index: int) -> Vector2:
	var s: BurialRules.Site = _dir.site_now()
	return s.to_yard(Vector2(-1.15 * s.heap, -0.55 if index == 0 else 0.55))


# --- the work -------------------------------------------------------------------------------------------------------

func _work(delta: float) -> void:
	var held: Array[Digger] = []
	for d: Digger in diggers:
		if d.held:
			held.append(d)
	if held.is_empty():
		return
	var hour: float = _dir.hour()
	var t: BurialTuning = BurialRules.tuning()
	var stage: BurialRules.Stage = BurialRules.stage(hour)
	if _carry_step > 0:                        # hands full: the set-down is finished whatever the hour says
		_carry(held, delta, _own_carry)
		return
	var f: BurialRules.Facts = _dir.facts
	var own: int = _dir.grave_index()
	# the grave comes first: dug (to the end, however late), the dead into it, filled
	if own >= 0 and not _dir.own_down and _dir.fill <= 0.0 and hour >= t.gather_end_hour:
		if _dir.depth < 1.0 and hour < t.mourners_leave_hour:
			_dig(held, delta, _dir.site_now(), _dir.depth, false)
			return
		if _dir.dead_to_carry(true) != null and _dir.depth > 0.0:
			_carry(held, delta, true)
			return
	if own >= 0 and hour >= t.mourners_leave_hour and _dir.fill < 1.0 and _dir.depth > 0.0:
		_fill(held, delta)
		return
	if own >= 0 and hour < t.mourners_leave_hour:
		if hour >= t.dig_start_hour and _dir.depth < minf(BurialRules.pit_depth(own, hour), 1.0):
			_dig(held, delta, _dir.site_now(), _dir.depth, false)
		else:
			_rest(held, delta)
		return
	var common_due: bool = f.extras > 0 and hour >= t.dig_start_hour and hour < t.end_hour
	if common_due and own < 0 and stage == BurialRules.Stage.DIG and f.common_existed:
		common_due = false
	if not common_due:
		_rest(held, delta)
	elif _dir.common_depth_now() < 1.0:
		_dig(held, delta, BurialRules.common_site(), _dir.common_depth_now(), true)
	elif _dir.common_wanted() > 0 and hour >= BurialRules.common_ready_hour(f):
		_carry(held, delta, false)
	else:
		_rest(held, delta)


## At the foot of the grave, leaning on the spade.
func _rest(held: Array[Digger], delta: float) -> void:
	for i: int in range(held.size()):
		var d: Digger = held[i]
		var s: BurialRules.Site = _dir.site_now()
		_give_spade(d)
		if _move(d, s.to_yard(REST_A if i == 0 else REST_B), 0.0, delta, &"walk"):
			_face(d, s.at, delta)
			_play(d, &"dig_lean" if _dir.hour() < BurialRules.tuning().gather_end_hour else &"idle")


func _dig(held: Array[Digger], delta: float, s: BurialRules.Site, depth: float, common: bool) -> void:
	var t: BurialTuning = BurialRules.tuning()
	var period: float = t.lean_every_s + t.lean_for_s
	for i: int in range(held.size()):
		var d: Digger = held[i]
		_give_spade(d)
		var inside: bool = i == 0 and depth >= t.one_in_pit_depth
		var leaning: bool = fmod(_lean_clock_s + float(i) * period * 0.5, period) > t.lean_every_s
		var clip: StringName = &"dig_in" if inside else (&"dig" if i == 0 else &"dig_r")
		var stand_for: StringName = clip
		if leaning and not inside and i == 0:
			stand_for = &"dig_lean"
		if not _take_stand(d, s, stand_for, common, _dir.floor_of(common) if inside else 0.0, delta):
			continue
		if leaning:
			_play(d, &"dig_lean")
			continue
		_play(d, clip)
		if _passed(d, clip, &"bite", true):
			Audio.play_at(&"cue_" + DIG_CUE, d.body.global_position)
		if _passed(d, clip, &"throw", false):
			if common:
				_dir.on_common_dug()
			else:
				_dir.on_dug()


func _fill(held: Array[Digger], delta: float) -> void:
	var s: BurialRules.Site = _dir.site_now()
	for i: int in range(held.size()):
		var d: Digger = held[i]
		_give_spade(d)
		var clip: StringName = &"fill_in" if i == 0 else &"fill_in_r"
		if not _take_stand(d, s, clip, false, 0.0, delta):
			continue
		_play(d, clip)
		if _passed(d, clip, &"throw", false):
			Audio.play_at(&"cue_" + EARTH_CUE, _dir.world(s.at))
			_dir.on_filled()


## Walks a digger to where the clip is played from and turns him as it needs; true once he is there.
func _take_stand(d: Digger, s: BurialRules.Site, logical: StringName, common: bool, floor_y: float, delta: float) -> bool:
	var v: Vector3 = _stand(logical, common)
	var at: Vector2 = Vector2(v.x, v.y)
	var a: float = deg_to_rad(v.z)
	if not _move(d, s.to_yard(at), floor_y, delta, &"walk", common):
		return false
	_face(d, s.to_yard(at + Vector2(-sin(a), -cos(a))), delta)
	return true


func _stand(logical: StringName, common: bool) -> Vector3:
	var clip: StringName = CLIPS[logical]
	if common:
		return COMMON_STANDS.get(clip, COMMON_STANDS[&"Dig"])
	return GravePit.STANDS.get(clip, GravePit.STANDS[&"Dig"])


## One dead between the two (BurialPair), or dragged along by one: to them, up, over, and into the earth.
func _carry(held: Array[Digger], delta: float, own: bool) -> void:
	var head: Digger = held[0]
	var feet: Digger = held[1] if held.size() > 1 else null
	if _carry_step == 0:
		var found: Node3D = _dir.dead_to_carry(own)
		if found == null:
			_rest(held, delta)
			return
		_own_carry = own
		var frame: Transform3D = _dir.frame_of(found)
		var there: bool = _go(head, BurialPair.place(&"Lift", BurialPair.End.HEAD, frame), delta)
		if feet != null:
			there = _go(feet, BurialPair.place(&"Lift", BurialPair.End.FEET, frame), delta) and there
		if there:
			_take_spade(head)
			if feet != null:
				_take_spade(feet)
			_dir.carried = found
			_mid = frame
			_carry_step = 1
			_carry_t = 0.0
			_play_pair(head, feet, &"lift")
			_take_between(head, feet, found)        # from here the pair's clips say where it is
		return
	var body: Node3D = _dir.carried
	if body == null or not is_instance_valid(body):
		_end_carry(false)
		return
	_carry_t += delta
	var goal: Transform3D = _dir.goal_frame(_own_carry)
	match _carry_step:
		1:
			if feet == null:
				_drag(head, body)
			if _carry_t >= _length_of(head, &"lift_head", LIFT_S):
				_carry_step = 2
				_play_pair(head, feet, &"carry")
		2:
			# the dead goes feet first: +Z of the frame is the way they walk
			var here: Vector2 = _flat(_dir.to_local(_mid.origin))
			var onto: Transform3D = BurialPair.arrive(&"Lower" if _own_carry else &"Swing", goal)     # beside the grave, or the swing's place
			var end: Vector2 = _flat(_dir.to_local(onto.origin))
			var way: PackedVector2Array = BurialRules.around(PackedVector2Array([here, end]), _dir.rects_to_avoid(false), 0.6)
			var next: Vector2 = here.move_toward(way[1], BurialPair.CARRY_MPS * delta)
			var step: Vector2 = way[1] - here
			var yaw: float = _mid.basis.get_euler().y
			if step.length() > 0.02:
				yaw = rotate_toward(yaw, atan2(step.x, step.y) + _dir.global_rotation.y, delta * 2.5)
			_mid = Transform3D(Basis(Vector3.UP, yaw), _dir.world(next))
			head.body.global_transform = BurialPair.place(&"Carry", BurialPair.End.HEAD, _mid)
			if feet != null:
				feet.body.global_transform = BurialPair.place(&"Carry", BurialPair.End.FEET, _mid)
			else:
				_drag(head, body)
			if next.distance_to(end) < 0.1:
				_carry_step = 3
				_carry_t = 0.0
				_from_at = [head.body.global_transform, feet.body.global_transform if feet != null else head.body.global_transform]
		3:
			var act: StringName = &"Lower" if _own_carry else &"Swing"
			var k: float = smoothstep(0.0, 1.0, _carry_t / BLEND_S)
			head.body.global_transform = _from_at[0].interpolate_with(BurialPair.place(act, BurialPair.End.HEAD, goal), k)
			if feet != null:
				feet.body.global_transform = _from_at[1].interpolate_with(BurialPair.place(act, BurialPair.End.FEET, goal), k)
			else:
				_drag(head, body)
			if _carry_t >= BLEND_S:
				_carry_step = 4
				_carry_t = 0.0
				_done_release = false
				_play_pair(head, feet, &"lower" if _own_carry else &"swing")
		4:
			var clip: StringName = &"lower_head" if _own_carry else &"swing_head"
			var long: float = _length_of(head, clip, LOWER_S if _own_carry else SWING_S)
			var mark: float = _marker_of(head, clip, &"down" if _own_carry else &"release", DOWN_S if _own_carry else RELEASE_S)
			if feet == null:
				_drag(head, body)
			if not _done_release and _carry_t >= mark:
				_done_release = true
				_let_go_of(body)
			if _carry_t >= long:
				_end_carry(false)


## Down it goes: into the grave, or swung into the common one.
func _let_go_of(body: Node3D) -> void:
	if _pair != null:
		_pair.let_go()
	Audio.play_at(&"cue_" + EARTH_CUE, _dir.world(_dir.grave() if _own_carry else BurialRules.common_site().at))
	if _own_carry:
		_dir.on_own_released()
		return
	var to: Transform3D = _dir.landing()
	var parent: Node3D = body.get_parent() as Node3D
	if body.has_method(&"throw"):
		var seconds: float = body.call(&"throw", parent.global_transform.affine_inverse() * to)
		_thrown_s = seconds
	else:
		_thrown_s = 0.01


func _end_carry(broken: bool) -> void:
	if _pair != null:
		_pair.let_go()
	if _thrown_s >= 0.0:                     # in the air: it lands whatever happens to the two
		_land()
	elif broken and _carry_step > 0 and not _done_release:
		_dir.put_back()
	_dir.carried = null
	_carry_step = 0
	_done_release = false


func _land() -> void:
	_thrown_s = -1.0
	var body: Node3D = _dir.carried
	_dir.on_common_released()
	if body != null and is_instance_valid(body):
		body.visible = false
	_dir.carried = null


func _take_between(head: Digger, feet: Digger, body: Node3D) -> void:
	if feet == null:
		_drag(head, body)
		return
	if _pair == null or not is_instance_valid(_pair):
		_pair = BurialPair.new()
		_dir.add_child(_pair)
	_pair.take(head.body, feet.body, body as WrappedDead)


## One alone drags it by the shoulders.
func _drag(d: Digger, body: Node3D) -> void:
	var back: Vector3 = d.body.global_transform.basis.z
	body.global_transform = Transform3D(Basis.looking_at(-back, Vector3.UP), d.body.global_position + back * 1.1 + Vector3.UP * 0.2)


func _play_pair(head: Digger, feet: Digger, act: StringName) -> void:
	head.clip = &""
	_play(head, StringName("%s_head" % act))
	if feet != null:
		feet.clip = &""
		_play(feet, StringName("%s_feet" % act))


## Walks a held body onto a world transform; true once it stands there.
func _go(d: Digger, to: Transform3D, delta: float) -> bool:
	var at: Vector2 = _flat(_dir.to_local(to.origin))
	if not _move(d, at, 0.0, delta, &"walk"):
		return false
	var yaw: float = to.basis.get_euler().y
	d.body.rotation.y = rotate_toward(d.body.rotation.y, yaw, delta * 6.0)
	return absf(angle_difference(d.body.rotation.y, yaw)) < 0.05


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _marker_of(d: Digger, logical: StringName, marker: StringName, otherwise: float) -> float:
	var animator: ActorAnimator = d.body.animator
	var at: float = -1.0 if animator == null else animator.marker_time(d.body.clip_of(logical), marker)
	return at if at >= 0.0 else otherwise


# --- moving and playing ---------------------------------------------------------------------------------------------

## Walks a held body toward `at` (churchyard), round the open graves; true once there. `floor_y` is how far below the ground
## they stand there (in the pit).
func _move(d: Digger, at: Vector2, floor_y: float, delta: float, gait: StringName, common: bool = false) -> bool:
	var a: CombatActor = d.body
	if floor_y < -0.05:
		d.in_common = common
	if d.climbs_s >= 0.0:
		_climb(d, delta)
		return false
	var here: Vector3 = _dir.to_local(a.global_position)
	var now: Vector2 = Vector2(here.x, here.z)
	var gap: float = now.distance_to(at)
	if gap <= BurialRules.tuning().work_reach_m * 0.3:
		d.y = move_toward(d.y, floor_y, delta * 1.5)
		a.global_position = _dir.world(at) + Vector3.UP * d.y
		a.velocity = Vector3.ZERO
		return true
	if d.y < -0.05 and floor_y >= -0.05:               # out of the pit first
		_start_climb(d, delta)
		return false
	var goal: Vector2 = at
	var way: PackedVector2Array = BurialRules.around(PackedVector2Array([now, at]), _dir.rects_to_avoid(floor_y < 0.0), 0.25)
	if way.size() > 2:
		goal = way[1]
	var next: Vector2 = now.move_toward(goal, BurialRules.tuning().work_walk_mps * delta)
	a.global_position = _dir.world(next)
	d.y = 0.0
	_face(d, goal, delta)
	_play(d, gait)
	return false


## To the pit's climbing place, then up and out by the clip's own way.
func _start_climb(d: Digger, delta: float) -> void:
	var s: BurialRules.Site = BurialRules.common_site() if d.in_common else _dir.site_now()
	var v: Vector3 = _stand(&"pit_climb", d.in_common)
	var here: Vector3 = _dir.to_local(d.body.global_position)
	var at: Vector2 = s.to_yard(Vector2(v.x, v.y))
	var now: Vector2 = Vector2(here.x, here.z)
	var floor_m: float = d.y
	if now.distance_to(at) > 0.05:
		var next: Vector2 = now.move_toward(at, BurialRules.tuning().work_walk_mps * delta)
		d.body.global_position = _dir.world(next) + Vector3.UP * floor_m
		_face(d, at, delta)
		_play(d, &"walk")
		return
	var a: float = deg_to_rad(v.z)
	var to: Vector2 = s.to_yard(Vector2(v.x, v.y) + Vector2(-sin(a), -cos(a)))
	d.body.rotation.y = _dir.facing(at, to)
	d.body.global_position = _dir.world(at) + Vector3.UP * floor_m
	d.stood = d.body.global_transform
	d.deep_m = -floor_m
	d.climbs_s = 0.0
	_play(d, &"pit_climb")


func _climb(d: Digger, delta: float) -> void:
	d.climbs_s += delta
	var long: float = _length_of(d, &"pit_climb", 1.5)
	var by: Transform3D = BurialTracks.moved(d.body.clip_of(&"pit_climb"), minf(d.climbs_s, long))
	var share: float = d.deep_m / CLIMBS_M
	if by == Transform3D.IDENTITY:                     # no clip to say how: straight up
		by.origin.y = CLIMBS_M * minf(d.climbs_s / long, 1.0)
	by.origin.y *= share
	d.body.global_transform = d.stood * by
	d.y = -d.deep_m + by.origin.y
	if d.climbs_s >= long:
		d.climbs_s = -1.0
		d.y = 0.0


func _face(d: Digger, at: Vector2, delta: float) -> void:
	var here: Vector3 = _dir.to_local(d.body.global_position)
	if at.distance_to(Vector2(here.x, here.z)) < 0.05:
		return
	d.body.rotation.y = rotate_toward(d.body.rotation.y, _dir.facing(Vector2(here.x, here.z), at), delta * 6.0)


func _play(d: Digger, logical: StringName) -> void:
	var a: CombatActor = d.body
	var use: StringName = logical
	if a.animator != null and not a.animator.has_clip(a.clip_of(logical)):
		use = STAND_INS.get(logical, logical)
	a.play(use)
	if d.clip != logical:
		d.clip = logical
		d.cycle = -1
		d.bite_cycle = -1
		d.timer_s = 0.0


## True once each time the playhead of the clip in hand passes `marker`; without the clip, on a timer.
func _passed(d: Digger, logical: StringName, marker: StringName, bite: bool) -> bool:
	var animator: ActorAnimator = d.body.animator
	var clip: StringName = d.body.clip_of(logical)
	var at: float = -1.0 if animator == null else animator.marker_time(clip, marker)
	if at < 0.0:
		var every: float = BurialRules.tuning().throw_every_s
		if not bite:
			d.timer_s += 1.0 / 60.0
		var shift: float = every * 0.6 if bite else 0.0
		var cycle: int = floori((d.timer_s + shift) / every)
		if bite:
			var fresh: bool = cycle > maxi(d.bite_cycle, 0)
			d.bite_cycle = maxi(d.bite_cycle, cycle)
			return fresh
		var fresh_t: bool = cycle > maxi(d.cycle, 0)
		d.cycle = maxi(d.cycle, cycle)
		return fresh_t
	var played: int = floori((animator.playhead() - at) / maxf(animator.length_of(clip), 0.1))
	var last: int = d.bite_cycle if bite else d.cycle
	if bite:
		d.bite_cycle = played
	else:
		d.cycle = played
	return played > last and played >= 0


func _length_of(d: Digger, logical: StringName, otherwise: float) -> float:
	var animator: ActorAnimator = d.body.animator
	var clip: StringName = d.body.clip_of(logical)
	return animator.length_of(clip) if animator != null and animator.has_clip(clip) else otherwise
