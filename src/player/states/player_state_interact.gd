class_name StateInteract
extends PlayerStateBase
## Stub: the real behaviour arrives with its system. Leaves for FREE on the first frame.


func physics_update(delta: float, _cmd: PlayerCommand) -> int:
	player.idle_motion(delta)
	return PlayerFsm.Id.FREE
