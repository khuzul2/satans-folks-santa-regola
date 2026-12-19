class_name StateDodge
extends PlayerStateBase
## A quick step of dodge_distance metres over dodge_duration, immune for dodge_immunity_s.

var _t: float = 0.0
var _dir: Vector3 = Vector3.BACK


func can_enter() -> bool:
	return player.is_on_floor() and player.stamina.can_spend()


func enter(_from_id: int) -> void:
	_t = 0.0
	var move: Vector2 = player.last_command.move
	var local: Vector3 = Vector3(move.x, 0.0, -move.y)
	if local.length() < 0.1:
		local = Vector3.BACK   # no direction held: step back
	_dir = (player.global_transform.basis * local.normalized())
	_dir.y = 0.0
	_dir = _dir.normalized()
	player.spend_stamina(player.tuning.dodge_cost)
	Audio.play_cue(CombatCues.DODGE, player.global_position)
	player.invulnerable_left = player.tuning.dodge_immunity_s
	player.set_sprinting(false)


func physics_update(delta: float, _cmd: PlayerCommand) -> int:
	var t: PlayerTuning = player.tuning
	var t1: float = minf(_t + delta, t.dodge_duration)
	var d0: float = _distance_at(_t)
	var d1: float = _distance_at(t1)
	var v: Vector3 = _dir * ((d1 - d0) / delta)
	player.velocity.x = v.x
	player.velocity.z = v.z
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.update_head(delta, 0.0)
	_t = t1
	if _t >= t.dodge_duration:
		return PlayerFsm.Id.FREE
	return PlayerFsm.NO_CHANGE


## Distance covered at time t: fast first, slowing to a stop.
func _distance_at(t: float) -> float:
	var p: float = 1.0 - clampf(t / player.tuning.dodge_duration, 0.0, 1.0)
	return player.tuning.dodge_distance * (1.0 - p * p)
