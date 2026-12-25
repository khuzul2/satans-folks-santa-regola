class_name FodderBrain
extends Brain
## The fodder tier of the night ambushes (game-design.md 8.8; M2-18): a body that shambles, lurches now and then, bends its
## walk round to the player's flanks and back, and strikes with a slow, readable windup. It takes its melee token from the
## separate pool of 4 (AttackCoordinator.Kind.FODDER), so a horde never crowds out the 2 melee and 1 ranged of 8.6.
## No morale: it does not flee and does not block. Numbers: the ArchetypeDef (`Fodder` group), the pool: ambush_tuning.tres.

var _flank_sign: float = 1.0
var _flank_deg: float = 120.0
var _lurch_roll_left_s: float = 1.0
var _lurch_left_s: float = 0.0
var _hang_left_s: float = 0.0        # a manner's hanging back before the first rush


func setup(a: CombatActor) -> void:
	super.setup(a)
	_flank_sign = 1.0 if _rng.randf() < 0.5 else -1.0
	_flank_deg = lerpf(arch.flank_min_deg, arch.flank_max_deg, _rng.randf())
	_lurch_roll_left_s = arch.lurch_every_s * _rng.randf()
	if manner != null:
		if manner.flank_deg > 0.0:
			_flank_deg = manner.flank_deg
		_hang_left_s = manner.hang_s * Difficulty.now().manners_boldness


func tick(delta: float) -> void:
	if state == S.CIRCLE or state == S.APPROACH:
		_hang_left_s = maxf(_hang_left_s - delta, 0.0)
	super.tick(delta)


func _try_token() -> bool:
	return false if _hang_left_s > 0.0 else super._try_token()


func _token_kind() -> AttackCoordinator.Kind:
	return AttackCoordinator.Kind.FODDER


## Degrees off the player's facing at which this body wants to stand (signed: left or right).
func flank_angle_deg() -> float:
	return _flank_sign * _flank_deg


func is_lurching() -> bool:
	return _lurch_left_s > 0.0


func _speed() -> float:
	var base: float = arch.run_speed
	if arch.sprint_m > 0.0 and _dist() <= arch.sprint_m * (manner.sprint_mult if manner != null else 1.0):
		base = arch.sprint_speed
	return base * (arch.lurch_speed_mult if _lurch_left_s > 0.0 else 1.0)


func _update_lurch(delta: float) -> void:
	if _lurch_left_s > 0.0:
		_lurch_left_s -= delta
		return
	_lurch_roll_left_s -= delta
	if _lurch_roll_left_s <= 0.0:
		_lurch_roll_left_s = arch.lurch_every_s * (0.6 + _rng.randf() * 0.8)
		if _rng.randf() < arch.lurch_chance:
			_lurch_left_s = arch.lurch_s


func _tick_approach(delta: float) -> void:
	var t: Node3D = _target()
	if t == null:
		_enter(S.IDLE)
		return
	var d: float = _dist()
	if d > arch.lose_range and not actor.perception.is_alerted():
		_enter(S.IDLE)
		return
	_update_lurch(delta)
	actor.turn_toward(t.global_position, delta, 0.8)
	if has_token:
		if attack == null:
			attack = _choose_attack(d)
		if d <= actor.engage_range_m(attack) and actor.facing_error_deg(t.global_position) < 40.0 and _strike_slot_free():
			_enter(S.WINDUP)
			return
		actor.go_to(t.global_position, _speed())
		actor.play_locomotion()
		return
	if d <= arch.circle_radius + 2.5 and cooldown_s <= 0.0 and _try_token():
		attack = _choose_attack(d)
		return
	if d <= arch.circle_radius + 0.4:
		_enter(S.CIRCLE)
		return
	if d > arch.flank_close_m:
		actor.go_to(t.global_position, _speed())
	else:
		_bend(t, _speed(), 1.0)
	actor.play_locomotion()


## The windup follows the player slowly and lets go of him for the last part: a step to the side is enough to be missed.
func _tick_windup(delta: float) -> void:
	var t: Node3D = _target()
	if t != null and state_time < plan.windup * arch.windup_track_frac:
		actor.turn_toward(t.global_position, delta, arch.windup_track_rate)
	_drive_windup_clip(delta)
	if state_time >= plan.windup:
		_enter(S.ACTIVE)


## Waiting, it takes its place in the ring like everybody else; one that comes from behind keeps to its angle.
func _circle_move(delta: float, t: Node3D) -> void:
	_update_lurch(delta)
	super._circle_move(delta, t)


## One step of the curved walk: toward the player (`inward` 1) or holding the ring (`inward` 0), sliding round toward the
## wanted angle off the player's facing.
func _bend(t: Node3D, speed: float, inward: float) -> void:
	var rel: Vector3 = actor.global_position - t.global_position
	rel.y = 0.0
	var r: float = rel.length()
	if r < 0.3:
		return
	var fwd: Vector3 = -t.global_transform.basis.z
	var want: float = atan2(fwd.x, fwd.z) + deg_to_rad(flank_angle_deg())
	var diff: float = angle_difference(atan2(rel.x, rel.z), want)
	var tangent: Vector3 = Vector3(rel.z, 0.0, -rel.x) / r
	var radial: Vector3 = rel / r
	var weight: float = clampf(absf(diff) / deg_to_rad(50.0), 0.0, 1.0) * arch.flank_tangent_gain
	var hold: float = clampf((_ring_m() - r) * 1.2, -1.0, 1.0)
	var dir: Vector3 = tangent * signf(diff) * weight + (-radial * inward * (1.0 - 0.5 * weight) + radial * hold * (1.0 - inward))
	if dir.length() < 0.05:
		return
	actor.wish(actor.steer_clear(dir), speed)
