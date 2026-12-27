class_name DeathFraming
extends RefCounted
## The player's death as a film shot (StateDown): the head sinks on to the ground, the view rolls and turns slowly to whoever
## struck the last blow, and holds. The hands open: the weapon sinks out of the view and a light burns on beside the head. It ends well before the end screen comes (RunCurtain, YardController). With Head bob off
## (the motion setting) the view neither rolls further nor turns. Numbers: StagingTuning.

const PROBE_BELOW_M: float = 0.6

var player: Player
var tuning: StagingTuning = load(StagingTuning.PATH) as StagingTuning
var dead_s: float = 0.0
var killer: CombatActor = null

var _from: Vector2                          # (yaw, pitch) at death
var _to: Vector2
var _turning: bool = false


func _init(p_player: Player) -> void:
	player = p_player


## The moment of death: who killed, if they are alive and near.
func begin() -> void:
	dead_s = 0.0
	killer = _find_killer()
	_turning = killer != null and Settings.head_bob_scale() > 0.0
	_from = Vector2(player.rotation.y, player.head.rotation.x)
	_to = _from
	player.off_hand.let_fall(tuning.death_light_at, tuning.death_light_speed)


## One physics frame. `fall` is StateDown's 0..1 of the drop, `drop_m` and `roll` its knock-down values (metres, radians with sign).
func update(delta: float, fall: float, drop_m: float, roll_side: float, knock_roll_deg: float) -> void:
	dead_s += delta
	if player.combat.rig != null:
		player.combat.rig.slump = StagingRules.ease_of(dead_s / maxf(tuning.death_hands_s, 0.01))
	var k: float = StagingRules.death_sink(dead_s, tuning)
	var base: float = player.eye_base_y()
	var lying: float = StagingRules.death_eye_height(player.global_position.y, _floor_y(base), tuning) - base
	player.view_drop = lerpf(maxf(-drop_m * fall, lying), lying, k)
	var roll_deg: float = lerpf(knock_roll_deg, tuning.death_roll_deg, k * Settings.head_bob_scale())
	player.view_roll = deg_to_rad(roll_deg) * roll_side * fall
	_turn()


func _turn() -> void:
	if not _turning:
		return
	var u: float = StagingRules.death_turn(dead_s, tuning)
	if is_instance_valid(killer) and killer.is_inside_tree() and dead_s <= tuning.death_sink_delay_s + tuning.death_turn_s:
		var eye: Vector3 = player.global_position + Vector3.UP * tuning.death_eye_m
		_to = StagingRules.death_look(_from.x, _from.y, eye, killer.chest(), tuning)
	player.set_look(lerpf(_from.x, _to.x, u), lerpf(_from.y, _to.y, u))


func _find_killer() -> CombatActor:
	var id: StringName = player.wounds.killer_id
	if id == &"":
		return null
	var best: CombatActor = null
	var best_m: float = tuning.death_killer_range_m
	for node: Node in player.get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = node as CombatActor
		if a == null or a.actor_id != id or not a.is_alive():
			continue
		var away: float = a.global_position.distance_to(player.global_position)
		if away <= best_m:
			best = a
			best_m = away
	return best


## The floor under the head (a short ray), or the feet's height over a drop.
func _floor_y(eye_y: float) -> float:
	var feet: Vector3 = player.global_position
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(feet + Vector3.UP * eye_y,
			feet + Vector3.DOWN * PROBE_BELOW_M, Layers.WORLD | Layers.DOOR)
	q.exclude = [player.get_rid()]
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return feet.y
	var at: Vector3 = hit["position"]
	return at.y
