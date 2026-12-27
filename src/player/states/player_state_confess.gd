class_name StateConfess
extends PlayerStateBase
## In the confessional (studio/talk/plan.md step 6): the player looks round and waits, and the use key leaves. The box
## (Confessional) does the rest.


func enter(_from_id: int) -> void:
	player.set_sprinting(false)
	player.bandage_wanted = false
	player.attack_wanted = false


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	var box: Confessional = Confessional.holding()
	if box == null:
		return PlayerFsm.Id.FREE
	player.idle_motion(delta)
	if cmd.is_pressed(InputActions.INTERACT):
		box.ask_to_leave()
	return PlayerFsm.NO_CHANGE
