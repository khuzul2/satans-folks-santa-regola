class_name VillagerBrain
extends HumanoidBrain
## A person of the village (M3-06, studio/village/plan.md): the day's routine while calm. The VillageDirector gives the order (where to
## walk, how fast, what to do there); this carries it out. Struck, the villager runs and the watchman fights as any HumanoidBrain.
## The seam for reactions (M3-05) is `mood`.

const ARRIVE_M: float = 0.2                 # a standing spot is reached
const BRAKES: float = 2.5                    # m/s allowed for every metre left
const CHILD_BRAKES: float = 7.0              # a small one runs up to the spot, it doesn't fall into a walk for the last two steps
const OFF_ROUTE_M: float = 2.5              # further from the way than this (after a flight, a shove): by the navigation mesh
const CALM_AFTER_S: float = 40.0            # struck: the routine comes back this long after, with the player this far off
const CALM_FAR_M: float = 18.0
const HOLD_M: float = 0.9                   # this near the standing spot neighbours no longer push: the spots are apart enough
const HEMMED_S: float = 1.0                 # no headway for this long while wanting to walk: somebody stands in the way...
const HEMMED_M: float = 0.3
const SQUEEZE_S: float = 2.0                # ...and this long one gets past them without being pushed back
const SQUEEZE_ALONE_M: float = 0.55         # ...unless another is this near in them and doing the same
const TOUCH_M: float = 0.05                 # this little beyond the distance kept from the player: up against them

var mood: RefCounted = null                 # M3-05: `tick(delta) -> bool`, true while a reaction owns the body; null = none
var routine_paused: bool = false            # set by whoever takes the body; `resume_routine` gives it back
var coming_out: bool = false                # called out of a house (P3-140): nothing takes the body until it is through the door
var talking: bool = false                   # in a conversation with the player (TalkService): stands or sits, and faces them
var heed_left_s: float = 0.0               # spoken to in passing (SmallTalk): stands this long and faces the player
var errand: FalloutErrand = null            # moves the body while the routine is paused (an Obsessed person who follows or waits)

# The order of the VillageDirector for this tick.
var goal: Vector3 = Vector3.INF             # INF = stand where you are
var goal_speed: float = 0.0
var face_yaw: float = 0.0
var passing: bool = false                   # the goal is a point on a way: walk on, do not stop short of it
var goal_was_met: bool = false              # it stood where the rule has it, a tick ago
var arrive_m: float = ARRIVE_M              # this near the goal is there (less where the spots lie close together: an errand's)
var direct: bool = false                    # through a door: straight there, however far (a house floor has no navigation mesh)
var acts: Array[StringName] = []            # logical clips of the activity, in turn
var act_stagger_s: float = 0.0              # so that two people never move in step

var provoked: bool = false
var _calm_s: float = 0.0
var _aim: Vector3 = Vector3.INF
var _best_m: float = 0.0
var _still_s: float = 0.0
var _squeeze_s: float = 0.0
var _act_i: int = 0
var _act_left_s: float = -1.0
var _act_key: StringName = &""


func resume_routine() -> void:
	routine_paused = false
	if provoked and state != S.DEAD:
		provoked = false
		fled = false
		_enter(S.IDLE)


func on_flinch(info: HitInfo, result: HitResult) -> void:
	if actor.is_child():
		_run_off()                               # never the fencing of HumanoidBrain
		return
	_provoke()
	super.on_flinch(info, result)
	if arch.flee_health_frac > 0.0:
		panic()                              # a villager does not stand and fight with bare hands


func on_blocked(info: HitInfo, result: HitResult) -> void:
	if actor.is_child():
		return
	_provoke()
	super.on_blocked(info, result)


## A death is answered only by who saw or heard it (the witness rules); of the player's, VillageWatch tells them itself.
func on_ally_died(ally: CombatActor) -> void:
	var witness: WitnessService = WitnessService.current()
	if actor.civil and witness != null:
		if mood != null and ally.last_info != null and ally.last_info.attacker_id == &"player":
			return
		if not witness.noticers(ally.global_position, Enums.WitnessKind.SIGHT, ally.actor_id).has(actor.actor_id) \
				and not witness.noticers(ally.global_position, Enums.WitnessKind.SOUND, ally.actor_id).has(actor.actor_id):
			return
	if actor.is_child() or actor.infant_held:
		_run_off()                               # home, not HumanoidBrain's flight straight away from the dead
		return
	super.on_ally_died(ally)
	if state == S.FLEE or (state == S.DISABLED and fled):
		_provoke()


func on_recovered() -> void:
	if provoked:
		super.on_recovered()
	elif state != S.DEAD:
		_enter(S.IDLE)


func tick(delta: float) -> void:
	if state == S.DEAD:
		return
	if mood != null and not coming_out and not talking and mood.call(&"tick", delta) == true:
		actor.holds_place = false
		heed_left_s = 0.0
		return
	if provoked:
		heed_left_s = 0.0
		actor.holds_place = false
		super.tick(delta)
		_calm_s += delta
		if _calm_s >= CALM_AFTER_S and _dist() > CALM_FAR_M and state != S.FLEE and state != S.DISABLED:
			resume_routine()
		return
	if actor.body != CombatActor.Body.LIVE:
		return
	state_time += delta
	if talking:
		_listen(delta)
		return
	if heed_left_s > 0.0:
		heed_left_s -= delta
		_listen(delta)
		return
	if routine_paused:
		if errand != null:
			errand.step(actor, delta)
		else:
			actor.play_locomotion()
		return
	_routine(delta)


func _listen(delta: float) -> void:
	actor.holds_place = true
	if actor.seated:
		actor.play(&"act_sit")
		return
	var player: Node3D = actor.target()
	if player != null:
		actor.turn_toward(player.global_position, delta)
	if actor.horizontal_speed() > 0.25:
		actor.play_locomotion()
	else:
		actor.play(&"idle")


## People standing round a place push a walker back from its middle, round and round: when one has come no nearer for a moment, one
## walks past them.
func _headway(delta: float) -> void:
	_squeeze_s = maxf(_squeeze_s - delta, 0.0)
	var at: Vector3 = actor.global_position
	var left_m: float = Vector2(goal.x - at.x, goal.z - at.z).length() if goal != Vector3.INF else 0.0
	if goal == Vector3.INF or left_m <= ARRIVE_M or _aim.distance_to(goal) > HEMMED_M or left_m < _best_m - HEMMED_M:
		_aim = goal
		_best_m = left_m
		_still_s = 0.0
		return
	_still_s += delta
	if _still_s >= HEMMED_S:
		_still_s = 0.0
		_squeeze_s = SQUEEZE_S


func squeeze() -> void:
	_squeeze_s = SQUEEZE_S


func squeezing() -> bool:
	return _squeeze_s > 0.0


## Two who walk the same way and are both held up would neither be pushed and walk on in one another: of those, only the first by
## name is not pushed.
func _gives_way() -> bool:
	for n: Node in actor.get_tree().get_nodes_in_group(&"combat_actor"):
		var other: CombatActor = n as CombatActor
		if other == actor or String(other.actor_id) > String(actor.actor_id) or not other.brain is VillagerBrain:
			continue
		if (other.brain as VillagerBrain).squeezing() and other.global_position.distance_to(actor.global_position) < SQUEEZE_ALONE_M:
			return true
	return false


## A child who is struck or sees one fall runs (VillageMood's flight).
func _run_off() -> void:
	if mood != null:
		mood.call(&"begin", VillageRules.Reaction.FLEE)


func _provoke() -> void:
	provoked = true
	_calm_s = 0.0


## The player stands on this one's spot, and they are up against each other: here is near enough. (Walking on, one would circle
## round the player for as long as they stand there.)
func _player_on_spot() -> bool:
	var player: Player = actor.target() as Player
	if player == null:
		return false
	var keep: float = actor.keep_distance_m(player.tuning.radius)
	var there: Vector3 = player.global_position
	return Vector2(goal.x - there.x, goal.z - there.z).length() < keep - arrive_m and actor.distance_to_target() < keep + TOUCH_M


func _routine(delta: float) -> void:
	_headway(delta)
	var at: Vector3 = actor.global_position
	var on_spot: bool = not passing and not direct and (goal == Vector3.INF or Vector2(goal.x - at.x, goal.z - at.z).length() < HOLD_M)
	actor.holds_place = on_spot or (_squeeze_s > 0.0 and not _gives_way())
	if goal != Vector3.INF:
		var to: Vector3 = goal - actor.global_position
		to.y = 0.0
		var d: float = to.length()
		if (d > arrive_m or (passing and d > 0.01)) and not (on_spot and _player_on_spot()):
			var speed: float = goal_speed if passing else minf(goal_speed, maxf(d * (CHILD_BRAKES if actor.is_child() else BRAKES), 0.4))
			if d > OFF_ROUTE_M and not direct:
				actor.go_to(goal, speed)
				actor.turn_toward(actor.global_position + actor.velocity, delta)
			else:
				actor.wish(to, speed)
				actor.turn_toward(goal, delta)
			actor.play_locomotion()
			return
	if absf(angle_difference(actor.rotation.y, face_yaw)) > 0.05:
		actor.rotation.y = rotate_toward(actor.rotation.y, face_yaw, deg_to_rad(arch.turn_rate_deg) * 0.5 * delta)
	if actor.horizontal_speed() > 0.25:
		actor.play_locomotion()
		return
	_activity(delta)


## The clips of the activity in turn; one that does not loop is followed by a moment's standing.
func _activity(delta: float) -> void:
	if acts.is_empty():
		actor.play(&"idle")
		return
	if acts[0] != _act_key:
		_act_key = acts[0]
		_act_i = 0
		_act_left_s = -1.0
		act_stagger_s = fmod(act_stagger_s, 3.0)
	if act_stagger_s > 0.0:
		act_stagger_s -= delta
		actor.play(&"idle")
		return
	_act_left_s -= delta
	var clip: StringName = actor.clip_of(acts[_act_i % acts.size()])
	if _act_left_s <= 0.0:
		_act_i += 1
		clip = actor.clip_of(acts[_act_i % acts.size()])
		var length: float = actor.animator.length_of(clip) if actor.animator != null and clip != &"" else 3.0
		var loops: bool = actor.animator != null and actor.animator.animation_of(clip) != null and actor.animator.animation_of(clip).loop_mode != Animation.LOOP_NONE
		_act_left_s = length * (3.0 if loops else 1.0)
		actor.play(acts[_act_i % acts.size()], 1.0, true)
		return
	actor.play(acts[_act_i % acts.size()])
