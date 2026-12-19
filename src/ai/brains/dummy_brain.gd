class_name DummyBrain
extends Brain
## The combat dummy (M2-07): stands, turns to the player, never attacks, and raises its guard to some swings so that
## blocks, parries and guard breaks can be practised. Its health refills when it would die (ArchetypeDef.immortal).


func _tick_idle(delta: float) -> void:
	var t: Node3D = _target()
	if t != null and _dist() < 14.0:
		actor.turn_toward(t.global_position, delta, 0.5)
	actor.play(&"idle")


func _tick_block(_delta: float) -> void:
	if state_time >= arch.block_hold_s or (_swing_quiet_s > 0.3 and state_time > 0.3):
		_enter(S.IDLE)


func on_recovered() -> void:
	if state != S.DEAD:
		_enter(S.IDLE)


func _can_block_now() -> bool:
	return state == S.IDLE
