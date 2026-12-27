class_name VillageMood
extends RefCounted
## What one person of the village does about the player (M3-05; game-design.md 6, 7, 8.6). VillagerBrain.mood: `tick` is true while
## a reaction owns the body; when it ends the routine goes on (`resume_routine`). What to do is VillageRules'; this moves the body.
## Every reaction ends by itself. A fight is handed to the fencing of HumanoidBrain: the person's brain is put aside and
## VillageWatch ticks `tick_fight` until it is over.

const R = VillageRules.Reaction
const GESTURE_ORDER: StringName = &"gesture_order"
const GESTURE_SHOUT: StringName = &"gesture_shout"
## The clips the gestures need, added to the archetype of everybody of the village.
const CLIPS: Dictionary[StringName, StringName] = {GESTURE_ORDER: &"Idle_No", GESTURE_SHOUT: &"Idle_Rail_Call"}
const GESTURE_HIDE: StringName = &"cower"
const CUE_ORDER: StringName = &"shout_stop"
const CUE_CRY: StringName = &"villager_flee"

var actor: CombatActor
var watch: VillageWatch
var reaction: VillageRules.Reaction = VillageRules.Reaction.NONE
var is_watch: bool = false
var time_s: float = 0.0
var flags: int = 0                        # DetectionRules.G_* at the last look
var arrived_s: float = -1.0               # since it got where it was going
var gather_left_s: float = 0.0
var finding_left_s: float = 0.0
var lost_s: float = 0.0                   # holding back after a muster: since the player was last seen
var history: Array[int] = []              # reactions begun, for tests
var point: Vector3 = Vector3.ZERO

var _church: bool = false
var _start: Vector3 = Vector3.ZERO
var _quiet: Dictionary[int, float] = {}   # reaction -> seconds in which it is not begun again
var _gesture_s: float = 0.0
var _calm: Brain = null                   # the person's own brain, while they fight
var _unseen_s: float = 0.0
var _body_at: Vector3 = Vector3.ZERO     # the body this one found
var _guard_left_s: float = 0.0           # a watchman stands by it this long


func _init(who: CombatActor, by: VillageWatch) -> void:
	actor = who
	watch = by
	_start = who.global_position
	var def: ActorDef = Content.actor(who.actor_id) if Content.has_def(who.actor_id) else who.actor_def
	is_watch = def.combat_profile == VillageRules.WATCH_PROFILE or who.actor_def.id == VillageRules.WATCH_PROFILE \
			or who.archetype.id == &"arch_watchman"
	is_watch = is_watch and not who.is_child()
	_church = def.faction == Enums.Faction.CHURCH
	var p: Perception = who.perception
	p.suspicion = Game.npc(who.actor_id).suspicion
	p.heard_at = who.global_position + who.forward()      # nothing heard yet: not the world's origin
	p.quiet_noise_m = watch.tuning.quiet_noise_m
	p.light_source = LightProbeSampler.sample.bind(watch)
	p.guilt_source = _judge
	who.damaged.connect(_on_damaged)


func is_fighting() -> bool:
	return _calm != null


func busy() -> bool:
	return reaction == R.FLEE or reaction == R.FIGHT or reaction == R.CALL_WATCH or reaction == R.MUSTER or finding_left_s > 0.0


func _judge(target: Node3D) -> Vector3:
	var player: Player = target as Player
	if player == null:
		return Vector3(0.0, 1.0, watch.detection.sight_cone_deg)
	var light: float = DetectionRules.player_light(LightProbeSampler.sample(player.global_position, watch), player.carries_lit_light(), watch.detection)
	var d: float = actor.global_position.distance_to(player.global_position)
	flags = VillageGuilt.flags(player, d, light, _church, watch.detection, watch.tuning)
	var out: Vector3 = VillageGuilt.judge(flags, d, light, watch.detection)
	if is_fighting() or (reaction == R.MUSTER and watch.muster.knows_culprit):
		out.x = watch.detection.guilt_high
	return out


## Called by the person's brain each physics tick while they are not fighting.
func tick(delta: float) -> bool:
	_pass_time(delta)
	var p: Perception = actor.perception
	Game.npc(actor.actor_id).suspicion = p.suspicion
	var player: Node3D = actor.target()
	var sees: bool = p.sees_target and player != null
	if sees and p.suspicion >= watch.detection.suspicion_investigate and ChildRules.counts_as_witness(actor.actor_def):
		watch.noticed(flags)
	var cause: VillageRules.Cause = VillageRules.Cause.SIGHT if sees else VillageRules.Cause.NOISE
	var next: VillageRules.Reaction = VillageRules.decide(cause, p.suspicion, sees, is_watch, flags, Soul.status(), _after_dusk(), watch.detection)
	if next == R.LISTEN and p.heard_recently_s > 0.5:
		next = R.NONE
	var fear: VillageRules.Reaction = R.NONE
	if player != null and remembers() and (sees or _close_by(player)):
		fear = VillageRules.remembered(is_watch, _distance(player), Soul.status(), _after_dusk(), watch.tuning)
	if fear != R.NONE and fear >= next:
		p.alert_to(player.global_position)
		next = fear
	# whom a blade cannot touch (a child, a mother with the infant) cries out and runs from a swing: the blow that passes is answered
	var sheltered: bool = actor.is_child() or actor.infant_held
	if sheltered:
		if player != null and _swung_near(player) and (sees or _close_by(player)):
			p.alert_to(player.global_position)
			next = R.FLEE
		next = VillageRules.for_child(next) if actor.is_child() else VillageRules.for_carrying(next)
	if player != null and not is_watch and not sheltered:
		next = watch.in_a_crowd(self, next, _distance(player), fear)
	# who remembers a killing is not put off by having just minded something: only a graver thing keeps them
	if next != R.NONE and finding_left_s <= 0.0 and VillageRules.takes_over(reaction, next) and (next == fear or not _quiet.has(next)):
		begin(next)
	if reaction == R.NONE:
		return false
	if reaction == R.FIGHT:
		return true
	time_s += delta
	if actor.body != CombatActor.Body.LIVE:
		return true
	match reaction:
		R.AVOID:
			_tick_avoid(delta, player)
		R.LISTEN:
			_tick_listen(delta)
		R.STARE:
			_tick_stare(delta, player)
		R.FLEE:
			_tick_flee(delta)
		R.CALL_WATCH:
			_tick_call(delta)
		R.ORDER:
			_tick_order(delta, player)
		R.FOLLOW:
			_tick_follow(delta, player)
		R.MUSTER:
			watch.muster.step(self, delta, player)
	return true


func begin(next: VillageRules.Reaction) -> void:
	if actor.is_child():
		next = VillageRules.for_child(next)
	if actor.infant_held:
		next = VillageRules.for_carrying(next)
	if next == R.FIGHT and not watch.muster.may_fight(self):
		if reaction == R.MUSTER:
			return                               # every place in the fight is taken, this one waits
		next = R.MUSTER
	lost_s = 0.0
	reaction = next
	history.append(int(next))
	time_s = 0.0
	arrived_s = -1.0
	_guard_left_s = 0.0
	finding_left_s = 0.0
	_gesture_s = 0.0
	_pause(true)
	match next:
		R.FLEE:
			var parent: Vector3 = _parent_at()
			point = parent if parent != Vector3.INF else _away_from_killer(_refuge())
			watch.cry(actor.global_position + Vector3.UP * 1.4)
		R.CALL_WATCH:
			var w: CombatActor = watch.nearest_watch(actor)
			if w == null and not is_watch:
				reaction = R.FLEE
				point = _refuge()
			watch.cry(actor.global_position + Vector3.UP * 1.4)
		R.AVOID:
			if remembers():                      # who only steps back from a sight does it without a word
				watch.cry(actor.global_position + Vector3.UP * 1.4)
		R.ORDER:
			Audio.play_cue(CUE_ORDER, actor.global_position + Vector3.UP * 1.6)
		R.FIGHT:
			_start_fight()


## The routine goes on from where the schedule says by now.
func end(quiet_s: float = 0.0) -> void:
	if reaction != R.NONE and quiet_s > 0.0:
		for r: int in range(int(reaction) + 1):
			_quiet[r] = quiet_s
	reaction = R.NONE
	finding_left_s = 0.0
	gather_left_s = 0.0
	_guard_left_s = 0.0
	_pause(false)
	if actor.brain != null and actor.brain.has_method(&"resume_routine"):
		actor.brain.call(&"resume_routine")


## Saw a blow or a killing by the player's hand, or was told where the culprit is.
func saw_crime() -> void:
	if not actor.is_alive() or reaction == R.FIGHT:
		return
	actor.perception.alert_to(actor.target().global_position if actor.target() != null else actor.global_position)
	var next: VillageRules.Reaction = VillageRules.decide(VillageRules.Cause.KILLING, actor.perception.suspicion, true, is_watch, flags,
			Soul.status(), _after_dusk(), watch.detection)
	if VillageRules.takes_over(reaction, next):
		begin(next)


## A cry or a blow heard without seeing it.
func heard(at: Vector3) -> void:
	var p: Perception = actor.perception
	p.suspicion = DetectionRules.suspicion_after_noise(p.suspicion, watch.detection)
	p.heard_at = at
	p.heard_recently_s = 0.0


## The finder: hands up and a shout, then off for the watch, or away from it where no watchman is. A watchman shouts and stands by it.
func found(body_at: Vector3) -> void:
	if busy():
		return
	begin(R.CALL_WATCH)
	_body_at = body_at
	point = _away_from_body(body_at) if reaction == R.FLEE else body_at
	if reaction == R.FLEE and _parent_at() != Vector3.INF:
		point = _parent_at()
	if is_watch:
		_guard_left_s = watch.tuning.gather_s
		var other: CombatActor = watch.nearest_watch(actor)
		if other != null and watch.mood_of(other.actor_id) != null:
			watch.mood_of(other.actor_id).heard(body_at)
	finding_left_s = watch.tuning.find_shout_s


## Comes to stand by a found body for a while.
func gather(body_at: Vector3, seconds: float) -> void:
	if reaction > R.STARE or actor.is_child() or actor.infant_held:     # no child is called to stand by a body, nor an infant
		return
	begin(R.LISTEN)
	point = body_at
	gather_left_s = seconds


func _pass_time(delta: float) -> void:
	for r: int in _quiet.keys():
		_quiet[r] -= delta
		if _quiet[r] <= 0.0:
			_quiet.erase(r)


func _tick_listen(delta: float) -> void:
	if gather_left_s > 0.0:
		gather_left_s -= delta
		_walk_to(point, watch.tuning.gather_stop_m, actor.archetype.walk_speed, delta)
		if gather_left_s <= 0.0:
			end()
		return
	actor.turn_toward(actor.perception.heard_at, delta)
	actor.play(&"idle")
	if time_s >= watch.tuning.listen_s:
		end()


func _tick_stare(delta: float, player: Node3D) -> void:
	var t: VillageTuning = watch.tuning
	if player == null or _distance(player) > t.lose_m or time_s >= t.stare_max_s:
		end(t.stare_again_s)
		return
	if actor.perception.suspicion < watch.detection.suspicion_investigate * 0.5:
		end()
		return
	if actor.perception.sees_target:
		_walk_to(player.global_position, t.stare_stop_m, actor.archetype.walk_speed, delta)
	else:
		actor.turn_toward(actor.perception.last_known, delta)
		actor.play(&"idle")


## Saw the player kill (kept in NpcState.knows: it outlives the body and is saved).
func remembers() -> bool:
	return Game.npc(actor.actor_id).knows.has(VillageRules.SAW_KILLING)


## Where the parent a child runs to stands, out of doors; INF for a grown person or with none to run to (then: home).
func _parent_at() -> Vector3:
	if not actor.is_child():
		return Vector3.INF
	var id: StringName = VillageKin.nearest_parent(actor.actor_id, actor.global_position)
	if id == &"" or not Game.npc(id).alive:
		return Vector3.INF
	for other: VillageWatch.Person in watch.persons():
		if other.id == id:
			return Vector3.INF if other.indoors else other.position
	return Vector3.INF


## The player swings or shoves within a child's (or a carrying mother's) fear: violence, though it can meet nobody.
func _swung_near(player: Node3D) -> bool:
	var p: Player = player as Player
	return p != null and (p.combat.move != null or p.combat.shove_phase != PlayerCombat.Phase.NONE) and _distance(p) <= watch.tuning.fear_near_m


## Near enough to notice whichever way one faces, with a clear line (witness rules).
func _close_by(player: Node3D) -> bool:
	return _distance(player) <= watch.tuning.all_round_m and watch.witness.clear_line(actor.global_position + Vector3.UP * WitnessService.EYE_M,
			player.global_position + Vector3.UP * WitnessService.CHEST_M)


func _tick_avoid(delta: float, player: Node3D) -> void:
	var t: VillageTuning = watch.tuning
	# who has an infant keeps from the player where others would only look: as a stare it passes when the suspicion does
	if actor.infant_held and actor.perception.suspicion < watch.detection.suspicion_investigate * 0.5:
		end(t.stare_again_s)
		return
	if player == null or _distance(player) > t.fear_sight_m or (not actor.perception.sees_target and time_s >= t.stare_max_s):
		end()
		return
	if actor.perception.sees_target:
		time_s = 0.0
	if _distance(player) < t.fear_keep_m:
		var away: Vector3 = actor.global_position - player.global_position
		away.y = 0.0
		_walk_to(actor.global_position + away.normalized() * 3.0, t.arrive_m, actor.archetype.walk_speed, delta)
	else:
		actor.turn_toward(player.global_position, delta)
		actor.play(&"idle")


## Somebody who remembers does not run to a refuge that the killer stands by: straight away from them instead.
func _away_from_killer(refuge: Vector3) -> Vector3:
	var player: Node3D = actor.target()
	if player == null or not remembers() or refuge.distance_to(player.global_position) > watch.tuning.fear_near_m:
		return refuge
	var away: Vector3 = actor.global_position - player.global_position
	away.y = 0.0
	return actor.global_position + away.normalized() * watch.tuning.fear_keep_m


## Their refuge, if it lies well away from the body; else straight away from it.
func _away_from_body(body_at: Vector3) -> Vector3:
	var refuge: Vector3 = _refuge()
	var far: float = Vector2(refuge.x - body_at.x, refuge.z - body_at.z).length()
	var here: float = Vector2(actor.global_position.x - body_at.x, actor.global_position.z - body_at.z).length()
	if far > maxf(watch.tuning.fear_keep_m, here):
		return refuge
	var away: Vector3 = actor.global_position - body_at
	away.y = 0.0
	if away.length() < 0.1:
		away = -actor.forward()
	return actor.global_position + away.normalized() * watch.tuning.fear_keep_m


func _tick_flee(delta: float) -> void:
	var t: VillageTuning = watch.tuning
	if finding_left_s > 0.0:
		_shout(delta)
		return
	var parent: Vector3 = _parent_at()
	if parent != Vector3.INF:
		point = parent                            # they stay by the parent, wherever the parent goes
		if _walk_to(point, t.gather_stop_m, actor.archetype.run_speed, delta):
			arrived_s = maxf(arrived_s, 0.0) + delta
			actor.play(GESTURE_HIDE)
		if arrived_s >= t.hide_s or time_s >= t.flee_max_s + t.hide_s:
			end(t.stare_again_s)
		return
	if arrived_s < 0.0:
		if _walk_to(point, t.arrive_m, actor.archetype.run_speed, delta):
			arrived_s = 0.0
			watch.arrived_fleeing(self)
	else:
		arrived_s += delta
		actor.play(GESTURE_HIDE)
	# at their own door they go in (the director walks them through it) and stay there a while
	if (arrived_s >= 0.0 or time_s >= t.flee_max_s) and watch.hide_at_home(actor.actor_id):
		end(t.stare_again_s)
	elif arrived_s >= t.hide_s or (arrived_s < 0.0 and time_s >= t.flee_max_s):
		end(t.stare_again_s)


func _tick_call(delta: float) -> void:
	var t: VillageTuning = watch.tuning
	if finding_left_s > 0.0:
		_shout(delta)
		return
	if _guard_left_s > 0.0:
		_guard_left_s -= delta
		_walk_to(point, t.gather_stop_m, actor.archetype.walk_speed, delta)
		if _guard_left_s <= 0.0:
			end(t.stare_again_s)
		return
	var w: CombatActor = watch.nearest_watch(actor)
	if w == null or time_s >= t.flee_max_s:
		end(t.stare_again_s)
		return
	if _walk_to(w.global_position, t.order_stop_m, actor.archetype.run_speed, delta):
		watch.called(self, w)
		end(t.stare_again_s)


func _shout(delta: float) -> void:
	finding_left_s -= delta
	actor.turn_toward(_body_at, delta)
	actor.play(GESTURE_SHOUT)


func _tick_order(delta: float, player: Node3D) -> void:
	var t: VillageTuning = watch.tuning
	if player == null or _distance(player) > t.lose_m or time_s >= t.order_max_s:
		# what cannot be put right on the spot (blood, a mark) is given up for longer: else the order begins again at once, for ever
		var can_end: int = DetectionRules.G_DRAWN_WEAPON_NIGHT | DetectionRules.G_TRESPASSING
		end(t.order_again_s if (flags & can_end) != 0 else t.follow_again_s)
		return
	var guilty: bool = (flags & (DetectionRules.G_DRAWN_WEAPON_NIGHT | DetectionRules.G_TRESPASSING | DetectionRules.G_BLOODY \
			| DetectionRules.G_TRAIT_EXPOSED | DetectionRules.G_CURFEW_OUTDOORS | DetectionRules.G_HUNTED)) != 0
	var murderer: bool = remembers()
	if actor.perception.sees_target and not guilty and not murderer and time_s > 1.0:
		actor.perception.suspicion = 0.0                # put right: nothing is left to mind
		end()
		return
	if actor.perception.sees_target and VillageRules.resists(flags, time_s, _distance(player), t, murderer):
		begin(R.FIGHT)
		return
	if _walk_to(player.global_position, t.order_stop_m, actor.archetype.run_speed, delta):
		_gesture_s -= delta
		if _gesture_s <= 0.0:
			_gesture_s = t.gesture_every_s
		actor.play(GESTURE_ORDER)


func _tick_follow(delta: float, player: Node3D) -> void:
	var t: VillageTuning = watch.tuning
	if player == null or _distance(player) > t.lose_m or time_s >= t.follow_max_s or Soul.status() > -1:
		end(t.follow_again_s)
		return
	_walk_to(player.global_position, t.follow_stop_m, actor.archetype.walk_speed, delta)


## True once within `near` metres over the ground; faces it there.
func _walk_to(to: Vector3, near: float, speed: float, delta: float) -> bool:
	var d: Vector3 = to - actor.global_position
	d.y = 0.0
	if d.length() <= near:
		actor.turn_toward(to, delta)
		actor.play(&"idle")
		return true
	actor.go_to(to, speed)
	actor.turn_toward(actor.global_position + actor.velocity if actor.horizontal_speed() > 0.3 else to, delta)
	actor.play_locomotion()
	return false


## Their own door, else the watch, else where they were first met.
func _refuge() -> Vector3:
	var director: VillageDirector = VillageDirector.current()
	var own: PlaceDef = director.home_of(actor.actor_id) if director != null else null
	if own != null:
		return own.outside if own.indoors else own.position
	var def: ActorDef = Content.actor(actor.actor_id) if Content.has_def(actor.actor_id) else null
	if def != null and def.schedule_id != &"" and Content.has_def(def.schedule_id):
		var home: StringName = ScheduleRules.home_place(Content.get_def(def.schedule_id) as ScheduleDef)
		if home != &"" and Content.has_def(home):
			var place: PlaceDef = Content.get_def(home) as PlaceDef
			return place.outside if place.door_id != &"" else place.position
	var w: CombatActor = watch.nearest_watch(actor)
	return w.global_position if w != null else _start


func _start_fight() -> void:
	if _calm != null:
		return
	_calm = actor.brain
	_unseen_s = 0.0
	var fighter: HumanoidBrain = HumanoidBrain.new()
	fighter.setup(actor)
	actor.brain = fighter
	actor.add_to_group(GroupNames.HOSTILE)
	var player: Node3D = actor.target()
	if player != null:
		actor.perception.alert_to(player.global_position)


## Mustered and out of the fight again: the own brain back, and to where the others wait (VillageMuster).
func stand_down() -> void:
	if _calm == null:
		return
	_leave_fight()
	reaction = R.NONE
	begin(R.MUSTER)


## Walks to `to` for the muster; true once there. Else as `_walk_to`.
func walk_to(to: Vector3, near: float, speed: float, delta: float) -> bool:
	return _walk_to(to, near, speed, delta)


## VillageWatch calls this each physics tick while the person fights.
func tick_fight(delta: float) -> void:
	_pass_time(delta)
	Game.npc(actor.actor_id).suspicion = actor.perception.suspicion
	_unseen_s = 0.0 if actor.perception.sees_target else _unseen_s + delta
	var player: Node3D = actor.target()
	var over: bool = player == null or _distance(player) > watch.tuning.lose_m or _unseen_s >= watch.tuning.fight_max_s \
			or Game.state.player.wound_points >= 9
	if over and actor.body == CombatActor.Body.LIVE:
		stop_fight()


func stop_fight() -> void:
	if _calm == null:
		return
	_leave_fight()
	actor.perception.suspicion = 0.0
	end(watch.tuning.stare_again_s)


func _leave_fight() -> void:
	actor.brain.on_death()                       # gives the melee token back
	actor.brain = _calm
	_calm = null
	actor.blocking = false
	actor.remove_from_group(GroupNames.HOSTILE)


func _on_damaged(info: HitInfo, _result: HitResult) -> void:
	if info == null or info.attacker_id != &"player":
		return
	watch.violence(actor)
	if not actor.is_alive():
		return
	if reaction == R.FIGHT:
		watch.muster.struck(self)
		return
	actor.perception.alert_to(actor.target().global_position if actor.target() != null else actor.global_position)
	watch.muster.struck(self)                    # one who waits and is struck fights back: another gives up their place
	begin(VillageRules.decide(VillageRules.Cause.STRUCK, actor.perception.suspicion, true, is_watch, flags, Soul.status(), _after_dusk(),
			watch.detection))


func _pause(on: bool) -> void:
	if actor.brain != null and &"routine_paused" in actor.brain:
		actor.brain.set(&"routine_paused", on)


func _distance(n: Node3D) -> float:
	return actor.global_position.distance_to(n.global_position)


func _after_dusk() -> bool:
	return Clock.phase() == Enums.Phase.NIGHT or Clock.phase() == Enums.Phase.DUSK
