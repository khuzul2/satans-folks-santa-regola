class_name StateBandage
extends PlayerStateBase
## The emergency bandage (game-design.md 8.3): only when Grievous, one charge, once a night. Hold the bandage key for 10 s
## (x Soul bandage_time), walking at 1 m/s. Releasing the key cancels it; a blow loses the progress, not the charge.
## Done: wound points 6 (Major), the charge is spent. Progress goes out on Bus.bandage_progress every frame (0 on cancel).
## Entering without the right to bandage leaves again on the first frame (the transition table is still total).


func enter(_from_id: int) -> void:
	player.set_sprinting(false)
	player.wounds.begin_bandage()


func exit(_to_id: int) -> void:
	player.wounds.cancel_bandage()


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	var w: PlayerWounds = player.wounds
	if not w.bandaging or w.bandage_interrupted:
		player.idle_motion(delta)
		return PlayerFsm.Id.FREE
	if not cmd.is_held(InputActions.BANDAGE):
		w.cancel_bandage()
		player.idle_motion(delta)
		return PlayerFsm.Id.FREE
	var wish: Vector3 = player.global_transform.basis * Vector3(cmd.move.x, 0.0, -cmd.move.y)
	wish.y = 0.0
	wish = wish.limit_length(1.0) * w.rules.bandage_walk_speed
	player.accelerate_to(wish, delta)
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.after_move(delta)
	if w.advance_bandage(delta):
		return PlayerFsm.Id.FREE
	return PlayerFsm.NO_CHANGE
