class_name HumanoidBrain
extends Brain
## Villager and watchman (game-design.md 8.6). Both close in, circle without a token and strike with the telegraph of
## their weapon. The villager (flee_health_frac 0.5, flee_on_ally_death) breaks and runs, then cowers; the watchman holds
## the line, blocks more often and parries when the guard goes up just before a blow (CombatRules decides by block age).


func on_flinch(_info: HitInfo, _result: HitResult) -> void:
	_check_morale()


func on_ally_died(ally: CombatActor) -> void:
	if arch.flee_on_ally_death and state != S.FLEE and state != S.COWER and state != S.DEAD:
		if actor.global_position.distance_to(ally.global_position) < 14.0:
			_flee()


func on_disarmed() -> void:
	if arch.flee_on_disarm:
		_flee()


func _check_morale() -> void:
	if arch.flee_health_frac <= 0.0 or fled or state == S.DEAD:
		return
	if actor.health <= actor.actor_def.health * arch.flee_health_frac:
		_flee()


func _flee() -> void:
	if state == S.DISABLED:
		_resume_state = S.FLEE
		fled = true
		return
	_enter(S.FLEE)


func on_recovered() -> void:
	if fled and state != S.DEAD:
		_enter(S.FLEE)
		return
	super.on_recovered()


func _tick_cower(_delta: float) -> void:
	if _dist() < 3.0:
		_enter(S.FLEE)
