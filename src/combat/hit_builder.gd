class_name HitBuilder
extends RefCounted
## Builds the HitInfo of one player blow (architecture.md 5.4, 6.1): weapon value x MoveDef.damage_scale x the
## Soul multiplier. Ire, riposte, backstab and armour are applied by CombatRules.resolve, not here.


## `melee_mult`: Soul.modifier(&"melee_damage"). `stagger_mult`: a Soul or move multiplier on the stagger (normally 1).
static func build(weapon: WeaponDef, move: MoveDef, melee_mult: float, attacker_id: StringName = &"player") -> HitInfo:
	var h: HitInfo = HitInfo.new()
	h.attacker_id = attacker_id
	h.attacker_faction = Enums.Faction.VILLAGE
	h.move_id = move.id
	h.kind = move.kind
	h.damage = base_damage(weapon, move) * move.damage_scale * melee_mult
	h.armour_pierce = weapon.armour_pierce
	h.stagger = move.stagger
	h.severity = move.severity
	h.tags = weapon.tags
	return h


## The weapon's light or heavy value: heavy and execution moves take the heavy one.
static func base_damage(weapon: WeaponDef, move: MoveDef) -> float:
	if move.kind == Enums.MoveKind.HEAVY or move.kind == Enums.MoveKind.EXECUTION:
		return weapon.damage_heavy
	return weapon.damage_light


## The weapon's own character on a blow whose `part` is set: damage by body part and the poise it takes off (MeleeProfile).
static func apply_profile(info: HitInfo, profile: MeleeProfile) -> void:
	if profile == null:
		return
	info.damage *= profile.zone_mult(info.part)
	info.stagger *= profile.stagger_mult
