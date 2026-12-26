class_name Brain
extends RefCounted
## One hierarchical state machine per archetype (architecture.md 7), shared here; WolfBrain, HumanoidBrain and
## DummyBrain override only what differs. States: IDLE (stands, watches), ALERT (turns to the player), APPROACH (closes in;
## asks the AttackCoordinator for a token near the target), CIRCLE (no token: threatens at a distance), WINDUP (the
## telegraph: the clip's raise, slowed to the AttackDef's windup), ACTIVE (the hit window; one strike), RECOVER (open
## to a counter), BLOCK, RETREAT (back off after a bite), FEINT (a windup broken off: a step aside), FLEE, COWER, DISABLED (staggered or knocked down: the body
## decides how long), DEAD. A small score picks between attacking, circling and blocking.

enum S { IDLE, ALERT, APPROACH, CIRCLE, WINDUP, ACTIVE, RECOVER, BLOCK, RETREAT, FLEE, COWER, DISABLED, DEAD, FEINT }

## The timeline of one attack, from the clip's markers and the AttackDef (seconds, and the clip speed during the windup).
class Plan:
	var windup: float = 0.5
	var hit_s: float = 0.4                  # clip seconds of the hit window's start
	var apex_s: float = 0.28                # clip seconds of the top of the windup (WindupProfile)
	var profile: WindupProfile
	var active: float = 0.14
	var recover: float = 0.4


const ATTACK_STATES: Array[int] = [S.WINDUP, S.ACTIVE]
const MIN_RING_M: float = 1.6
const HURRY_FROM_RAD: float = 0.7             # a waiting body this far from its place moves to it in a burst...
const HURRY_MULT: float = 1.6                 # ...this much faster than it circles
const HURRY_STALL_S: float = 1.5              # a burst that gets no nearer for this long has its way shut...
const HURRY_GAIN_RAD: float = 0.1             # ...nearer meaning by this much...
const HURRY_RETRY_S: float = 5.0              # ...and it waits where it got to this long before it tries again
const CROSS_FRONT_RAD: float = 0.8            # and, passing before the player's eyes on the way, goes this much...
const CROSS_WIDE_M: float = 1.2               # ...farther out
const FEINT_AT: float = 0.75                 # a feint is broken off this far into the raise, before its top
const BLOW_WAIT_MAX_S: float = 0.45          # a windup held longer than this to keep the gap is not begun yet
const STEP_BRAKE_MPS2: float = 30.0          # the run into a step-in is braked this hard, then the step takes over
const STEP_FOLLOW_S: float = 0.08            # in the hit window what is left of a step is closed over about this

var actor: CombatActor
var arch: ArchetypeDef
var state: S = S.IDLE
var state_time: float = 0.0
var cooldown_s: float = 0.0
var circle_dir: float = 1.0
var attack: AttackDef
var plan: Plan = Plan.new()
var struck: bool = false
var has_token: bool = false
var block_budget: float = 3.0
var fled: bool = false
var swings_seen: int = 0
var history: Array[int] = []           # states entered, for tests and the duel bot (capped)
var manner: FightManner                # actor.manner; null: the archetype as it is
var feints: int = 0                    # for tests, as are the next two
var rushes: int = 0
var punishes: int = 0

var _coordinator: AttackCoordinator
var _rng: RandomNumberGenerator
var _circle_left_s: float = 0.0
var _token_retry_left_s: float = 0.0
var _alert_left_s: float = 0.0
var _block_in_s: float = -1.0
var _block_cool_s: float = 0.0
var _target_was_swinging: bool = false
var _swing_quiet_s: float = 0.0
var _resume_state: S = S.APPROACH
var _alert_cue_done: bool = false
var _ring: FightRing
var _side: float = 1.0                 # which way round it prefers
var _rushing: bool = false
var _hurrying: bool = false            # it is on its way round to a place far from where it is
var _hurry_best: float = INF           # the nearest this burst has come to its place (rad)
var _hurry_stall_s: float = 0.0
var _stuck_left_s: float = 0.0         # while this runs it waits at _stuck_at
var _stuck_at: float = 0.0
var _feint_next: bool = false          # this windup is a feint
var _feinted: bool = false             # the last one was: the next is meant
var _step_left_m: float = 0.0          # how much of step_in_m this blow may still cover (0: it does not step)


func setup(a: CombatActor) -> void:
	actor = a
	arch = a.archetype
	_coordinator = AttackCoordinator.of(a)
	_ring = FightRing.of(a)
	manner = a.manner
	_rng = Rng.stream(&"ai_brain")
	block_budget = arch.block_budget
	circle_dir = 1.0 if _rng.randf() < 0.5 else -1.0
	_circle_left_s = arch.circle_flip_s * (0.5 + _rng.randf())
	_side = circle_dir
	_enter(S.IDLE)


func state_name() -> String:
	return S.keys()[state]


func is_attacking() -> bool:
	return ATTACK_STATES.has(int(state))


# --- hooks the body calls ---------------------------------------------------------------------------------------

func on_blocked(info: HitInfo, _result: HitResult) -> void:
	block_budget -= 2.0 if info.kind == Enums.MoveKind.HEAVY else 1.0
	if block_budget <= 0.0 and arch.block_budget > 0.0:
		block_budget = arch.block_budget
		actor.apply_stagger(actor.rules.stagger_duration_s * 0.8)


func on_flinch(_info: HitInfo, _result: HitResult) -> void:
	pass


func on_disabled() -> void:
	_release_token()
	if state != S.DEAD:
		if state == S.FLEE or state == S.COWER:
			_resume_state = S.FLEE
		else:
			_resume_state = S.APPROACH
		_enter(S.DISABLED)


func on_recovered() -> void:
	if state == S.DEAD:
		return
	cooldown_s = maxf(cooldown_s, 0.4)
	_enter(_resume_state if _resume_state == S.FLEE else S.APPROACH)


func on_disarmed() -> void:
	pass


func on_death() -> void:
	_release_token()
	_enter(S.DEAD)


func on_ally_died(_ally: CombatActor) -> void:
	pass


## The body's wish for this frame as the brain lets it stand (the shades never step into a light). Default: as asked.
func filter_wish(wished: Vector3, _delta: float) -> Vector3:
	return wished


# --- the loop ---------------------------------------------------------------------------------------------------

func tick(delta: float) -> void:
	state_time += delta
	cooldown_s -= delta
	_block_cool_s -= delta
	_stuck_left_s -= delta
	block_budget = minf(block_budget + arch.block_budget_regen_per_s * delta, arch.block_budget)
	if state == S.DEAD:
		return
	_watch_swings(delta)
	if has_token and not _coordinator.request(actor, _token_kind()):
		has_token = false                                  # the lease lapsed and the slot went to somebody else
	if state != S.IDLE and state != S.FLEE and state != S.COWER and state != S.DISABLED:
		var player: Node3D = _target()
		if player != null and player.has_method(&"note_targeted"):
			player.call(&"note_targeted")                 # keeps the player's wounds and the Ire offer alive
	match state:
		S.IDLE:
			_tick_idle(delta)
		S.ALERT:
			_tick_alert(delta)
		S.APPROACH:
			_tick_approach(delta)
		S.CIRCLE:
			_tick_circle(delta)
		S.WINDUP:
			_tick_windup(delta)
		S.ACTIVE:
			_tick_active(delta)
		S.RECOVER:
			_tick_recover(delta)
		S.BLOCK:
			_tick_block(delta)
		S.RETREAT:
			_tick_retreat(delta)
		S.FEINT:
			_tick_feint(delta)
		S.FLEE:
			_tick_flee(delta)
		S.COWER:
			_tick_cower(delta)
		S.DISABLED:
			pass


func _enter(next: S) -> void:
	var previous: S = state
	state = next
	state_time = 0.0
	history.append(int(next))
	if next != S.CIRCLE:
		_hurry_best = INF
		_hurry_stall_s = 0.0
	if history.size() > 64:
		history.remove_at(0)
	match next:
		S.IDLE:
			actor.blocking = false
		S.ALERT:
			_alert_left_s = 0.35 + _rng.randf() * 0.35
			if not _alert_cue_done and arch.cue_alert != &"":
				_alert_cue_done = true
				Audio.play_cue(arch.cue_alert, actor.global_position + Vector3.UP)
		S.WINDUP:
			_begin_windup()
		S.ACTIVE:
			actor.play(attack.clip, plan.profile.strike_speed() if plan.profile != null else 1.0)      # no step in the blow's speed
		S.RECOVER:
			_rushing = false
			_release_token()
			cooldown_s = (arch.attack_cooldown_s + _rng.randf() * arch.cooldown_jitter_s) * _cooldown_mult() * (manner.cooldown_mult if manner != null else 1.0) / _aggression()
		S.BLOCK:
			actor.blocking = true
			actor.block_age_s = 0.0
			actor.play(&"block", 1.0, true)
		S.FLEE:
			_release_token()
			actor.blocking = false
			fled = true
			actor.reacted.emit(&"flee")
			if arch.cue_flee != &"":
				Audio.play_cue(arch.cue_flee, actor.global_position + Vector3.UP * 1.4)
		S.COWER:
			_release_token()
			actor.play(&"cower", 1.0, true)
		S.DISABLED, S.DEAD:
			actor.blocking = false
			_rushing = false
			_release_token()
	if previous == S.BLOCK and next != S.BLOCK:
		actor.blocking = false
		_block_cool_s = arch.block_cooldown_s


func _cooldown_mult() -> float:
	return Difficulty.now().cooldown_mult


func _aggression() -> float:
	var hurt: bool = Game.state.player.wound_points > 0
	return 1.0 + (arch.pack_aggression_on_blood if hurt and arch.perception_beast else 0.0)


# --- helpers ----------------------------------------------------------------------------------------------------

func _target() -> Node3D:
	return actor.target()


func _dist() -> float:
	return actor.distance_to_target()


## The pool this body's melee tokens come from: the 2 of 8.6, or the fodder pool of 8.8.
func _token_kind() -> AttackCoordinator.Kind:
	return AttackCoordinator.Kind.MELEE


func _release_token() -> void:
	if has_token:
		has_token = false
	_coordinator.release(actor)
	_coordinator.unbook_blow(actor)


func _try_token() -> bool:
	if cooldown_s > 0.0 or (actor.disarmed and arch.unarmed_attack == null):
		return false
	if _coordinator.request(actor, _token_kind()):
		has_token = true
		return true
	return false


func _choose_attack(distance: float) -> AttackDef:
	var pool: Array[AttackDef] = []
	# somebody of the village with nothing in hand does not strike with a weapon that is not there
	if (actor.disarmed or (actor.civil and actor.weapon_def == null)) and arch.unarmed_attack != null:
		pool.append(arch.unarmed_attack)
	else:
		pool.append_array(arch.attacks)
	var fits: Array[AttackDef] = []
	var total: float = 0.0
	for a: AttackDef in pool:
		if distance >= a.min_range and distance <= a.max_range + 0.8:
			fits.append(a)
			total += _weight_of(a)
	if fits.is_empty() and not pool.is_empty() and pool.all(func(a: AttackDef) -> bool: return distance > a.max_range):
		fits = pool                        # still out of reach of every blow: it walks in to the one it picks, not always the longest
		for a: AttackDef in fits:
			total += _weight_of(a)
	if fits.is_empty():
		var best: AttackDef = null
		for a: AttackDef in pool:
			if best == null or absf(a.max_range - distance) < absf(best.max_range - distance):
				best = a
		return best
	var roll: float = _rng.randf() * total
	for a: AttackDef in fits:
		roll -= _weight_of(a)
		if roll <= 0.0:
			return a
	return fits[0]


func _weight_of(a: AttackDef) -> float:
	return a.weight * (manner.heavy_weight_mult if manner != null and a.kind == Enums.MoveKind.HEAVY else 1.0)


## A special move comes off: `chance`, scaled by the difficulty's boldness.
func _bold(chance: float) -> bool:
	return chance > 0.0 and _rng.randf() < chance * Difficulty.now().manners_boldness


## A clip without a hit marker hits at this share of its length (MotionLint reads the same constant); the window then lasts HIT_FALLBACK_WINDOW_S.
const HIT_FALLBACK_FRAC: float = 0.4
const HIT_FALLBACK_WINDOW_S: float = 0.15
const FRAME_S: float = 1.0 / 60.0


func _plan(atk: AttackDef) -> Plan:
	var length: float = actor.animator.length_of(atk.clip) if actor.animator != null else 1.0
	var hs: float = atk.clip_hit_start_s
	var he: float = atk.clip_hit_end_s
	if hs <= 0.0 and actor.animator != null:
		hs = actor.animator.marker_time(atk.clip, &"hit_start")
		he = actor.animator.marker_time(atk.clip, &"hit_end")
	if hs <= 0.0:
		hs = length * HIT_FALLBACK_FRAC
		he = hs + HIT_FALLBACK_WINDOW_S
	if he <= hs:
		he = hs + HIT_FALLBACK_WINDOW_S
	var p: Plan = Plan.new()
	p.windup = atk.windup_s
	p.hit_s = hs
	p.apex_s = hs * WindupProfile.FALLBACK_APEX_FRAC
	if actor.animator != null:
		var anim: Animation = actor.animator.animation_of(atk.clip)
		p.apex_s = WindupProfile.measure(arch.id, atk.clip, actor.skeleton, arch.hand_bone, WeaponTip.of(arch), anim, hs, he).x
	p.active = maxf(he - hs, atk.active_min_s)
	p.recover = maxf(length - he, atk.recover_floor_s)
	return p


func _begin_windup() -> void:
	plan = _plan(attack)
	plan.windup = _levelled_windup(plan.windup)
	plan.profile = WindupProfile.build(plan.windup, plan.hit_s, plan.apex_s, null, arch.hold_drift)      # after the subclass scaled windup (rage tempo)
	_feint_next = false
	if manner != null:
		plan.recover *= manner.recover_mult
		_feint_next = not _feinted and has_token and _bold(manner.feint_chance)
		if not _feint_next and _bold(manner.delay_chance):
			_hold_longer(_rng.randf() * manner.delay_max_s)
	_feinted = false
	_step_left_m = 0.0 if _feint_next else _blow_step()
	_keep_blow_gap()
	struck = false
	actor.attacks_started += 1
	actor.swing_id += 1
	actor.play(attack.clip, plan.profile.speed_at(0.0, FRAME_S), true)
	if attack.start_cue != &"":
		Audio.play_cue(attack.start_cue, actor.global_position + Vector3.UP)
	elif arch.cue_attack != &"":
		Audio.play_cue(arch.cue_attack, actor.global_position + Vector3.UP)


## How far this blow may step in (0: it does not step).
func _blow_step() -> float:
	return 0.0 if _rushing or attack.lunge_speed > 0.0 or not _steps_in() else arch.step_in_m


## The windup at the difficulty's pace, never made shorter than the shortest readable telegraph (art-direction.md 5.6).
func _levelled_windup(windup: float) -> float:
	var r: MotionRules = WindupProfile.rules()
	var floor_s: float = r.fodder_windup_min_s if actor.is_fodder() else r.enemy_windup_min_s
	return maxf(windup * Difficulty.now().windup_mult, minf(windup, floor_s))


## The blows of two enemies never open closer than blow_gap_s: this one holds the top of its windup longer if it must.
func _keep_blow_gap() -> void:
	var extra: float = _coordinator.book_blow(actor, plan.windup)
	if extra > 0.0:
		_hold_longer(extra)


func _hold_longer(extra: float) -> void:
	plan.windup += extra
	plan.profile.wind_s += extra
	plan.profile.hold_s += extra


## False while a windup begun now would have to hold its top for long to keep the gap: the body waits a moment instead.
func _strike_slot_free() -> bool:
	return attack == null or _coordinator.blow_delay(actor, attack.windup_s) <= BLOW_WAIT_MAX_S


func _target_swinging() -> bool:
	var t: Node3D = _target()
	if t is Player:
		var p: Player = t as Player
		return p.combat != null and p.combat.is_busy()
	return false


## Blocks: sees the player's swing begin (a rising edge), maybe raises the guard after a reaction time.
func _watch_swings(delta: float) -> void:
	if arch.block_chance <= 0.0:
		return
	var swinging: bool = _target_swinging()
	if swinging and not _target_was_swinging:
		swings_seen += 1
		if _block_cool_s <= 0.0 and _dist() < 3.2 and not actor.disarmed and _can_block_now() \
				and _rng.randf() < _block_chance():
			_block_in_s = lerpf(arch.block_react_min_s, arch.block_react_max_s, _rng.randf())
	_target_was_swinging = swinging
	if swinging:
		_swing_quiet_s = 0.0
	else:
		_swing_quiet_s += delta
	if _block_in_s >= 0.0:
		_block_in_s -= delta
		if _block_in_s < 0.0:
			_block_in_s = -1.0
			if _can_block_now() and swinging:
				_enter(S.BLOCK)


func _block_chance() -> float:
	return minf(arch.block_chance * Difficulty.now().block_mult, maxf(Difficulty.BLOCK_CAP, arch.block_chance))


func _can_block_now() -> bool:
	return state == S.APPROACH or state == S.CIRCLE or state == S.RECOVER or state == S.IDLE or state == S.ALERT


# --- states -----------------------------------------------------------------------------------------------------

func _tick_idle(delta: float) -> void:
	actor.play_locomotion()
	if actor.perception.is_alerted():
		_enter(S.ALERT)
		return
	if actor.perception.state() == Enums.Alert.INVESTIGATE and actor.perception.has_last_known:
		actor.turn_toward(actor.perception.last_known, delta, 0.5)


func _tick_alert(delta: float) -> void:
	var t: Node3D = _target()
	if t != null:
		actor.turn_toward(t.global_position, delta)
	actor.play(actor.standing_clip())
	_alert_left_s -= delta
	if _alert_left_s <= 0.0:
		_enter(S.APPROACH)


func _tick_approach(delta: float) -> void:
	var t: Node3D = _target()
	if t == null:
		_enter(S.IDLE)
		return
	var d: float = _dist()
	if d > arch.lose_range and not actor.perception.is_alerted():
		_enter(S.IDLE)
		return
	actor.turn_toward(t.global_position, delta)
	if has_token:
		var reach_to: float = actor.engage_range_m(attack) if attack != null else arch.approach_stop
		if attack == null:
			attack = _choose_attack(d)
			reach_to = actor.engage_range_m(attack)
		if _rushing:
			reach_to += manner.rush_start_m
		elif _steps_in():
			reach_to += arch.step_in_m
		if d <= reach_to and actor.facing_error_deg(t.global_position) < 40.0 and _strike_slot_free():
			_enter(S.WINDUP)
			return
		actor.go_to(t.global_position, arch.run_speed * (manner.rush_speed_mult if _rushing else 1.0))
		actor.play_locomotion()
		return
	if d <= _token_reach() - 0.5 and cooldown_s <= 0.0 and _try_token():
		_take_up(d)
		return
	if d <= maxf(arch.circle_radius, _ring_radius()) + 0.4:
		_enter(S.CIRCLE)
		return
	actor.go_to(t.global_position, arch.run_speed)
	actor.play_locomotion()


func _tick_circle(delta: float) -> void:
	var t: Node3D = _target()
	if t == null:
		_enter(S.IDLE)
		return
	_circle_left_s -= delta
	if _circle_left_s <= 0.0:
		circle_dir = -circle_dir
		_circle_left_s = arch.circle_flip_s * (0.6 + _rng.randf() * 0.8)
	_circle_move(delta, t)
	_token_retry_left_s -= delta
	if _token_retry_left_s <= 0.0:
		_token_retry_left_s = arch.token_retry_s
		if _dist() <= _token_reach() and _try_token():
			_take_up(_dist())
			_enter(S.APPROACH)
			return
	if _dist() > maxf(arch.circle_radius, _ring_radius()) + 4.0:
		_enter(S.APPROACH)


## How near the body must be to ask for a token.
func _token_reach() -> float:
	var reach: float = arch.circle_radius + 3.0
	return maxf(reach, manner.rush_max_m + 0.5) if manner != null and manner.rush_chance > 0.0 else reach


## A token is taken: the blow is chosen; a rusher far enough out runs it in.
func _take_up(distance: float) -> void:
	_rushing = manner != null and distance >= manner.rush_min_m and distance <= manner.rush_max_m and _bold(manner.rush_chance)
	if _rushing:
		rushes += 1
	attack = _choose_attack(distance)


## The place it waits at: its own in the ring round the target (FightRing), or a stalker's spot to the flank and back; it sways in and out.
func _circle_move(delta: float, t: Node3D) -> void:
	var rel: Vector3 = actor.global_position - t.global_position
	var bearing: float
	var radius: float = _ring_radius()
	if manner != null and manner.flank_deg > 0.0:
		var fwd: Vector3 = -t.global_transform.basis.z
		bearing = atan2(fwd.x, fwd.z) + deg_to_rad(manner.flank_deg) * _side
	else:
		bearing = _ring.seat(actor, atan2(rel.x, rel.z))
		radius += _ring.wide_m(actor)
	radius += _ring.sway(actor) * (manner.sway_m if manner != null else FightManner.DEFAULT_SWAY_M)
	var speed: float = arch.circle_speed * (manner.ring_speed_mult if manner != null else 1.0)
	var now: float = atan2(rel.x, rel.z)
	if _stuck_left_s > 0.0 and manner != null and manner.flank_deg > 0.0:
		bearing = _stuck_at
	var off: float = absf(angle_difference(now, bearing))
	_hurrying = _stuck_left_s <= 0.0 and off > HURRY_FROM_RAD
	if not _hurrying:
		_hurry_best = INF
		_hurry_stall_s = 0.0
	elif off < _hurry_best - HURRY_GAIN_RAD:
		_hurry_best = off
		_hurry_stall_s = 0.0
	else:
		_hurry_stall_s += delta
		if _hurry_stall_s >= HURRY_STALL_S:       # a wall or a crowd is in the way: it takes what it can reach
			_stuck_left_s = HURRY_RETRY_S
			_stuck_at = now
			_ring.settle(actor, now, HURRY_RETRY_S)
			bearing = now
			_hurrying = false
	if _hurrying:
		speed = actor.step_speed(&"strafe_l", speed * HURRY_MULT)
		if absf(angle_difference(now, _ring.front())) < CROSS_FRONT_RAD:
			radius += CROSS_WIDE_M
	_move_on_ring(delta, t, bearing, radius, speed)


func _ring_radius() -> float:
	return maxf(_ring_m() + (manner.ring_add_m if manner != null else 0.0), MIN_RING_M)


## One step round the target toward `bearing` (atan2(x, z) from it) at `radius`, facing it: along the circle, never across it.
func _move_on_ring(delta: float, t: Node3D, bearing: float, radius: float, speed: float) -> void:
	var rel: Vector3 = actor.global_position - t.global_position
	rel.y = 0.0
	var r: float = rel.length()
	if r >= 0.3:
		var diff: float = angle_difference(atan2(rel.x, rel.z), bearing)
		var dir: Vector3 = Vector3(rel.z, 0.0, -rel.x) / r * clampf(diff * r * 1.5, -1.0, 1.0) + rel / r * clampf((radius - r) * 1.5, -1.0, 1.0)
		var push: float = dir.length()
		if push > 0.08:
			actor.wish(actor.steer_clear(dir), speed * clampf(push, 0.35, 1.0))
	actor.turn_toward(t.global_position, delta)
	actor.play_locomotion()


## Distance the circle holds from the target.
func _ring_m() -> float:
	return arch.circle_radius


func _tick_windup(delta: float) -> void:
	var t: Node3D = _target()
	if t != null:
		actor.turn_toward(t.global_position, delta, 0.6)
	_carry_rush(t)
	_step_into(t, delta)
	if _try_feint():
		return
	_drive_windup_clip(delta)
	if state_time >= plan.windup:
		_enter(S.ACTIVE)


## The clip eases into the apex of the windup, holds there, then strikes (WindupProfile): the animator's time scale follows its slope.
func _drive_windup_clip(delta: float) -> void:
	if plan.profile != null and actor.animator != null and state_time < plan.windup:
		actor.play(attack.clip, plan.profile.speed_at(state_time, delta))


## After the strike the clip comes back to its own speed, not in one tick.
func _settle_clip_speed(delta: float) -> void:
	if actor.animator != null and actor.animator.current == attack.clip:
		actor.play(attack.clip, move_toward(actor.animator.speed, 1.0, CLIP_SLEW_PER_S * delta))


const CLIP_SLEW_PER_S: float = 2.0      # clip speed per second


func _steps_in() -> bool:
	return arch.step_in_m > 0.0 and arch.clips.has(&"guard")


## The step into a blow begun from outside its engage range: slow at first, fastest late in the windup, at the target's place by the
## strike; in the hit window straight ahead. It ends where the blow would be begun today, and never inside the standoff.
func _step_into(t: Node3D, delta: float) -> void:
	var p: Player = t as Player
	if _step_left_m <= 0.0 or p == null or delta <= 0.0:
		return
	var to: Vector3 = p.global_position - actor.global_position
	to.y = 0.0
	var stop: float = maxf(minf(actor.engage_range_m(attack), actor.blow_reach_m(attack)), maxf(actor.keep_distance_m(p.tuning.radius), arch.blow_keep_m))
	var need: float = minf(to.length() - stop, _step_left_m)
	if need <= 0.0:
		return
	var dir: Vector3 = actor.forward()
	var speed: float = need / maxf(STEP_FOLLOW_S, delta)
	if state == S.WINDUP:
		dir = to.normalized()
		var span: float = maxf(plan.windup, delta)
		var from: float = _step_curve((state_time - delta) / span)
		speed = need * (_step_curve(state_time / span) - from) / maxf(1.0 - from, 0.001) / delta
	speed = minf(speed, arch.run_speed) * (arch.slowed_speed_mult if actor.slowed else 1.0)
	speed = maxf(speed, minf(actor.velocity.dot(dir) - STEP_BRAKE_MPS2 * delta, need / delta))
	_step_left_m -= speed * delta
	actor.lunge(dir, speed)


static func _step_curve(share: float) -> float:
	var u: float = clampf(share, 0.0, 1.0)
	return smoothstep(0.0, 1.0, u * u)


## A rusher's windup is begun on the run and slows as it nears, braked to a stand where a standing blow would be begun.
func _carry_rush(t: Node3D) -> void:
	if not _rushing or t == null:
		return
	var gap: float = _dist() - maxf(attack.reach_m, actor.engage_range_m(attack))
	var cap: float = sqrt(2.0 * STEP_BRAKE_MPS2 * maxf(gap, 0.0))
	var to: Vector3 = t.global_position - actor.global_position
	if actor.velocity.dot(actor.forward()) > cap:
		actor.lunge(to, cap)
	elif gap > 0.0:
		var left: float = clampf(1.0 - state_time / maxf(plan.windup, 0.01), 0.0, 1.0)
		actor.wish(to, arch.run_speed * manner.rush_speed_mult * (0.35 + 0.65 * left))


func _try_feint() -> bool:
	if not _feint_next or state_time < plan.profile.ease_s * FEINT_AT:
		return false
	_feint_next = false
	_feinted = true
	feints += 1
	_coordinator.unbook_blow(actor)
	_side = 1.0 if _rng.randf() < 0.5 else -1.0
	_enter(S.FEINT)
	return true


## The step aside after a broken-off windup, then the real blow (the token is kept).
func _tick_feint(delta: float) -> void:
	var t: Node3D = _target()
	if t == null:
		_enter(S.IDLE)
		return
	var to: Vector3 = t.global_position - actor.global_position
	to.y = 0.0
	actor.wish(actor.steer_clear(Vector3(-to.z, 0.0, to.x) * _side), actor.step_speed(&"strafe_l", arch.circle_speed * 2.0))
	actor.turn_toward(t.global_position, delta)
	actor.play_locomotion()
	if state_time < manner.feint_step_s:
		return
	attack = _choose_attack(_dist())
	_enter(S.WINDUP if has_token and _dist() <= actor.engage_range_m(attack) + 0.4 else S.APPROACH)


func _tick_active(delta: float) -> void:
	_step_into(_target(), delta)
	_settle_clip_speed(delta)
	if attack.lunge_speed > 0.0:
		actor.lunge(actor.forward(), attack.lunge_speed)
	elif _rushing:                             # carried on, but no nearer than a standing blow: there the run is stopped
		var on: bool = _dist() > maxf(attack.reach_m * 0.8, actor.engage_range_m(attack))
		actor.lunge(actor.forward(), manner.rush_lunge_mps if on else 0.0)
	if not struck and actor.strike(attack) != null:
		struck = true
		_on_struck()
	if state_time >= plan.active:
		_enter(S.RECOVER)


func _on_struck() -> void:
	pass


func _tick_recover(delta: float) -> void:
	_settle_clip_speed(delta)
	var t: Node3D = _target()
	if t != null and state_time > 0.25:
		actor.turn_toward(t.global_position, delta, 0.3)
	if state_time >= plan.recover:
		_after_recover()


func _after_recover() -> void:
	_enter(S.CIRCLE)


func _tick_block(_delta: float) -> void:
	if state_time >= arch.block_hold_s or (_swing_quiet_s > 0.3 and state_time > 0.3):
		_enter(S.CIRCLE if _dist() < arch.circle_radius + 2.0 else S.APPROACH)


func _tick_retreat(delta: float) -> void:
	var t: Node3D = _target()
	if t == null:
		_enter(S.IDLE)
		return
	var away: Vector3 = actor.global_position - t.global_position
	actor.wish(away, arch.run_speed)
	actor.turn_toward(actor.global_position + away, delta, 0.8)
	actor.play_locomotion()
	if state_time >= arch.retreat_s or _dist() > arch.circle_radius + 1.5:
		_enter(S.CIRCLE)


func _tick_flee(delta: float) -> void:
	var t: Node3D = _target()
	if t == null:
		_enter(S.COWER)
		return
	var away: Vector3 = actor.global_position - t.global_position
	away.y = 0.0
	var heading: Vector3 = actor.clear_heading(away)
	if heading == Vector3.ZERO:
		_enter(S.COWER)            # cornered: it crouches where it is
		return
	actor.wish(heading, arch.flee_speed)
	actor.turn_toward(actor.global_position + heading, delta, 1.0)
	actor.play_locomotion()
	if (state_time >= arch.flee_min_s and _dist() > arch.flee_safe_m) or state_time > arch.flee_max_s:
		_enter(S.COWER)


func _tick_cower(_delta: float) -> void:
	if _dist() < 3.0:
		_enter(S.FLEE)
