class_name EnemyHit
extends RefCounted
## HitInfo of an enemy blow, built the way the player's is (HitBuilder), and the call that lands it on whatever it
## struck. A weapon attack goes through HitBuilder.build (weapon value, MoveDef stagger and severity); a natural one
## (teeth, claws) fills the same fields from the AttackDef. Then CombatRules.resolve, then receiver.apply_hit.


static func build(actor_id: StringName, faction: Enums.Faction, atk: AttackDef, weapon: WeaponDef, profile_severity: int) -> HitInfo:
	var h: HitInfo
	var move: MoveDef = null
	if atk.weapon_move != &"" and Content.has_def(atk.weapon_move):
		move = Content.get_def(atk.weapon_move) as MoveDef
	if weapon != null and move != null:
		h = HitBuilder.build(weapon, move, 1.0, actor_id)
		h.kind = atk.kind
		if h.kind == Enums.MoveKind.HEAVY:
			h.damage = weapon.damage_heavy * move.damage_scale
	else:
		h = HitInfo.new()
		h.attacker_id = actor_id
		h.move_id = atk.id
		h.kind = atk.kind
		h.damage = atk.damage
		h.stagger = atk.stagger
		h.tags = atk.tags
	h.attacker_faction = faction
	h.severity = atk.severity if atk.severity > 0 else maxi(profile_severity, 1)
	if h.kind == Enums.MoveKind.HEAVY:
		h.severity = mini(h.severity + 1, 3)
	return h


## Resolves and lands `info` on `target` (a Player, a CombatActor, a TrainingPost: anything with apply_hit). Returns the HitResult, or null when there was no receiver.
static var _last_stagger: Dictionary[int, int] = {}  # ...and of the last stagger it caused (no stun-lock: a stagger is followed by a free second)
static var _last_fodder_landed: Dictionary[int, int] = {}   # target instance id -> physics tick of the last fodder blow that wounded it


## `crowd`: the blow is a blow of a night ambush (8.8). One that lands within pressure_window_s of another fodder blow does not wound: it
## drains stamina and staggers (so being surrounded is dangerous, and not at once deadly).
static func land(info: HitInfo, target: Node, attacker: Node3D, rules: CombatTuning, crowd: bool = false) -> HitResult:
	if target == null:
		return null
	if not target.has_method(&"apply_hit"):
		return null
	var state: DefenderState = target.call(&"defender_state")
	if attacker != null and target.has_method(&"is_behind"):
		var behind: bool = target.call(&"is_behind", attacker.global_position)
		info.from_behind = behind
	var result: HitResult = CombatRules.resolve(info, state, rules)
	if crowd and state.is_player and result.severity > 0 and (result.outcome == Enums.HitOutcome.HIT or result.outcome == Enums.HitOutcome.BLOCKED):
		_press(target, result)
	target.call(&"apply_hit", info, result)
	if result.outcome == Enums.HitOutcome.PARRIED and attacker != null and attacker.has_method(&"apply_stagger"):
		attacker.call(&"apply_stagger", maxf(result.stagger_s, 0.1))      # a parried blow throws the attacker off
	return result


static func _press(target: Node, result: HitResult) -> void:
	var tuning: AmbushTuning = AmbushTuning.load_default()
	# Counted in whole ticks, never as a difference of seconds: (F + 270) / 60 - F / 60 falls under or over 4.5 depending on F, so a blow on
	# the edge of the window wounded or not by how long the process had been running.
	var now: int = Engine.get_physics_frames()
	var id: int = target.get_instance_id()
	if (not _last_fodder_landed.has(id) or now - _last_fodder_landed[id] >= _ticks(tuning.pressure_window_s)) \
			and Game.state.player.wound_points < tuning.wave_wound_cap:
		_last_fodder_landed[id] = now
		return
	result.severity = 0
	result.killed = false
	if result.outcome != Enums.HitOutcome.HIT:
		return                          # a guard that broke under it: no wound either, the guard break is the price
	if not _last_stagger.has(id) or now - _last_stagger[id] >= _ticks(tuning.pressure_stagger_s + tuning.pressure_stagger_free_s):
		_last_stagger[id] = now
		result.reaction = Enums.Reaction.STAGGER
		result.stagger_s = tuning.pressure_stagger_s
	if target.has_method(&"spend_stamina"):
		target.call(&"spend_stamina", tuning.pressure_stamina)


## `seconds` of simulated time as physics ticks.
static func _ticks(seconds: float) -> int:
	return ceili(seconds * float(Engine.physics_ticks_per_second) / Engine.time_scale - 0.001)
