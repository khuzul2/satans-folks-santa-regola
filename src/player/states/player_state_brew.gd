class_name StateBrew
extends PlayerStateBase
## At the bench (game-design.md 9.1). Stub until CR-2: leaves for FREE on the first frame.


func physics_update(delta: float, _cmd: PlayerCommand) -> int:
	player.idle_motion(delta)
	return PlayerFsm.Id.FREE
