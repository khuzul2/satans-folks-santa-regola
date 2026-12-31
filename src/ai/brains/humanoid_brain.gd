class_name HumanoidBrain
extends Brain
## Villager and watchman (game-design.md 8.6). Both close in, circle without a token and strike with the telegraph of
## their weapon. The villager (flee_health_frac 0.5, flee_on_ally_death) breaks and runs, then cowers; the watchman holds
## the line, blocks more often and parries when the guard goes up just before a blow (CombatRules decides by block age).


# --- the Mob (MobController sets these) -------------------------------------------------------------------------

var hold_back_m: float = 0.0          # urges the others on from this far and takes no part, until the player is at hold_engage_m
var hold_engage_m: float = 2.5
var hold_bearing: float = 0.0         # where round the player it wants to stand: behind the others
var falter_left_s: float = 0.0        # its leader has fallen: it steps back and begins no blow
var rage_cooldown_mult: float = 1.0   # ...and then comes on angrier
var may_flee: Callable = Callable()   # () -> bool: false keeps a hurt or disarmed one in the fight


func falter(seconds: float) -> void:
	if fled or state == S.DEAD:
		return
	falter_left_s = seconds
	if _feint_next and state == S.WINDUP:
		_step_left_m = _blow_step()                 # the feint becomes a real blow: it must reach
	_feint_next = false                             # a blow under way is struck, not begun anew
	if not is_attacking() or state == S.FEINT:      # a blow broken off does not come after all
		_release_token()


func is_holding_back() -> bool:
	return hold_back_m > 0.0


func tick(delta: float) -> void:
	falter_left_s = maxf(falter_left_s - delta, 0.0)
	if hold_back_m > 0.0 and state != S.IDLE and _dist() <= hold_engage_m:
		hold_back_m = 0.0
	if manner != null and state != S.DEAD:
		_tick_manner(delta)
	super.tick(delta)


# --- manners ----------------------------------------------------------------------------------------------------

const PUNISH_FROM: Array[int] = [S.APPROACH, S.CIRCLE, S.BLOCK]
const SHY_GAP_S: float = 2.5
const SHY_BACK_S: float = 0.7
const LEAVE_MIN_S: float = 0.5          # the shortest step back of a body with leave_chance_add
const RETREAT_DRIFT: float = 0.8        # sideways for each metre back, toward the open side of the ring

var _eager: bool = true
var _eager_left_s: float = 0.0
var _player_recovering: bool = false
var _shy_left_s: float = 0.0
var _backing_s: float = 1.0


func _tick_manner(delta: float) -> void:
	_eager_left_s -= delta
	_shy_left_s -= delta
	if _eager_left_s <= 0.0:
		_eager_left_s = arch.token_retry_s
		_eager = manner.eagerness >= 1.0 or _rng.randf() < lerpf(1.0, manner.eagerness, Difficulty.now().manners_boldness)
	var p: Player = _target() as Player
	var recovering: bool = p != null and p.combat != null and p.combat.phase == PlayerCombat.Phase.RECOVER
	if recovering and not _player_recovering:
		_try_punish()
	_player_recovering = recovering
	if manner.waver and state == S.CIRCLE and _shy_left_s <= 0.0 and _dist() < manner.shy_m and _off_the_players_eye_deg() < manner.watched_deg:
		_shy_left_s = SHY_GAP_S
		_backing_s = SHY_BACK_S
		_enter(S.RETREAT)


## The player has just swung and is open: a duellist answers at once.
func _try_punish() -> void:
	if manner.punish_chance <= 0.0 or hold_back_m > 0.0 or falter_left_s > 0.0 or actor.disarmed or not PUNISH_FROM.has(int(state)):
		return
	var blow: AttackDef = _quickest_attack()
	if blow == null or _dist() > actor.engage_range_m(blow) + manner.punish_extra_m or not _bold(manner.punish_chance):
		return
	if not has_token:
		if not _coordinator.request(actor, _token_kind()):
			return
		has_token = true
	punishes += 1
	cooldown_s = 0.0
	attack = blow
	_rushing = _dist() > actor.engage_range_m(blow)      # too far to reach: it steps in as it raises the blow
	_enter(S.WINDUP)


func _quickest_attack() -> AttackDef:
	var best: AttackDef = null
	for a: AttackDef in arch.attacks:
		if a.kind == Enums.MoveKind.LIGHT and (best == null or a.windup_s < best.windup_s):
			best = a
	return best


## How far off the player's line of sight this body stands, in degrees.
func _off_the_players_eye_deg() -> float:
	var t: Node3D = _target()
	if t == null:
		return 180.0
	var to: Vector3 = actor.global_position - t.global_position
	to.y = 0.0
	var fwd: Vector3 = -t.global_transform.basis.z
	fwd.y = 0.0
	return rad_to_deg(fwd.angle_to(to))


func _try_token() -> bool:
	if hold_back_m > 0.0 or falter_left_s > 0.0:
		_coordinator.stop_waiting(actor)
		return false
	if manner != null and not _eager and not (manner.waver and _off_the_players_eye_deg() > manner.away_deg):
		_coordinator.stop_waiting(actor)
		return false
	return super._try_token()


func _cooldown_mult() -> float:
	return super._cooldown_mult() * rage_cooldown_mult


## Faltering or holding back: the walk of this tick is taken here.
func _stays_out(delta: float) -> bool:
	var t: Node3D = _target()
	if t == null:
		return false
	if falter_left_s > 0.0:
		var away: Vector3 = actor.global_position - t.global_position
		if _dist() < arch.circle_radius + 2.0:
			actor.wish(actor.steer_clear(away), arch.walk_speed)
		actor.turn_toward(t.global_position, delta)
		actor.play_locomotion()
		return true
	if hold_back_m > 0.0:
		var far: bool = _dist() > hold_back_m + 3.0
		_move_on_ring(delta, t, hold_bearing, hold_back_m, arch.run_speed if far else arch.circle_speed * 1.4)
		return true
	return false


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
	if arch.flee_on_disarm and _allowed_to_flee():
		_flee()


func _allowed_to_flee() -> bool:
	return not may_flee.is_valid() or may_flee.call() == true


func _check_morale() -> void:
	if arch.flee_health_frac <= 0.0 or fled or state == S.DEAD:
		return
	if actor.health <= actor.health_max * arch.flee_health_frac and _allowed_to_flee():
		_flee()


## Breaks and runs at once, whatever it was doing.
func flee_now() -> void:
	_release_token()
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
	if _try_guard(delta) or _stays_out(delta):
		return
	super._tick_circle(delta)


func _tick_approach(delta: float) -> void:
	if _try_guard(delta) or _stays_out(delta):
		return
	super._tick_approach(delta)


## Inside guard_range_m the guard goes up on its own now and then (against block_chance), before the player's swing lands;
## raised just before a blow it parries, held through a blow it blocks.
func _try_guard(delta: float) -> bool:
	# on its way round to a far place it does not stop to raise its guard (it still answers a swing)
	if arch.guard_range_m <= 0.0 or actor.disarmed or _dist() > arch.guard_range_m or (state == S.CIRCLE and _hurrying):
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
	return arch.combo_chance + Difficulty.now().combo_add + (manner.combo_add if manner != null else 0.0)


func _after_recover() -> void:
	var t: Node3D = _target()
	var extra: float = arch.leave_chance_add if arch.clips.has(&"guard") and hold_back_m <= 0.0 and falter_left_s <= 0.0 else 0.0
	if _bold((manner.leave_chance if manner != null else 0.0) + extra):
		_combo_done = false
		_backing_s = manner.step_back_s if manner != null else 0.0
		if extra > 0.0:
			_backing_s = maxf(_backing_s, LEAVE_MIN_S)
		_release_token()
		cooldown_s = (arch.attack_cooldown_s + _rng.randf() * arch.cooldown_jitter_s) * _cooldown_mult()
		_enter(S.RETREAT)
		return
	var chance: float = _combo_chance()
	if t != null and not _combo_done and chance > 0.0 and falter_left_s <= 0.0 and attack != null and not actor.disarmed \
			and _dist() <= attack.max_range + 0.4 and _rng.randf() < chance:
		_combo_done = true
		cooldown_s = 0.0
		if _try_token():
			attack = _choose_attack(_dist())
			_enter(S.WINDUP)
			return
	_combo_done = false
	super._after_recover()


## Back out of reach, the face to the player all the way.
func _tick_retreat(delta: float) -> void:
	var t: Node3D = _target()
	if t == null:
		_enter(S.IDLE)
		return
	var away: Vector3 = actor.global_position - t.global_position
	away.y = 0.0
	# back, and drifting round to where the ring is open
	var bearing: float = atan2(away.x, away.z)
	var round_to: float = clampf(angle_difference(bearing, _ring.open_bearing(actor, bearing)), -1.0, 1.0)
	var dir: Vector3 = away.normalized() + Vector3(away.z, 0.0, -away.x).normalized() * round_to * RETREAT_DRIFT
	actor.wish(actor.steer_clear(dir), actor.step_speed(&"walk_back", arch.run_speed * 0.8))
	actor.turn_toward(t.global_position, delta)
	actor.play_locomotion()
	if state_time >= _backing_s or _dist() > _ring_radius() + 1.0:
		_enter(S.CIRCLE)
