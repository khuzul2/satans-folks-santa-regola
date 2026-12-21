class_name StateAttack
extends PlayerStateBase
## A melee move in progress (game-design.md 8.1, 8.2). The move itself is PlayerCombat's; this state walks slowly while it
## runs and hands the player back to FREE when it ends, or to DODGE or BLOCK when the recover is cancelled.


func enter(_from_id: int) -> void:
	player.set_sprinting(false)
	if player.combat.can_start():
		player.combat.begin(player.last_command)   # without a weapon (or breath) the state ends on its first tick


func exit(_to_id: int) -> void:
	player.combat.cancel()


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	var t: PlayerTuning = player.tuning
	var wounds: int = Game.state.player.wound_points
	var wish: Vector3 = player.global_transform.basis * Vector3(cmd.move.x, 0.0, -cmd.move.y)
	wish.y = 0.0
	var speed: float = PlayerRules.target_speed(t, player.crouched, false, wounds, Soul.modifier(&"sprint_speed"))
	player.accelerate_to(wish * speed * player.combat.move_factor(), delta)
	var lunge: float = player.combat.lunge_speed()
	if lunge > 0.0:                                   # P3-D: a stab or thrust carries the body forward
		var ahead: Vector3 = -player.global_transform.basis.z
		ahead.y = 0.0
		var run: Vector3 = ahead.normalized() * lunge
		player.velocity.x = run.x
		player.velocity.z = run.z
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.after_move(delta)
	if not player.combat.is_busy():
		return PlayerFsm.Id.FREE
	return player.combat.step(delta, cmd, player.input.buffer)
