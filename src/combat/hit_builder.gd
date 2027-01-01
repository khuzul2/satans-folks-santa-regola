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


## While Avarice runs a blow from behind counts for more, with any weapon (game-design.md 4): CombatRules reads the tag.
static func mark_avarice(h: HitInfo) -> void:
	if Soul.is_effect_active(CedeRules.AVARICE_SURGE):
		h.tags |= CombatRules.TAG_AVARICE


## A coated blade or point (game-design.md 9.1): silver or hemlock adds its tag. The hit is used up only if it lands (Craft).
static func mark_coating(h: HitInfo, weapon_id: StringName) -> void:
	h.tags |= Craft.coating_tags(weapon_id)


## P3-98: how strong a held heavy is `press_age` seconds after the press: 0 at `hold_s`, 1 from `full_s` on.
static func charge_at(press_age: float, hold_s: float, full_s: float) -> float:
	if press_age >= full_s - 0.0001:          # ticks of 1/60 s add up a hair short
		return 1.0
	return clampf((press_age - hold_s) / maxf(full_s - hold_s, 0.001), 0.0, 1.0)


## The blow of a heavy let go at `charge`: the full heavy itself at 1; below that, damage and stagger on the way from the light
## blow to the heavy one, and kind and severity of the light (no guard break, no heavy's end of a Revived).
static func charged(heavy: HitInfo, light: HitInfo, charge: float) -> HitInfo:
	if charge >= 1.0:
		return heavy
	heavy.damage = lerpf(light.damage, heavy.damage, maxf(charge, 0.0))
	heavy.stagger = lerpf(light.stagger, heavy.stagger, maxf(charge, 0.0))
	heavy.kind = light.kind
	heavy.severity = light.severity
	return heavy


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
