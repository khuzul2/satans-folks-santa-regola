class_name StateBlock
extends PlayerStateBase
## Guard up while BLOCK is held (game-design.md 8.2): costs nothing to hold, cuts a hit's severity by one and drains stamina
## (or the shield's guard) instead. A block pressed up to parry_window seconds before the impact parries it: the attacker is
## staggered and the next blow is a riposte. The resolving is CombatRules'; this state keeps the clock and the pose.

var age_s: float = 0.0


func can_enter() -> bool:
	return not player.combat.book_in_hands      # no guard with nothing to be seen: a held key brings it up once the hands are back


func enter(_from_id: int) -> void:
	age_s = 0.0
	player.set_sprinting(false)
	player.combat.set_guard(true)


func exit(_to_id: int) -> void:
	player.combat.set_guard(false)


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	age_s += delta
	if not cmd.is_held(InputActions.BLOCK):
		return PlayerFsm.Id.FREE
	var buffer: InputBuffer = player.input.buffer
	if buffer.has(InputActions.DODGE) and player.stamina.can_spend():
		buffer.consume(InputActions.DODGE)
		return PlayerFsm.Id.DODGE
	if buffer.has(InputActions.SHOVE) and player.stamina.can_spend():
		buffer.consume(InputActions.SHOVE)
		return PlayerFsm.Id.SHOVE
	if (buffer.has(InputActions.ATTACK) or player.attack_wanted) and player.combat.can_start():
		buffer.consume(InputActions.ATTACK)
		return PlayerFsm.Id.ATTACK       # from the guard: a riposte inside the window after a parry, else a light blow
	var t: PlayerTuning = player.tuning
	var wounds: int = Game.state.player.wound_points
	var wish: Vector3 = player.global_transform.basis * Vector3(cmd.move.x, 0.0, -cmd.move.y)
	wish.y = 0.0
	var speed: float = PlayerRules.target_speed(t, player.crouched, false, wounds, Soul.modifier(&"sprint_speed"))
	player.accelerate_to(wish * speed * player.combat.feel.block_move_factor, delta)
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.after_move(delta)
	return PlayerFsm.NO_CHANGE
