class_name PlayerWounds
extends RefCounted
## The player's body in a fight (game-design.md 8.3): wound points through CombatRules/WoundTrack, the tier effects, the
## Grievous bleed-out, the emergency bandage, poise and stagger, glancing wounds fading, blood drops and the wounded sway.
## Wound points live in Game.state.player.wound_points; everything the HUD and audio read goes out on
## Bus.player_wounded and Bus.bandage_progress. Player owns one; Player._physics_process ticks it.
##
## Conventions:
## - The bleed-out clock (Game.state.player.bleed_out_left_s) runs at Soul.modifier(&"bleed_rate") (Black Veins: 0.75).
## - Bandaging takes combat.bandage_s * Soul.modifier(&"bandage_time") (Black Veins: x1.3 = 13 s). CombatTuning.bandage_s_black_veins
##   is NOT used here, so the mark is never counted twice.
## - Glancing wounds fade one point per glancing_fade_s once 8 s (in_combat_window_s) have passed since the last blow or
##   `note_combat()` (the AI calls Player.note_targeted() while it targets the player).
## - Wound points set from outside (Game.set_wounds, a save) are noticed on the next tick: a Grievous value with no clock starts
##   the full clock, nine points kills.

signal died()

var player: Player
var rules: CombatTuning
var tuning: WoundTuning
var poise: float = 100.0
var since_combat_s: float = 999.0
var stagger_left: float = 0.0
var knock_down: bool = false          # the next DOWN is a knock-down, not a death
var dead: bool = false
var killer_id: StringName = &""       # whose blow killed (DeathFraming); &"" for a death without one (bled out)
var _blow_by: StringName = &""
var bandaging: bool = false
var bandage_s: float = 0.0            # seconds of the bandage done
var bandage_interrupted: bool = false
var blood: float = 1.0                # the bar behind the current wound point, 1 = full (WoundBlood); not saved: a load starts it full
var hint_key: StringName = &""        # why the bandage cannot be used, shown by the wound indicator for tuning.bandage_hint_s
var hint_left_s: float = 0.0
var bandages_used: int = 0
var drips_made: int = 0
var drip_log: Array[Vector3] = []
var _seen_points: int = 0
var _fade_t: float = 0.0
var _drip_t: float = 0.0
var _phase: float = 0.0
var _trail: BloodTrail


func _init(owner_player: Player) -> void:
	player = owner_player
	rules = load("res://content/rules/combat.tres") as CombatTuning
	tuning = load("res://content/rules/wounds.tres") as WoundTuning
	poise = rules.poise_default
	_seen_points = points()


func release() -> void:
	if bandaging:
		_end_bandage(false)


func bind_trail(trail: BloodTrail) -> void:
	_trail = trail
	trail.configure(tuning.trail_life_s, tuning.trail_max_points)


func points() -> int:
	return Game.state.player.wound_points


func tier() -> Enums.WoundTier:
	return WoundTrack.tier(points(), rules)


func tier_index() -> int:
	return int(tier())


func note_combat() -> void:
	since_combat_s = 0.0


func in_combat() -> bool:
	return CombatRules.in_combat(since_combat_s, rules)


# --- taking wounds ---------------------------------------------------------------------------------------------

## A blow of `severity` lands (after blocking). With `damage` >= 0 the blood bars decide how many points it is worth (WoundBlood);
## without it the blow is worth `severity` whole points. `points_max` >= 0: it takes nobody past that many. Returns the new wound points.
func hurt(severity: int, damage: float = -1.0, points_max: int = -1) -> int:
	if dead or player.dreaming:          # nothing wounds in the dream village
		return points()
	note_combat()
	_fade_t = 0.0
	if bandaging:
		bandage_interrupted = true
		_end_bandage(false)
	if damage < 0.0:
		var after: int = WoundTrack.add_hit(points(), severity, rules)
		if points_max >= 0:
			after = mini(after, maxi(points_max, points()))
		_set_points(after)
		return after
	var step: WoundBlood.Step = WoundBlood.drain(points(), blood, damage, tuning.blood_per_point, rules)
	if points_max >= 0 and step.points > maxi(points_max, points()):
		_set_points(maxi(points_max, points()))
		blood = 1.0
		return points()
	_set_points(step.points)
	blood = step.blood
	return step.points


## A blow of the world as the receiver gets it: `info.damage` scaled by what the block took away from `severity`.
func hurt_by(info: HitInfo, result: HitResult) -> int:
	var d: float = WoundBlood.blow_damage(info.damage, result.severity, clampi(info.severity, 1, 3), tuning.blood_per_point)
	_blow_by = info.attacker_id
	var after: int = hurt(result.severity, d, result.points_max)
	_blow_by = &""
	return after


## Sets the points (clamped), emits Bus.player_wounded, starts or stops the bleed-out clock, and kills at the maximum.
func _set_points(value: int) -> void:
	var p: int = clampi(value, 0, rules.wound_points_max)
	if p != Game.state.player.wound_points:
		blood = 1.0
	if p > Game.state.player.wound_points:
		Game.state.player.dressed = false           # the poultice holds until the next wound
	Game.state.player.wound_points = p
	_seen_points = p
	var t: Enums.WoundTier = WoundTrack.tier(p, rules)
	if t == Enums.WoundTier.GRIEVOUS:
		if Game.state.player.bleed_out_left_s <= 0.0:
			Game.state.player.bleed_out_left_s = rules.bleed_out_s
	else:
		Game.state.player.bleed_out_left_s = 0.0
	Bus.player_wounded.emit(p, t)
	if WoundTrack.is_dead(p, rules):
		_die()


func _die() -> void:
	if dead:
		return
	dead = true
	killer_id = _blow_by
	Game.state.player.bleed_out_left_s = 0.0
	if bandaging:
		_end_bandage(false)
	stagger_left = 0.0
	player.request_state(PlayerFsm.Id.DOWN)
	Log.info(&"combat", &"player_died", {"points": points()})
	died.emit()
	Game.end_run(Enums.RunEnd.DEATH)


## What the blow does besides wounds: poise, stagger, knock-down. Ire takes no stagger (Soul stagger_taken = 0).
func react(info: HitInfo, result: HitResult) -> void:
	if dead:
		return
	var stagger_mod: float = Soul.modifier(&"stagger_taken")
	if result.outcome == Enums.HitOutcome.HIT:
		poise = CombatRules.poise_after(poise, info.stagger * stagger_mod)
	if stagger_mod <= 0.0:
		return
	var floored: bool = result.reaction == Enums.Reaction.KNOCKDOWN \
			or (result.stagger_s > 0.0 and result.severity >= tuning.knockdown_severity)
	if floored and result.outcome == Enums.HitOutcome.HIT:
		poise = rules.poise_default
		knock_down = true
		player.request_state(PlayerFsm.Id.DOWN)
	elif result.stagger_s > 0.0 and result.outcome == Enums.HitOutcome.HIT:
		poise = rules.poise_default
		stagger_left = maxf(stagger_left, result.stagger_s)
		player.request_state(PlayerFsm.Id.STAGGER)


## Thrown off balance for `seconds` (a blow of the player's was parried: game-design.md 8.2). Ire takes no stagger.
func stagger_for(seconds: float) -> void:
	if dead or seconds <= 0.0 or Soul.modifier(&"stagger_taken") <= 0.0:
		return
	stagger_left = maxf(stagger_left, seconds)
	player.request_state(PlayerFsm.Id.STAGGER)


# --- the clock -------------------------------------------------------------------------------------------------

func tick(delta: float) -> void:
	since_combat_s += delta
	poise = CombatRules.poise_regen(poise, rules.poise_default, delta, rules)
	if dead:
		return
	if points() != _seen_points:
		if points() > _seen_points:              # a new wound undoes the poultice, wherever it came from
			Game.state.player.dressed = false
		_seen_points = -1            # changed from outside: run it through the same path
		_set_points(points())
		if dead:
			return
	_tick_bleed_out(delta)
	if dead:
		return
	_tick_fade(delta)
	hint_left_s = maxf(hint_left_s - delta, 0.0)
	_tick_drips(delta)
	_phase += delta
	if _trail != null:
		_trail.tick(delta)


func _tick_bleed_out(delta: float) -> void:
	if not WoundTrack.is_grievous(points(), rules):
		return
	var left: float = Game.state.player.bleed_out_left_s
	if left <= 0.0:
		left = rules.bleed_out_s
	left -= delta * Soul.modifier(&"bleed_rate")
	if left <= 0.0:
		Game.state.player.bleed_out_left_s = 0.0
		_set_points(rules.wound_points_max)
		return
	Game.state.player.bleed_out_left_s = left


func _tick_fade(delta: float) -> void:
	if tier() != Enums.WoundTier.GLANCING or in_combat():
		_fade_t = 0.0
		return
	_fade_t += delta
	if _fade_t >= rules.glancing_fade_s:
		_fade_t = 0.0
		_set_points(points() - 1)


func _tick_drips(delta: float) -> void:
	var interval: float = _pick(tuning.drip_interval_s, tier_index())
	if Game.state.player.dressed and tier_index() <= Craft.tuning().dress_max_tier:
		return                                     # bound with a poultice: no drops, no trail
	if interval <= 0.0 or not player.is_on_floor():
		return
	_drip_t += delta * Soul.modifier(&"bleed_rate")
	if _drip_t < interval:
		return
	_drip_t = 0.0
	drips_made += 1
	var at: Vector3 = player.global_position
	drip_log.append(at)
	if drip_log.size() > 16:
		drip_log.remove_at(0)
	BloodFx.pool(at, tuning.drip_radius_m)
	if _trail != null and WoundTrack.steady_bleeding_trail(points(), rules):
		_trail.add(at, BloodTrail.SOURCE_WOUND)


static func _pick(values: Array[float], index: int) -> float:
	if index < 0 or index >= values.size():
		return 0.0
	return values[index]


## Camera rotation (pitch, yaw, roll in radians) of a wounded body: slow sway, a tilt at higher tiers.
func sway_rotation() -> Vector3:
	var idx: int = tier_index()
	var amp: float = deg_to_rad(_pick(tuning.sway_deg, idx))
	if amp <= 0.0:
		return Vector3.ZERO
	var w: float = _phase * TAU * _pick(tuning.sway_hz, idx)
	var tilt: float = deg_to_rad(_pick(tuning.tilt_deg, idx))
	return Vector3(
		amp * (0.6 * sin(w) + 0.4 * sin(w * 0.43 + 1.1)),
		amp * sin(w * 0.71 + 2.0),
		tilt * (0.6 + 0.4 * sin(w * 0.5)) + amp * 0.5 * sin(w * 1.3))


## Magnitude of the sway in degrees for the bow and other aimed things (a hook for the ranged agent).
func aim_sway_deg() -> float:
	return _pick(tuning.sway_deg, tier_index())


# --- the emergency bandage -------------------------------------------------------------------------------------

## Any wound can be bound while a bandage is left (P2-C); a Grievous one is the emergency bandage (game-design.md 8.3).
func can_bandage() -> bool:
	return bandage_block_reason() == &""


## Why the bandage cannot be used now: a text key, or &"" when it can.
func bandage_block_reason() -> StringName:
	if dead:
		return &"BANDAGE_NONE"
	if Game.state.player.bandage_charge <= 0:
		return &"BANDAGE_NONE"
	if points() <= 0:
		return &"BANDAGE_UNHURT"
	return &""


## The key was pressed and the bandage cannot start: say why (the wound indicator shows it).
func refuse_bandage() -> void:
	var why: StringName = bandage_block_reason()
	if why == &"":
		return
	hint_key = why
	hint_left_s = tuning.bandage_hint_s


func bandage_duration() -> float:
	var base: float = rules.bandage_s
	if points() > 0 and not WoundTrack.is_grievous(points(), rules):
		base = tuning.bandage_light_s
	return base * Soul.modifier(&"bandage_time")


func bandage_ratio() -> float:
	if not bandaging:
		return 0.0
	return clampf(bandage_s / bandage_duration(), 0.0, 1.0)


func begin_bandage() -> bool:
	if bandaging or not can_bandage():
		return false
	bandaging = true
	bandage_interrupted = false
	bandage_s = 0.0
	hint_left_s = 0.0
	Soul.set_check_blocked(&"bandage", true)
	Bus.bandage_progress.emit(0.0)
	return true


## One tick of the bandage. True when it is done (the wound has dropped).
func advance_bandage(delta: float) -> bool:
	if not bandaging:
		return false
	bandage_s += delta
	if bandage_s >= bandage_duration():
		_finish_bandage()
		return true
	Bus.bandage_progress.emit(bandage_ratio())
	return false


func cancel_bandage() -> void:
	if bandaging:
		_end_bandage(false)


func _end_bandage(done: bool) -> void:
	bandaging = false
	bandage_s = 0.0
	Soul.set_check_blocked(&"bandage", false)
	if not done:
		Bus.bandage_progress.emit(0.0)


## One wound point is cured and the bleeding stops. A Grievous wound drops to Major at least (the emergency bandage).
func _finish_bandage() -> void:
	var was_grievous: bool = WoundTrack.is_grievous(points(), rules)
	var cured: int = maxi(points() - tuning.bandage_cure_points, 0)
	if was_grievous:
		cured = mini(cured, WoundTrack.bandage_result_points(rules))
	Game.state.player.bandage_charge = maxi(Game.state.player.bandage_charge - 1, 0)
	bandages_used += 1
	_end_bandage(true)
	Bus.bandage_progress.emit(1.0)
	Game.state.player.bleed_out_left_s = 0.0
	blood = 1.0
	_set_points(cured)


## True healing (inn room, herbalist; game-design.md 8.3): the points go down to `to_points` and the bandages are full again.
func apply_true_healing(to_points: int) -> void:
	if dead:
		return
	Game.state.player.bandage_charge = maxi(Game.state.player.bandage_charge, tuning.bandage_count_max)
	_set_points(mini(points(), to_points))
