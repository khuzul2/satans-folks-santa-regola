class_name StateFree
extends PlayerStateBase
## Walk, sprint, crouch, jump and mantle (game-design.md 3).

var _mantle_t: float = -1.0
var _mantle_from: Vector3 = Vector3.ZERO
var _mantle_to: Vector3 = Vector3.ZERO


func is_mantling() -> bool:
	return _mantle_t >= 0.0


func enter(_from_id: int) -> void:
	_mantle_t = -1.0


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	var t: PlayerTuning = player.tuning
	if is_mantling():
		_update_mantle(delta)
		return PlayerFsm.NO_CHANGE

	var buffer: InputBuffer = player.input.buffer
	var wounds: int = Game.state.player.wound_points

	# Stance.
	player.set_crouched(cmd.is_held(InputActions.CROUCH))
	var wants_sprint: bool = cmd.is_held(InputActions.SPRINT) and cmd.move.y > 0.1 and not player.crouched
	var may_sprint: bool = not player.stamina.is_winded() and PlayerRules.can_sprint(t, wounds)
	player.set_sprinting(wants_sprint and may_sprint)

	# The bandage: hold the key (any wound, one bandage each; the hint says why when it cannot).
	# P2-G: a press made while the player was not free (a swing's recover, a stagger, a dodge) is kept for as long as the key stays
	# down (Player.bandage_wanted), so it is not lost on the frame it was made.
	if player.bandage_wanted and cmd.is_held(InputActions.BANDAGE):
		if player.wounds.can_bandage():
			if player.request_state(PlayerFsm.Id.BANDAGE):
				player.bandage_wanted = false
				return PlayerFsm.NO_CHANGE
		else:
			player.bandage_wanted = false
			player.wounds.refuse_bandage()

	# The journal (J) and the map in it (M): read in the world (M3-17).
	if cmd.is_pressed(InputActions.JOURNAL) or cmd.is_pressed(InputActions.MAP):
		var reader: JournalReader = JournalReader.current()
		if reader != null:
			reader.wanted_map = cmd.is_pressed(InputActions.MAP)
			if player.request_state(PlayerFsm.Id.READ):
				return PlayerFsm.NO_CHANGE

	# A drawn bow, crossbow or throwing knife takes the attack press and the held block (M2-06).
	if player.ranged.wants_aim(cmd, buffer) and player.request_state(PlayerFsm.Id.AIM):
		return PlayerFsm.NO_CHANGE

	# Attack: a buffered press starts the chain's next light move; so does one still held (Player.attack_wanted).
	if (buffer.has(InputActions.ATTACK) or player.attack_wanted) and player.combat.can_start() and player.request_state(PlayerFsm.Id.ATTACK):
		buffer.consume(InputActions.ATTACK)
		return PlayerFsm.NO_CHANGE

	# Block (held) and shove.
	if cmd.is_held(InputActions.BLOCK) and not player.guard_spent and player.request_state(PlayerFsm.Id.BLOCK):
		return PlayerFsm.NO_CHANGE
	if buffer.has(InputActions.SHOVE) and player.request_state(PlayerFsm.Id.SHOVE):
		buffer.consume(InputActions.SHOVE)
		return PlayerFsm.NO_CHANGE

	# Dodge.
	if buffer.has(InputActions.DODGE) and player.request_state(PlayerFsm.Id.DODGE):
		buffer.consume(InputActions.DODGE)
		return PlayerFsm.NO_CHANGE

	# Jump or mantle.
	if buffer.has(InputActions.JUMP_MANTLE) and not player.crouched:
		if _try_mantle():
			buffer.consume(InputActions.JUMP_MANTLE)
			return PlayerFsm.NO_CHANGE
		if player.can_jump():
			buffer.consume(InputActions.JUMP_MANTLE)
			player.jump()

	# Horizontal motion.
	var wish: Vector3 = player.global_transform.basis * Vector3(cmd.move.x, 0.0, -cmd.move.y)
	wish.y = 0.0
	var target: float = PlayerRules.target_speed(t, player.crouched, player.sprinting, wounds, Soul.modifier(&"sprint_speed"))
	player.accelerate_to(wish * target, delta)
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.after_move(delta)
	return PlayerFsm.NO_CHANGE


func _try_mantle() -> bool:
	var ledge: LedgeProbe.Result = LedgeProbe.find(player)
	if not ledge.found:
		return false
	_mantle_from = player.global_position
	_mantle_to = ledge.target
	_mantle_t = 0.0
	player.velocity = Vector3.ZERO
	player.set_sprinting(false)
	player.mantle_started.emit(ledge.height)
	return true


func _update_mantle(delta: float) -> void:
	var dur: float = player.tuning.mantle_duration
	_mantle_t += delta
	var k: float = clampf(_mantle_t / dur, 0.0, 1.0)
	var up_part: float = clampf(k / 0.6, 0.0, 1.0)
	var fwd_part: float = clampf((k - 0.6) / 0.4, 0.0, 1.0)
	var pos: Vector3 = _mantle_from
	pos.y = lerpf(_mantle_from.y, _mantle_to.y, up_part)
	pos.x = lerpf(_mantle_from.x, _mantle_to.x, fwd_part)
	pos.z = lerpf(_mantle_from.z, _mantle_to.z, fwd_part)
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.update_head(delta, 0.0)
	if k >= 1.0:
		_mantle_t = -1.0
		player.global_position = _mantle_to
