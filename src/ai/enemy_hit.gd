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


## Resolves and lands `info` on `target` (a Player, a CombatActor, a TrainingPost: anything with apply_hit, or the
## Player through PlayerReceiver). Returns the HitResult, or null when there was no receiver.
static func land(info: HitInfo, target: Node, attacker: Node3D, rules: CombatTuning) -> HitResult:
	if target == null:
		return null
	if target is Player and not target.has_method(&"apply_hit"):
		return PlayerReceiver.hit(target as Player, info, attacker, rules)
	if not target.has_method(&"apply_hit"):
		return null
	var state: DefenderState = target.call(&"defender_state")
	if target.has_method(&"is_behind"):
		var behind: bool = target.call(&"is_behind", attacker.global_position)
		info.from_behind = behind
	var result: HitResult = CombatRules.resolve(info, state, rules)
	target.call(&"apply_hit", info, result)
	if result.outcome == Enums.HitOutcome.PARRIED and attacker != null and attacker.has_method(&"apply_stagger"):
		attacker.call(&"apply_stagger", maxf(result.stagger_s, 0.1))      # a parried blow throws the attacker off
	return result
