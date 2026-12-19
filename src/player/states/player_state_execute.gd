class_name StateExecute
extends PlayerStateBase
## The first-person execution of a staggered or downed enemy during Ire (PlayerExecution runs the sequence). Entering with
## no valid target leaves again on the first frame.


func enter(_from_id: int) -> void:
	if not player.execution.begin():
		player.execution.finish()


func exit(_to_id: int) -> void:
	player.execution.finish()


func physics_update(delta: float, _cmd: PlayerCommand) -> int:
	if player.execution.target == null:
		player.idle_motion(delta)
		return PlayerFsm.Id.FREE
	return player.execution.step(delta)
