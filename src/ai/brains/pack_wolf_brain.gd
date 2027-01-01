class_name PackWolfBrain
extends WolfBrain
## A wolf of a roaming pack (WolfPacks): a WolfBrain in every way it fights. Only what it does while calm (it walks to the
## place its pack gives it) and when the pack is sent away (it trots off and takes no notice) is added.

const ARRIVE_M: float = 1.0

var goal: Vector3 = Vector3.INF       # its place in the pack while calm; INF: it stands
var goal_speed: float = 1.6
var leaving: bool = false
var off_to: Vector3 = Vector3.INF
var holding: bool = false             # a rite holds the pack off: it goes to `goal` and takes no notice
var answer_s: float = 0.0             # struck (it or one of its pack): this long it knows where the player is, however far


## Breaks off and makes for `to`.
func leave(to: Vector3) -> void:
	off_to = to
	leaving = true
	answer_s = 0.0
	_release_token()
	if state != S.DEAD and state != S.DISABLED:
		_enter(S.IDLE)


## Lets go of him and goes where the pack says, until `holding` is taken back.
func hold() -> void:
	if not holding:
		holding = true
		answer_s = 0.0
		_release_token()
		if state != S.DEAD and state != S.DISABLED:
			_enter(S.IDLE)


func tick(delta: float) -> void:
	if holding and state != S.DEAD:
		actor.perception.suspicion = 0.0
		if state == S.DISABLED:
			return
		if state != S.IDLE:
			_enter(S.IDLE)
		_walk_to(goal, goal_speed, delta)
		return
	if not leaving or state == S.DEAD:
		if answer_s > 0.0 and state != S.DEAD:
			answer_s -= delta
			actor.aggro()            # anew each tick: what it knows fades, and far off it would stand again
		super.tick(delta)
		return
	actor.perception.suspicion = 0.0
	if state == S.DISABLED:
		return                       # the body decides: staggered or down
	if state != S.IDLE:
		_enter(S.IDLE)
	_walk_to(off_to, goal_speed, delta)


func _tick_idle(delta: float) -> void:
	super._tick_idle(delta)          # notices, and follows the blood trail
	if state != S.IDLE or goal == Vector3.INF or actor.perception.state() == Enums.Alert.INVESTIGATE:
		return
	var trail: BloodTrail = actor.get_tree().get_first_node_in_group(&"blood_trail") as BloodTrail
	if trail != null and trail.newest_near(actor.global_position, arch.trail_follow_m) != BloodTrail.NONE:
		return
	_walk_to(goal, goal_speed, delta)


func _walk_to(to: Vector3, speed: float, delta: float) -> void:
	if to != Vector3.INF and Vector2(to.x - actor.global_position.x, to.z - actor.global_position.z).length() > ARRIVE_M:
		actor.go_to(to, speed)
		if actor.horizontal_speed() > 0.4:
			actor.turn_toward(actor.global_position + Vector3(actor.velocity.x, 0.0, actor.velocity.z), delta, 0.8)
	actor.play_locomotion()
