class_name StateDialogue
extends PlayerStateBase
## In a conversation (studio/talk/plan.md): a slow walk, and the commands go to TalkService. No sprint, jump or blow.


func enter(_from_id: int) -> void:
	player.set_sprinting(false)
	player.bandage_wanted = false
	player.attack_wanted = false


func exit(to_id: int) -> void:
	player.input.buffer.clear()
	var talks: TalkService = TalkService.current()
	if talks != null:
		talks.state_left(to_id)


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	var talks: TalkService = TalkService.current()
	if talks == null or talks.talk == null:
		player.idle_motion(delta)
		return PlayerFsm.Id.FREE
	var wish: Vector3 = player.global_transform.basis * Vector3(cmd.move.x, 0.0, -cmd.move.y)
	wish.y = 0.0
	var pace: float = 0.0 if talks.holds_player() or talks.in_box() else talks.tuning.walk_mps     # a service or the box holds the player
	player.accelerate_to(wish.limit_length(1.0) * pace, delta)
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.after_move(delta)
	talks.drive(cmd, delta)                  # last: it may end the talk, and with it this state
	return PlayerFsm.NO_CHANGE
