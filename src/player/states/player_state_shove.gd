class_name StateShove
extends PlayerStateBase
## Shove or kick (game-design.md 8.2): the off hand drives forward, 12 stamina. PlayerCombat owns the timeline and the
## blow; the state walks slowly while it runs.


func can_enter() -> bool:
	return player.stamina.can_spend() and not player.combat.book_in_hands


func enter(_from_id: int) -> void:
	player.set_sprinting(false)
	player.combat.begin_shove()


func exit(_to_id: int) -> void:
	player.combat.cancel_shove()


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	var t: PlayerTuning = player.tuning
	var wounds: int = Game.state.player.wound_points
	var wish: Vector3 = player.global_transform.basis * Vector3(cmd.move.x, 0.0, -cmd.move.y)
	wish.y = 0.0
	var speed: float = PlayerRules.target_speed(t, player.crouched, false, wounds, Soul.modifier(&"sprint_speed"))
	player.accelerate_to(wish * speed * player.combat.feel.block_move_factor, delta)
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.after_move(delta)
	if not player.combat.step_shove(delta):
		return PlayerFsm.Id.FREE
	return PlayerFsm.NO_CHANGE
