class_name StateDown
extends PlayerStateBase
## Knocked down, getting up, or dead. The eye drops to the ground (Player.view_drop), the view tilts, then after down_s the
## player rises over get_up_s and returns to FREE. A dead player (PlayerWounds.dead) never leaves this state: DeathFraming
## takes the view from there.

const DROP_M: float = 1.05
const ROLL_DEG: float = 14.0
const FALL_S: float = 0.18

var age_s: float = 0.0
var rolled: float = 1.0
var death: DeathFraming = null               # null while the player lives


func enter(_from_id: int) -> void:
	age_s = 0.0
	death = null
	rolled = 1.0 if Rng.stream(&"player_fall").randf() < 0.5 else -1.0
	player.set_sprinting(false)
	player.combat.cancel()
	player.combat.cancel_shove()
	player.wounds.cancel_bandage()
	player.combat.kick.impulse(Vector3(-6.0, 0.0, 4.0 * rolled), 1.0)


func exit(_to_id: int) -> void:
	death = null
	player.view_drop = 0.0
	player.view_roll = 0.0
	player.wounds.knock_down = false


func physics_update(delta: float, _cmd: PlayerCommand) -> int:
	age_s += delta
	var wt: WoundTuning = player.wounds.tuning
	var dead: bool = player.wounds.dead
	var fall: float = smoothstep(0.0, 1.0, clampf(age_s / FALL_S, 0.0, 1.0))
	var rise: float = 0.0
	if not dead and age_s > wt.down_s:
		rise = smoothstep(0.0, 1.0, clampf((age_s - wt.down_s) / maxf(wt.get_up_s, 0.05), 0.0, 1.0))
	var level: float = fall * (1.0 - rise)
	if dead:
		if death == null:
			death = DeathFraming.new(player)
			death.begin()
		death.update(delta, fall, DROP_M, rolled, ROLL_DEG)
	else:
		player.view_drop = -DROP_M * level
		player.view_roll = deg_to_rad(ROLL_DEG) * rolled * level
	player.accelerate_to(Vector3.ZERO, delta)
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.after_move(delta)
	if not dead and age_s >= wt.down_s + wt.get_up_s:
		return PlayerFsm.Id.FREE
	return PlayerFsm.NO_CHANGE
