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


## LOOK-5: a mourner runs when one of them is struck or a fight starts.
func panic() -> void:
	if state != S.FLEE and state != S.COWER and state != S.DEAD:
		_flee()


func on_disarmed() -> void:
	if arch.flee_on_disarm:
		_flee()


func _check_morale() -> void:
	if arch.flee_health_frac <= 0.0 or fled or state == S.DEAD:
		return
	if actor.health <= actor.health_max * arch.flee_health_frac:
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


# --- the watchman's fencing: holds the sword's distance, raises the guard on its own, presses with a second cut ---

var _guard_roll_left_s: float = 0.0
var _proactive_guard: bool = false
var _combo_done: bool = false


func _ring_m() -> float:
	return arch.spacing_m if arch.spacing_m > 0.0 else arch.circle_radius


func _tick_circle(delta: float) -> void:
	if _try_guard(delta):
		return
	super._tick_circle(delta)


func _tick_approach(delta: float) -> void:
	if _try_guard(delta):
		return
	super._tick_approach(delta)


## Inside guard_range_m the guard goes up on its own now and then (against block_chance), before the player's swing lands;
## raised just before a blow it parries, held through a blow it blocks.
func _try_guard(delta: float) -> bool:
	if arch.guard_range_m <= 0.0 or actor.disarmed or _dist() > arch.guard_range_m:
		return false
	_guard_roll_left_s -= delta
	if _guard_roll_left_s > 0.0:
		return false
	_guard_roll_left_s = arch.guard_roll_s
	if _block_cool_s <= 0.0 and _rng.randf() < _block_chance():
		_proactive_guard = true
		_release_token()
		_enter(S.BLOCK)
		return true
	return false


func _tick_block(delta: float) -> void:
	if _proactive_guard:
		if state_time >= arch.guard_hold_s:
			_proactive_guard = false
			_enter(S.CIRCLE)
		return
	super._tick_block(delta)


func _enter(next: S) -> void:
	if next != S.BLOCK:
		_proactive_guard = false
	super._enter(next)


func _combo_chance() -> float:
	return arch.combo_chance + Difficulty.now().combo_add


func _after_recover() -> void:
	var t: Node3D = _target()
	var chance: float = _combo_chance()
	if t != null and not _combo_done and chance > 0.0 and attack != null and not actor.disarmed \
			and _dist() <= attack.max_range + 0.4 and _rng.randf() < chance:
		_combo_done = true
		cooldown_s = 0.0
		if _try_token():
			attack = _choose_attack(_dist())
			_enter(S.WINDUP)
			return
	_combo_done = false
	super._after_recover()
