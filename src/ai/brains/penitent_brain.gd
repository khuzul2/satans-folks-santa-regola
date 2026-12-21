class_name PenitentBrain
extends HumanoidBrain
## A penitent and the cross-bearer of the wave of the Penitents (game-design.md 8.8). They whip themselves where they stand until the player comes
## near (`notice_m`), strikes one, or `flail_s` is up; then they notice the player and turn on them screaming. Below half health they hit harder
## and faster (rage). A relic raised by the player (the ward in the left hand, guard up) at a penitent that is hurt (at or under `kneel_weak_frac` of
## its health) in `kneel_range_m` brings it to its knees for `kneel_s`; the cross-bearer's death does it to all of them (PenitentController).
## A kneeling body can be struck: it is a gift of time, not a shield. Fodder-tier penitents draw from the fodder token pool.

var noticed: bool = false
var enraged: bool = false
var kneel_left_s: float = 0.0
var kneels_made: int = 0               # for tests
var on_notice: Callable = Callable()   # (brain: PenitentBrain) -> void, set by the controller: the first notice calls the whole band

var _flail_left_s: float = 0.0
var _flail_clip_left_s: float = 0.0
var _relic_check_s: float = 0.0
var _tempo: float = 1.0


func setup(a: CombatActor) -> void:
	super.setup(a)
	_flail_left_s = arch.flail_s * (0.75 + 0.5 * _rng.randf())
	noticed = arch.flail_s <= 0.0


func _token_kind() -> AttackCoordinator.Kind:
	return AttackCoordinator.Kind.FODDER if arch.fodder_tier else AttackCoordinator.Kind.MELEE


func is_flailing() -> bool:
	return not noticed and state != S.DEAD


func is_kneeling() -> bool:
	return kneel_left_s > 0.0


## The band has been called (or this one was struck): look up and turn on the player.
func notice() -> void:
	if noticed or state == S.DEAD:
		return
	noticed = true
	_flail_left_s = 0.0
	Audio.play_cue(&"ambush_sinner", actor.global_position + Vector3.UP * 1.6)
	_enter(S.ALERT)


func kneel(seconds: float) -> void:
	if state == S.DEAD or state == S.FLEE:
		return
	if kneel_left_s <= 0.0:
		kneels_made += 1
	kneel_left_s = maxf(kneel_left_s, seconds)
	noticed = true
	_release_token()
	actor.blocking = false
	if state == S.WINDUP or state == S.ACTIVE or state == S.BLOCK:
		_enter(S.IDLE)
	actor.play(&"kneel", 1.0, true)


func on_flinch(info: HitInfo, result: HitResult) -> void:
	super.on_flinch(info, result)
	_call_the_band()


func tick(delta: float) -> void:
	if state == S.DEAD:
		super.tick(delta)
		return
	_update_rage()
	if kneel_left_s > 0.0:
		kneel_left_s -= delta
		actor.play(&"kneel")
		if kneel_left_s <= 0.0 and state != S.DISABLED:
			_enter(S.APPROACH)
			actor.play_locomotion()
		return
	if not noticed:
		_tick_flail(delta)
		return
	_check_relic(delta)
	super.tick(delta)


func _tick_flail(delta: float) -> void:
	_flail_left_s -= delta
	_flail_clip_left_s -= delta
	if _flail_clip_left_s <= 0.0:
		_flail_clip_left_s = maxf(actor.animator.length_of(actor.clip_of(&"flail")) if actor.animator != null else 1.0, 0.5)
		actor.play(&"flail", 1.0, true)
	var t: Node3D = _target()
	if _flail_left_s <= 0.0 or (t != null and _dist() <= arch.notice_m) or actor.health < actor.actor_def.health:
		_call_the_band()


func _call_the_band() -> void:
	if noticed:
		return
	if on_notice.is_valid():
		on_notice.call(self)
	else:
		notice()


func _update_rage() -> void:
	var low: bool = actor.health <= actor.actor_def.health * arch.rage_health_frac
	if low and not enraged:
		enraged = true
		actor.damage_mult = arch.rage_damage_mult
		_tempo = arch.rage_tempo_mult
		Audio.play_cue(&"ambush_sinner", actor.global_position + Vector3.UP * 1.6)


func _check_relic(delta: float) -> void:
	if arch.kneel_weak_frac <= 0.0 or kneel_left_s > 0.0:
		return
	_relic_check_s -= delta
	if _relic_check_s > 0.0:
		return
	_relic_check_s = 0.15
	if actor.health > actor.actor_def.health * arch.kneel_weak_frac or _dist() > arch.kneel_range_m:
		return
	var p: Player = _target() as Player
	if p != null and relic_raised(p):
		kneel(arch.kneel_s)


## The ward is in the left hand and the guard is up.
static func relic_raised(p: Player) -> bool:
	return p != null and p.off_hand != null and p.off_hand.kind == OffHand.Kind.WARD and p.combat != null and p.combat.guarding


func _aggression() -> float:
	return super._aggression() * _tempo


func _plan(atk: AttackDef) -> Plan:
	var p: Plan = super._plan(atk)
	if _tempo != 1.0:
		p.windup /= _tempo
		p.recover /= _tempo
		p.wind_speed = minf(p.wind_speed * _tempo, Brain.WIND_SPEED_MAX)
	return p
