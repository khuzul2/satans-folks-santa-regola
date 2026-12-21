class_name CombatCues
extends RefCounted
## Maps what the player's combat does to the real cue ids of content/audio/COMBAT_CUES.md. Every id this class can return
## is listed in all_ids(); a test proves that each exists in content.

const WEAPON_CLASS: Dictionary[StringName, String] = {
	&"wpn_knife": "knife", &"wpn_throwing_knife": "knife", &"wpn_pitchfork": "pole", &"wpn_club": "club", &"wpn_hammer": "club",
	&"wpn_handaxe": "axe", &"wpn_halberd": "pole", &"wpn_sword": "sword", &"wpn_falchion": "sword", &"wpn_longsword": "sword",
}
const CLASSES: Array[String] = ["knife", "pole", "club", "axe", "sword"]
const BLOCK: StringName = &"block"
const PARRY: StringName = &"parry_ring"
const SHOVE: StringName = &"shove"
const DODGE: StringName = &"dodge"
const BODY_FALL: StringName = &"body_fall"
const HIT_SHIELD_WOOD: StringName = &"hit_shield_wood"
const HIT_SHIELD_METAL: StringName = &"hit_shield_metal"
const SURFACES: Array[StringName] = [&"flesh", &"bone", &"wood", &"stone", &"metal", &"shield_wood", &"shield_metal"]


static func weapon_class(weapon: WeaponDef) -> String:
	if weapon != null and WEAPON_CLASS.has(weapon.id):
		return WEAPON_CLASS[weapon.id]
	if weapon != null and (weapon.tags & Enums.TAG_BLUNT) != 0:
		return "club"
	return "sword"


const WEAPON_HITS: Array[StringName] = [&"hit_knife", &"hit_club", &"hit_axe", &"hit_sword", &"hit_pole"]   # P3-D: each weapon's own voice on a body (MeleeProfile.hit_cue)


static func swing(weapon: WeaponDef, heavy: bool) -> StringName:
	return StringName("swing_%s_%s" % [weapon_class(weapon), "heavy" if heavy else "light"])


## `surface`: HitZone.surface (flesh, bone, wood, stone, metal, shield_wood, shield_metal).
static func hit(surface: StringName, tags: int) -> StringName:
	match surface:
		&"flesh":
			return &"hit_flesh_blunt" if (tags & Enums.TAG_BLUNT) != 0 else &"hit_flesh_blade"
		&"bone":
			return &"hit_bone"
		&"stone":
			return &"hit_stone"
		&"metal":
			return &"hit_metal"
		&"shield_wood":
			return HIT_SHIELD_WOOD
		&"shield_metal":
			return HIT_SHIELD_METAL
		_:
			return &"hit_wood"


static func all_ids() -> Array[StringName]:
	var out: Array[StringName] = [BLOCK, PARRY, SHOVE, DODGE, BODY_FALL, HIT_SHIELD_WOOD, HIT_SHIELD_METAL]
	out.append_array(WEAPON_HITS)
	for c: String in CLASSES:
		for kind: String in ["light", "heavy"]:
			out.append(StringName("swing_%s_%s" % [c, kind]))
	for surface: StringName in SURFACES:
		out.append(hit(surface, 0))
		out.append(hit(surface, Enums.TAG_BLUNT))
	return out
