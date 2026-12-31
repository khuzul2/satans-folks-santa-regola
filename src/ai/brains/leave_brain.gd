class_name LeaveBrain
extends Brain
## A body whose night ambush has dissolved (M3-27): it has broken off and walks away from the player, into the mist, until its
## director takes it away out of sight. It counts as routed (state FLEE), takes no token and answers nothing.

const PACE_OF_RUN: float = 0.55        # a hurried walk
const AHEAD_M: float = 10.0
const RETARGET_S: float = 1.5          # on a navigation mesh: the goal stands this long (every new one is a path search)

var _goal: Vector3
var _goal_left_s: float = 0.0


func setup(a: CombatActor) -> void:
	super.setup(a)
	fled = true
	state = S.FLEE


func on_disabled() -> void:
	_release_token()


func on_recovered() -> void:
	pass


func tick(delta: float) -> void:
	var t: Node3D = _target()
	if t == null or actor.body != CombatActor.Body.LIVE:
		return
	state_time += delta
	var away: Vector3 = actor.global_position - t.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else -t.global_transform.basis.z
	var speed: float = maxf(arch.walk_speed, arch.run_speed * PACE_OF_RUN)
	var heading: Vector3 = away
	var map: RID = actor.get_world_3d().navigation_map
	if actor.nav != null and NavigationServer3D.map_get_regions(map).size() > 0:
		_goal_left_s -= delta
		if _goal_left_s <= 0.0:
			_goal_left_s = RETARGET_S
			_goal = NavigationServer3D.map_get_closest_point(map, actor.global_position + away * AHEAD_M)
		actor.go_to(_goal, speed)
		var to: Vector3 = _goal - actor.global_position
		heading = Vector3(to.x, 0.0, to.z)
	else:
		heading = actor.clear_heading(away)
		if heading != Vector3.ZERO:
			actor.wish(heading, speed)
	if heading.length() > 0.5:
		actor.turn_toward(actor.global_position + heading, delta, 1.0)
	actor.play_locomotion()
