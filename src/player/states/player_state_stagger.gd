class_name StateStagger
extends PlayerStateBase
## Poise broken (game-design.md 8.2: at 0 the target staggers for 1.2 s): the weapon is lost from the hands for a moment, the
## view lurches, the body slows to a stop. A dodge is possible in the last part. Ire takes no stagger (PlayerWounds.react).

const DODGE_AFTER_FRAC: float = 0.45

var age_s: float = 0.0
var length_s: float = 0.0


func enter(_from_id: int) -> void:
	age_s = 0.0
	length_s = maxf(player.wounds.stagger_left, 0.2)
	player.set_sprinting(false)
	player.combat.cancel()
	player.combat.cancel_shove()
	player.combat.kick.impulse(Vector3(-4.0, 1.5, 3.5), 1.0)


func exit(_to_id: int) -> void:
	player.wounds.stagger_left = 0.0


func physics_update(delta: float, _cmd: PlayerCommand) -> int:
	age_s += delta
	player.wounds.stagger_left = maxf(length_s - age_s, 0.0)
	if age_s >= length_s:
		return PlayerFsm.Id.FREE
	var buffer: InputBuffer = player.input.buffer
	if age_s >= length_s * DODGE_AFTER_FRAC and buffer.has(InputActions.DODGE) and player.stamina.can_spend():
		buffer.consume(InputActions.DODGE)
		return PlayerFsm.Id.DODGE
	player.idle_motion(delta)
	return PlayerFsm.NO_CHANGE
