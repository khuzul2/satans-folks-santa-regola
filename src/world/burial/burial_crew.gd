class_name BurialCrew
extends RefCounted
## The two who dig (studio/village/plan-graves.md), for BurialDirector: chosen from the village, called from home with spades,
## held by the grave and moved about the churchyard by hand: digging, lowering, filling, and the others into the common grave.
## Their work is what changes the graves while anybody looks (the director's `on_*`). All points are in the church's frame.

## Logical clips of the work, merged into every villager's archetype (VillageDirector). Where the library lacks one, a clip of
## the day's work stands in.
const CLIPS: Dictionary[StringName, StringName] = {
	&"mourn": &"Mourn", &"mourn_b": &"Mourn_B", &"mourn_c": &"Mourn_C",
	&"pit_down": &"Pit_Step_Down",                        # played only where the library has it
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
const AFTER_THROW_S: float = 0.6     # of Swing after the release, then they go for the next
const BLEND_S: float = 0.6           # from the end of the carry onto the place of the set-down
const DEEP_IN_M: float = 0.05        # lower than this below the ground a man is in the pit
const LIFT_OUT_S: float = 0.8        # pulled out in a hurry: up to the rim
const COMMON_REST: Array[Vector2] = [Vector2(-2.1, 2.3), Vector2(2.1, 2.3)]      # in the common grave's frame
## The places for the clips of the work at the common grave, in its own frame (x, z, yaw as GravePit.STANDS): at its two ends,
## along its length, so that the earth flies to the heap on -Z.
const COMMON_STANDS: Dictionary[StringName, Vector3] = {
	&"Dig": Vector3(-2.9, 0.0, -90.0), &"Dig_R": Vector3(2.9, 0.0, 90.0), &"Dig_Lean": Vector3(-2.95, 0.35, -90.0),
	&"Dig_In_Pit": Vector3(-1.3, 0.0, -90.0), &"Pit_Climb_Out": Vector3(-1.3, 0.0, 90.0),
	&"Pit_Step_Down": Vector3(-2.87, 0.0, -90.0),           # the pit's edge 0.62 m ahead: he comes down at -1.53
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
	var team: int = 0                        # 0: the grave of its own (and all, when there is no second pair); 1: the common grave
	var site: BurialRules.Site              # ...where it is (the morning may be taken down while he is still in it)
	var downs_s: float = -1.0                # stepping down into the pit
	var calm: bool = true                    # let go: climbs out, else is pulled out in a hurry...
	var scared: bool = false                 # ...and runs
	var out_s: float = 0.0
	var out_from: Vector3                    # churchyard x, z and below the ground
	var rim: Vector2 = Vector2.INF           # ...where to, once chosen


## What one pair (or one man alone) has in hand.
class Carry:
	var step: int = 0                        # 0 go to it, 1 lift, 2 walk, 3 onto the place, 4 set down
	var t: float = 0.0
	var own: bool = false
	var body: Node3D
	var bearers: Array[Digger] = []          # as it was taken up: who comes later does not step into it
	var mid: Transform3D                     # the pair's frame while carried
	var from_at: Array[Transform3D] = []     # where the two stood as the carry ended
	var released: bool = false
	var thrown_s: float = -1.0
	var pair: BurialPair


var diggers: Array[Digger] = []
var leaving: Array[Digger] = []              # let go down in the pit: getting out of it first
var replaced: bool = false                   # one replacement a morning
var used: Array[StringName] = []
var off: bool = false                        # nobody more comes: the rest is done unseen
var ran: Array[StringName] = []              # fled from the grave this morning: not asked again

var _dir: BurialDirector
var _carries: Array[Carry] = [Carry.new(), Carry.new()]
var _lean_clock_s: float = 0.0
var _carry_step: int:                        # the furthest along of the carries (captures, tests)
	get:
		return maxi(_carries[0].step, _carries[1].step)


func _init(director: BurialDirector) -> void:
	_dir = director


## A new morning. Those still climbing out go on doing it.
func reset() -> void:
	diggers.clear()
	used.clear()
	ran.clear()
	replaced = false
	off = false
	_carries = [Carry.new(), Carry.new()]


func carrying(body: Node3D) -> bool:
	return _carries[0].body == body or _carries[1].body == body


func busy() -> bool:
	return _carry_step > 0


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


## Who digs this morning: two of the list, four where the common grave needs a pair of its own, fewer where there are fewer.
func pick() -> Array[StringName]:
	var order: Array[StringName] = BurialRules.choose_diggers(candidates(), dead_houses(), Game.state.valley.world_seed, Clock.day())
	return order.slice(0, 4 if BurialRules.second_pair(_dir.facts) else 2)


## Sends for the diggers, and for a replacement once, when one has been lost.
func muster(arrived: bool, within_s: float) -> void:
	var village: VillageDirector = VillageDirector.current()
	if village == null or off:
		return
	if diggers.is_empty() and used.is_empty():
		var order: Array[StringName] = pick()
		for i: int in range(order.size()):
			_add(order[i], floori(float(i) * 0.5))
	for i: int in range(diggers.size() - 1, -1, -1):
		var d: Digger = diggers[i]
		if village.people().has(d.id):
			continue
		var team: int = d.team
		_drop(i)                                       # dead
		_replace(team)
	for d: Digger in diggers:
		if _is_leaving(d.id):
			continue
		d.late = d.late or (arrived and not d.held)
		if not d.held and not village.is_summoned(d.id):
			var at: Vector2 = _wait_spot(d)
			var to: Vector3 = _dir.world(at)
			if village.summon(d.id, to, _dir.facing(at, _dir.grave() if d.team == 0 else BurialRules.common_site().at), d.late, within_s):
				d.at = at
				d.late = false


func _add(id: StringName, team: int) -> void:
	var d: Digger = Digger.new()
	d.id = id
	d.team = team
	diggers.append(d)
	used.append(id)


func _replace(team: int) -> void:
	if replaced:
		off = diggers.is_empty()
		return
	replaced = true
	var order: Array[StringName] = BurialRules.choose_diggers(candidates(), dead_houses(), Game.state.valley.world_seed, Clock.day())
	var village: VillageDirector = VillageDirector.current()
	for id: StringName in order:
		if used.has(id) or ran.has(id):
			continue
		if _dir.is_mourner(id):
			continue                                   # called to the grave, or standing at it
		var body: CombatActor = village.body_of(id)
		if body != null and body.brain is VillagerBrain and (body.brain as VillagerBrain).provoked:
			continue                                   # still running from something
		_add(id, team)
		return
	off = diggers.is_empty()


## Struck or driven off: they let go of everything and run; one of them is replaced once.
func flee() -> void:
	var team: int = -1
	for i: int in range(diggers.size() - 1, -1, -1):
		var d: Digger = diggers[i]
		var was_held: bool = d.held
		if was_held:
			team = d.team
		ran.append(d.id)
		_drop(i, was_held, false)
	_end_carries(true)
	if team >= 0 or not replaced:
		_replace(maxi(team, 0))


## Everybody back to their day, for now: the morning's diggers are sent for again when it goes on (after an ambush, or when the
## player comes near). `calm`: there is time to climb out. `at_once`: no time at all (the director is going).
func dismiss(calm: bool = true, at_once: bool = false) -> void:
	for d: Digger in diggers:
		_let_off(d, false, calm)
	_end_carries(true)
	if at_once:
		for d: Digger in leaving:
			_place_out(d)
			_finish(d)
		leaving.clear()


## Those with nothing in their hands go, the others finish what they carry (the morning is over).
func end_of_work() -> void:
	for d: Digger in diggers:
		if d.held and not _bears(d):
			_let_off(d, false, true)


func _bears(d: Digger) -> bool:
	return (_carries[0].step > 0 and _carries[0].bearers.has(d)) or (_carries[1].step > 0 and _carries[1].bearers.has(d))


func _is_leaving(id: StringName) -> bool:
	for d: Digger in leaving:
		if d.id == id:
			return true
	return false


## Lets a digger go. One down in the pit is got out of it first: he has no floor under him there.
func _let_off(d: Digger, scared: bool = false, calm: bool = true) -> void:
	_take_spade(d)
	for out: Digger in leaving:                  # already on the way out: he is let go there, and not before
		if out.id == d.id:
			if scared:
				out.scared = true
				out.calm = false
			return
	var body: CombatActor = d.body
	if d.held and body != null and is_instance_valid(body) and not body.is_dead() and d.y < -DEEP_IN_M:
		var out: Digger = Digger.new()
		out.id = d.id
		out.held = true
		out.body = body
		out.y = d.y
		out.in_common = d.in_common
		out.site = d.site
		out.calm = calm
		out.scared = scared
		out.climbs_s = d.climbs_s
		out.stood = d.stood
		out.deep_m = d.deep_m
		var here: Vector3 = _dir.to_local(body.global_position)
		out.out_from = Vector3(here.x, d.y, here.z)
		if _dir.unseen(body.global_position, 1.0):
			_place_out(out)
			_finish(out)
		else:
			leaving.append(out)
	else:
		d.scared = scared
		_finish(d)
	d.held = false
	d.climbs_s = -1.0
	d.downs_s = -1.0
	d.y = 0.0
	d.rim = Vector2.INF
	d.body = null
	d.clip = &""


## Back into the village's hands.
func _finish(d: Digger) -> void:
	var village: VillageDirector = VillageDirector.current()
	if d.body != null and is_instance_valid(d.body) and not d.body.is_dead():     # the dead stay as they lie
		d.body.lies_in_hole = false
	if village != null:
		village.release(d.id)
		village.dismiss(d.id)
	if d.scared and d.body != null and is_instance_valid(d.body) and not d.body.is_dead():
		BurialDirector.scare(d.body)


## On the ground at the nearest free spot of the rim.
func _place_out(d: Digger) -> void:
	if d.body == null or not is_instance_valid(d.body):
		return
	d.body.global_position = _dir.world(_dir.rim_spot(_dir.to_local(d.body.global_position), d.site, d.in_common, d.body))
	d.y = 0.0


## Those who were let go down in the pit: out of it, then they are free.
func tick_leaving(delta: float) -> void:
	for i: int in range(leaving.size() - 1, -1, -1):
		var d: Digger = leaving[i]
		if d.body == null or not is_instance_valid(d.body) or d.body.is_dead():
			if d.body != null and is_instance_valid(d.body):
				_dir.lies_in(d.body, d.site, d.in_common)
			leaving.remove_at(i)
			continue
		if _dir.unseen(d.body.global_position, 1.0):
			_place_out(d)
		elif d.calm:
			if d.climbs_s >= 0.0 or d.y < -DEEP_IN_M:
				if d.climbs_s >= 0.0:
					_climb(d, delta)
				else:
					_start_climb(d, delta)
				continue
			var here: Vector3 = _dir.to_local(d.body.global_position)
			if d.rim == Vector2.INF:
				d.rim = _dir.rim_spot(here, d.site, d.in_common, d.body)
			if _dir.in_pit_block(here, d.site, d.in_common):
				var next: Vector2 = Vector2(here.x, here.z).move_toward(d.rim, BurialRules.tuning().work_walk_mps * delta)
				d.body.global_position = _dir.world(next)
				_play(d, &"walk")
				continue
		else:
			d.out_s += delta
			var k: float = minf(d.out_s / LIFT_OUT_S, 1.0)
			var from: Vector2 = Vector2(d.out_from.x, d.out_from.z)
			if d.rim == Vector2.INF:
				d.rim = _dir.rim_spot(Vector3(from.x, 0.0, from.y), d.site, d.in_common, d.body)
			var at: Vector2 = from.lerp(d.rim, smoothstep(0.35, 1.0, k))       # up first, then over the edge
			d.y = d.out_from.y * (1.0 - ease(minf(k * 2.0, 1.0), 0.5))
			d.body.global_position = _dir.world(at) + Vector3.UP * d.y
			if k < 1.0:
				continue
		_finish(d)
		leaving.remove_at(i)


func _drop(i: int, scared: bool = false, calm: bool = true) -> void:
	var d: Digger = diggers[i]
	if d.body != null and is_instance_valid(d.body) and d.body.is_dead() and d.y < -DEEP_IN_M:
		_dir.lies_in(d.body, d.site, d.in_common)
	_let_off(d, scared, calm)
	diggers.remove_at(i)


func held_count() -> int:
	var n: int = 0
	for d: Digger in diggers:
		n += 1 if d.held else 0
	return n


func holds(a: CombatActor) -> bool:
	for d: Digger in diggers + leaving:
		if d.held and d.body == a:
			return true
	return false


func tick(delta: float) -> void:
	var village: VillageDirector = VillageDirector.current()
	if village == null:
		return
	_lean_clock_s += delta
	for c: Carry in _carries:
		if c.thrown_s >= 0.0:
			c.thrown_s -= delta
			if c.thrown_s < 0.0:
				c.thrown_s = 0.0
				_land(c)
	for i: int in range(diggers.size() - 1, -1, -1):
		var d: Digger = diggers[i]
		if d.held:
			if d.body == null or not is_instance_valid(d.body) or d.body.body == CombatActor.Body.DEAD:
				var team: int = d.team
				_drop(i)
				_replace(team)
		elif not _is_leaving(d.id) and not _dir.over and village.has_come(d.id):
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


func _wait_spot(d: Digger) -> Vector2:
	var index: int = 0
	for other: Digger in diggers:
		if other == d:
			break
		index += 1 if other.team == d.team else 0
	if d.team == 1:
		return BurialRules.common_site().to_yard(COMMON_REST[mini(index, 1)])
	var s: BurialRules.Site = _dir.site_now()
	return s.to_yard(Vector2(-1.15 * s.heap, -0.55 if index == 0 else 0.55))


# --- the work -------------------------------------------------------------------------------------------------------

func _work(delta: float) -> void:
	var teams: Array[Array] = [[], []]
	for d: Digger in diggers:
		if d.held:
			teams[d.team].append(d)
	var second: bool = diggers.any(func(d: Digger) -> bool: return d.team == 1)
	for k: int in range(2):
		var c: Carry = _carries[k]
		var held: Array[Digger] = []
		held.assign(teams[k])
		if c.step > 0:                         # hands full: the set-down is finished whatever the hour says
			_carry(c, held, delta)
			for d: Digger in held:
				if not c.bearers.has(d) and c.step > 0 and not _dir.over:
					_rest_one(d, delta)        # came too late for this one
			continue
		if held.is_empty() or _dir.over:
			continue
		if k == 0:
			_work_grave(c, held, second, delta)
		else:
			_work_common(c, held, delta)


## The grave of its own comes first: dug (to the end, however late), the dead into it, filled. Then the common grave, unless it
## has a pair of its own.
func _work_grave(c: Carry, held: Array[Digger], second: bool, delta: float) -> void:
	var hour: float = _dir.hour()
	var t: BurialTuning = BurialRules.tuning()
	var f: BurialRules.Facts = _dir.facts
	var own: int = _dir.grave_index()
	if own >= 0 and _dir.fouled(false):
		_rest(held, delta)                     # one of their own lies in it
		return
	if own >= 0 and not _dir.own_down and _dir.fill <= 0.0 and hour >= t.gather_end_hour:
		if _dir.depth < 1.0 and hour < t.mourners_leave_hour:
			_dig(held, delta, _dir.site_now(), _dir.depth, false)
			return
		if _dir.depth > 0.0 and _dir.dead_to_carry(true) != null:
			_carry(c, held, delta, true)
			return
	if own >= 0 and hour >= t.mourners_leave_hour and _dir.fill < 1.0 and _dir.depth > 0.0:
		_fill(held, delta)
		return
	var dig_common: bool = not second and f.extras > 0 and _dir.common_depth_now() < 1.0 and hour >= t.dig_start_hour and not _dir.fouled(true)
	if own >= 0 and hour < t.mourners_leave_hour:
		if hour >= t.dig_start_hour and _dir.depth < minf(BurialRules.pit_depth(own, hour), 1.0):
			_dig(held, delta, _dir.site_now(), _dir.depth, false)
		elif dig_common and hour < t.mass_out_hour and _dir.depth >= 1.0:
			_dig(held, delta, BurialRules.common_site(), _dir.common_depth_now(), true)
		else:
			_rest(held, delta)
		return
	if second or f.extras <= 0 or hour < t.dig_start_hour or hour >= t.end_hour or _dir.fouled(true):
		_rest(held, delta)
	elif _dir.common_depth_now() < 1.0:
		_dig(held, delta, BurialRules.common_site(), _dir.common_depth_now(), true)
	elif _dir.common_wanted() > 0 and hour >= BurialRules.common_ready_hour(f):
		_carry(c, held, delta, false)
	else:
		_rest(held, delta)


func _work_common(c: Carry, held: Array[Digger], delta: float) -> void:
	var hour: float = _dir.hour()
	var t: BurialTuning = BurialRules.tuning()
	var f: BurialRules.Facts = _dir.facts
	if f.extras <= 0 or hour < t.dig_start_hour or hour >= t.end_hour or _dir.fouled(true):
		_rest(held, delta)
	elif _dir.common_depth_now() < 1.0:
		_dig(held, delta, BurialRules.common_site(), _dir.common_depth_now(), true)
	elif _dir.common_wanted() > 0 and hour >= BurialRules.common_ready_hour(f) - t.pair_lead_h:
		_carry(c, held, delta, false)
	else:
		_rest(held, delta)


## At the foot of the grave, leaning on the spade.
func _rest(held: Array[Digger], delta: float) -> void:
	for d: Digger in held:
		_rest_one(d, delta)


func _rest_one(d: Digger, delta: float) -> void:
	var common: bool = d.team == 1
	var s: BurialRules.Site = BurialRules.common_site() if common else _dir.site_now()
	var spot: Vector2 = _wait_spot(d) if common else s.to_yard(REST_A if _wait_index(d) == 0 else REST_B)
	_give_spade(d)
	if _move(d, spot, 0.0, delta, &"walk"):
		_face(d, s.at, delta)
		_play(d, &"dig_lean" if _dir.hour() < BurialRules.tuning().gather_end_hour else &"idle")


func _wait_index(d: Digger) -> int:
	var index: int = 0
	for other: Digger in diggers:
		if other == d:
			break
		index += 1 if other.team == d.team else 0
	return index


func _dig(held: Array[Digger], delta: float, s: BurialRules.Site, depth: float, common: bool) -> void:
	var t: BurialTuning = BurialRules.tuning()
	var period: float = t.lean_every_s + t.lean_for_s
	for i: int in range(held.size()):
		var d: Digger = held[i]
		_give_spade(d)
		var inside: bool = i == 0 and depth >= t.one_in_pit_depth and _may_go_down(d, _dir.floor_of(common))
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


## Down in it already, or it is shallow enough to step down into, or nobody sees him get there.
func _may_go_down(d: Digger, floor_y: float) -> bool:
	return d.y < -DEEP_IN_M or -floor_y <= BurialRules.tuning().step_down_most_m or d.downs_s >= 0.0 \
			or _dir.unseen(d.body.global_position, 1.0)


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
func _carry(c: Carry, held: Array[Digger], delta: float, own: bool = false) -> void:
	if c.step == 0:
		var head: Digger = held[0]
		var feet: Digger = held[1] if held.size() > 1 else null
		var found: Node3D = _dir.dead_to_carry(own)
		if found == null:
			_rest(held, delta)
			return
		c.own = own
		var frame: Transform3D = _dir.frame_of(found)
		var there: bool = _go(head, BurialPair.place(&"Lift", BurialPair.End.HEAD, frame), delta)
		if feet != null:
			there = _go(feet, BurialPair.place(&"Lift", BurialPair.End.FEET, frame), delta) and there
		if there:
			_take_spade(head)
			if feet != null:
				_take_spade(feet)
			c.body = found
			c.bearers = [head] as Array[Digger]
			if feet != null:
				c.bearers.append(feet)
			c.mid = frame
			c.step = 1
			c.t = 0.0
			c.released = false
			_play_pair(c, &"lift")
			_take_between(c)                        # from here the pair's clips say where it is
		return
	var body: Node3D = c.body
	var lost: bool = c.bearers.any(func(d: Digger) -> bool: return not diggers.has(d) or not d.held)
	if body == null or not is_instance_valid(body) or lost:
		_end_carry(c, lost)
		return
	var head: Digger = c.bearers[0]
	var feet: Digger = c.bearers[1] if c.bearers.size() > 1 else null
	c.t += delta
	var goal: Transform3D = _dir.goal_frame(c.own)
	match c.step:
		1:
			if feet == null:
				_drag(head, body)
			if c.t >= _length_of(head, &"lift_head", LIFT_S):
				c.step = 2
				_play_pair(c, &"carry")
		2:
			# the dead goes feet first: +Z of the frame is the way they walk
			var here: Vector2 = _flat(_dir.to_local(c.mid.origin))
			var onto: Transform3D = BurialPair.arrive(&"Lower" if c.own else &"Swing", goal)     # beside the grave, or the swing's place
			var end: Vector2 = _flat(_dir.to_local(onto.origin))
			var way: PackedVector2Array = BurialRules.around(PackedVector2Array([here, end]), _dir.rects_to_avoid(false), 0.6)
			var next: Vector2 = here.move_toward(way[1], BurialPair.CARRY_MPS * delta)
			var step: Vector2 = way[1] - here
			var yaw: float = c.mid.basis.get_euler().y
			if step.length() > 0.02:
				yaw = rotate_toward(yaw, atan2(step.x, step.y) + _dir.global_rotation.y, delta * 2.5)
			c.mid = Transform3D(Basis(Vector3.UP, yaw), _dir.world(next))
			head.body.global_transform = BurialPair.place(&"Carry", BurialPair.End.HEAD, c.mid)
			if feet != null:
				feet.body.global_transform = BurialPair.place(&"Carry", BurialPair.End.FEET, c.mid)
			else:
				_drag(head, body)
			if next.distance_to(end) < 0.1:
				c.step = 3
				c.t = 0.0
				c.from_at = [head.body.global_transform, feet.body.global_transform if feet != null else head.body.global_transform]
		3:
			var act: StringName = &"Lower" if c.own else &"Swing"
			var k: float = smoothstep(0.0, 1.0, c.t / BLEND_S)
			head.body.global_transform = c.from_at[0].interpolate_with(BurialPair.place(act, BurialPair.End.HEAD, goal), k)
			if feet != null:
				feet.body.global_transform = c.from_at[1].interpolate_with(BurialPair.place(act, BurialPair.End.FEET, goal), k)
			else:
				_drag(head, body)
			if c.t >= BLEND_S:
				c.step = 4
				c.t = 0.0
				_play_pair(c, &"lower" if c.own else &"swing")
		4:
			var clip: StringName = &"lower_head" if c.own else &"swing_head"
			var long: float = _length_of(head, clip, LOWER_S if c.own else SWING_S)
			var mark: float = _marker_of(head, clip, &"down" if c.own else &"release", DOWN_S if c.own else RELEASE_S)
			if not c.own:
				long = minf(long, mark + AFTER_THROW_S)       # no standing about after the throw: there are more
			if feet == null:
				_drag(head, body)
			if not c.released and c.t >= mark:
				c.released = true
				_let_go_of(c, body)
			if c.t >= long:
				_end_carry(c, false)


## Down it goes: into the grave, or swung into the common one.
func _let_go_of(c: Carry, body: Node3D) -> void:
	if c.pair != null:
		c.pair.let_go()
	Audio.play_at(&"cue_" + EARTH_CUE, _dir.world(_dir.grave() if c.own else BurialRules.common_site().at))
	if c.own:
		_dir.on_own_released()
		return
	var to: Transform3D = _dir.landing()
	var parent: Node3D = body.get_parent() as Node3D
	if body.has_method(&"throw"):
		var seconds: float = body.call(&"throw", parent.global_transform.affine_inverse() * to)
		c.thrown_s = seconds
	else:
		c.thrown_s = 0.01


func _end_carries(broken: bool) -> void:
	for c: Carry in _carries:
		_end_carry(c, broken)


func _end_carry(c: Carry, broken: bool) -> void:
	if c.pair != null:
		c.pair.let_go()
	if c.thrown_s >= 0.0:                    # in the air: it lands whatever happens to the two
		_land(c)
	elif broken and c.step > 0 and not c.released and c.body != null:
		_dir.put_back(c.body)
	c.body = null
	c.bearers = [] as Array[Digger]
	c.step = 0
	c.released = false


func _land(c: Carry) -> void:
	c.thrown_s = -1.0
	var body: Node3D = c.body
	_dir.on_common_released()
	if body != null and is_instance_valid(body):
		body.visible = false
	c.body = null


func _take_between(c: Carry) -> void:
	if c.bearers.size() < 2:
		_drag(c.bearers[0], c.body)
		return
	if c.pair == null or not is_instance_valid(c.pair):
		c.pair = BurialPair.new()
		_dir.add_child(c.pair)
	c.pair.take(c.bearers[0].body, c.bearers[1].body, c.body as WrappedDead)


## One alone drags it by the shoulders.
func _drag(d: Digger, body: Node3D) -> void:
	var back: Vector3 = d.body.global_transform.basis.z
	body.global_transform = Transform3D(Basis.looking_at(-back, Vector3.UP), d.body.global_position + back * 1.1 + Vector3.UP * 0.2)


func _play_pair(c: Carry, act: StringName) -> void:
	for i: int in range(c.bearers.size()):
		c.bearers[i].clip = &""
		_play(c.bearers[i], StringName("%s_%s" % [act, "head" if i == 0 else "feet"]))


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
	a.lies_in_hole = d.y < -DEEP_IN_M
	if floor_y < -DEEP_IN_M:
		d.in_common = common
		d.site = BurialRules.common_site() if common else _dir.site_now()
	if d.climbs_s >= 0.0:
		_climb(d, delta)
		return false
	if d.downs_s >= 0.0:
		_step_down(d, delta)
		return false
	var here: Vector3 = _dir.to_local(a.global_position)
	var now: Vector2 = Vector2(here.x, here.z)
	var gap: float = now.distance_to(at)
	if floor_y < -DEEP_IN_M and d.y > -DEEP_IN_M:
		if -floor_y > BurialRules.tuning().step_down_most_m and _dir.unseen(a.global_position, 1.0):
			d.y = floor_y                              # too deep to step: he is down when somebody looks
			a.global_position = _dir.world(at) + Vector3.UP * d.y
			return true
		if _start_step_down(d, floor_y, delta):
			return false
	if floor_y < -DEEP_IN_M and d.y < -DEEP_IN_M:       # along the floor
		d.y = move_toward(d.y, floor_y, delta * 1.5)
		var arrived: bool = gap <= BurialRules.tuning().work_reach_m * 0.3
		a.global_position = _dir.world(at if arrived else now.move_toward(at, BurialRules.tuning().work_walk_mps * delta)) + Vector3.UP * d.y
		a.velocity = Vector3.ZERO
		if not arrived:
			_face(d, at, delta)
			_play(d, &"walk")
		return arrived
	if gap <= BurialRules.tuning().work_reach_m * 0.3:
		d.y = move_toward(d.y, floor_y, delta * 1.5)
		a.global_position = _dir.world(at) + Vector3.UP * d.y
		a.velocity = Vector3.ZERO
		return true
	if d.y < -0.05 and floor_y >= -0.05:               # out of the pit first
		_start_climb(d, delta)
		return false
	_walk_on(d, now, at, floor_y < 0.0, delta, gait)
	d.y = 0.0
	return false


## A step on the ground from `now` toward `at`, round what stands in the way.
func _walk_on(d: Digger, now: Vector2, at: Vector2, into_pit: bool, delta: float, gait: StringName) -> void:
	var goal: Vector2 = at
	var way: PackedVector2Array = BurialRules.around(PackedVector2Array([now, at]), _dir.rects_to_avoid(into_pit), 0.25)
	if way.size() > 2:
		goal = way[1]
	d.body.global_position = _dir.world(now.move_toward(goal, BurialRules.tuning().work_walk_mps * delta))
	_face(d, goal, delta)
	_play(d, gait)


## From the rim down into the pit by the clip's own way, where the library has it: to where it must begin (the rim 0.62 m ahead
## of him, `Pit_Step_Down` in STANDS), then by its root motion (as Pit_Climb_Out, the other way). False: no clip, they glide down.
func _start_step_down(d: Digger, floor_y: float, delta: float) -> bool:
	var clip: StringName = d.body.clip_of(&"pit_down")
	if d.body.animator == null or not d.body.animator.has_clip(clip) or BurialTracks.moved(clip, INF) == Transform3D.IDENTITY:
		return false
	var v: Vector3 = _stand(&"pit_down", d.in_common)
	var turn: float = deg_to_rad(v.z)
	var from: Vector2 = d.site.to_yard(Vector2(v.x, v.y))
	var yaw: float = _dir.facing(from, d.site.to_yard(Vector2(v.x, v.y) + Vector2(-sin(turn), -cos(turn))))
	var here: Vector3 = _dir.to_local(d.body.global_position)
	if Vector2(here.x, here.z).distance_to(from) > 0.05:
		_walk_on(d, Vector2(here.x, here.z), from, false, delta, &"walk")
		return true
	d.stood = Transform3D(Basis(Vector3.UP, yaw), _dir.world(from))
	d.deep_m = -floor_y
	d.downs_s = 0.0
	d.body.global_transform = d.stood
	_play(d, &"pit_down")
	_tell_spade(d, d.deep_m)
	return true


func _step_down(d: Digger, delta: float) -> void:
	d.downs_s += delta
	if not _clip_done(d, &"pit_down", d.downs_s):
		return
	var clip: StringName = d.body.clip_of(&"pit_down")
	d.body.global_transform = d.stood * BurialTracks.moved(clip, INF, d.deep_m)
	d.downs_s = -1.0
	d.y = -d.deep_m
	_tell_spade(d, 0.0)


## The clip's own clock says when it has played out; `waited` s is only the way out where it does not run.
func _clip_done(d: Digger, logical: StringName, waited: float) -> bool:
	var long: float = _length_of(d, logical, 1.5)
	var clip: StringName = d.body.clip_of(logical)
	if d.body.animator != null and d.body.animator.current == clip:
		return BurialTracks.time_of(d.body.animator) >= long - 0.02 or waited > long + 0.5
	return waited >= long


func _tell_spade(d: Digger, deep_m: float) -> void:
	if d.spade != null and is_instance_valid(d.spade):
		d.spade.set(&"pit_m", deep_m)                # feet and blade meet the floor there is


## After the clips have moved on (BurialDirector._process): those stepping into a pit or climbing out are put where the pose that
## is on the skeleton now has got to. A timer of our own would run ahead of what is drawn, and the feet would slide.
func pose_steps() -> void:
	for d: Digger in diggers + leaving:
		if d.body == null or not is_instance_valid(d.body) or d.body.is_dead():
			continue
		if d.downs_s >= 0.0:
			_pose(d, &"pit_down", 0.0)
		elif d.climbs_s >= 0.0:
			_pose(d, &"pit_climb", -d.deep_m)


func _pose(d: Digger, logical: StringName, from_y: float) -> void:
	var animator: ActorAnimator = d.body.animator
	var clip: StringName = d.body.clip_of(logical)
	var long: float = _length_of(d, logical, 1.5)
	var waited: float = d.downs_s if d.downs_s >= 0.0 else d.climbs_s
	var t: float = minf(waited, long)
	if animator != null and animator.has_clip(clip):
		t = minf(BurialTracks.time_of(animator), long) if animator.current == clip else 0.0
	var by: Transform3D = BurialTracks.moved(clip, t, d.deep_m)
	if by == Transform3D.IDENTITY and logical == &"pit_climb":      # no clip to say how: straight up
		by.origin.y = d.deep_m * t / long
	d.body.global_transform = d.stood * by
	d.y = from_y + by.origin.y


## To the pit's climbing place, then up and out by the clip's own way.
func _start_climb(d: Digger, delta: float) -> void:
	var s: BurialRules.Site = d.site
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
	_tell_spade(d, d.deep_m)


func _climb(d: Digger, delta: float) -> void:
	d.climbs_s += delta
	if not _clip_done(d, &"pit_climb", d.climbs_s):
		return
	var clip: StringName = d.body.clip_of(&"pit_climb")
	var by: Transform3D = BurialTracks.moved(clip, INF, d.deep_m)
	if by == Transform3D.IDENTITY:
		by.origin.y = d.deep_m
	d.body.global_transform = d.stood * by
	d.climbs_s = -1.0
	d.y = 0.0
	_tell_spade(d, 0.0)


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
