class_name StateAim
extends PlayerStateBase
## Aiming a bow or crossbow, throwing a knife (game-design.md 8.2, 8.5). PlayerRanged owns the weapon's clock and the
## shot; this state walks slowly while it runs, and hands the player back to FREE (or DODGE) when it ends. A hit takes the
## player out through STAGGER, and leaving interrupts what was in progress.


func can_enter() -> bool:
	# Without a ranged weapon the state ends on its first tick (PlayerRanged.step); StateFree only asks when it wants aim.
	return player.ranged != null and not player.combat.book_in_hands and (player.ranged.kind == PlayerRanged.Kind.NONE or player.ranged.can_enter_aim())


func enter(_from_id: int) -> void:
	player.set_sprinting(false)
	player.ranged.begin(player.last_command)


func exit(_to_id: int) -> void:
	player.ranged.end()


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	var t: PlayerTuning = player.tuning
	var wounds: int = Game.state.player.wound_points
	player.set_crouched(cmd.is_held(InputActions.CROUCH))
	var wish: Vector3 = player.global_transform.basis * Vector3(cmd.move.x, 0.0, -cmd.move.y)
	wish.y = 0.0
	var speed: float = PlayerRules.target_speed(t, player.crouched, false, wounds, Soul.modifier(&"sprint_speed"))
	player.accelerate_to(wish * speed * player.ranged.move_factor(), delta)
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.after_move(delta)
	return player.ranged.step(delta, cmd, player.input.buffer)
