class_name ExactWoundClass
extends Resource
## What one class of weapon leaves on a body (exact cuts): the kind of wound and its sizes. A weapon gets the first class
## that names it in `weapon_ids`, else the first whose `tags` it carries all of (ExactCuts.class_for). Lengths are of a
## gash, along the skin; `half_width` is half the opening of a gash, the radius of a puncture, or the radius of a crushed
## patch. Each range goes from a glancing blow to one of ExactCuts.gash_damage_full or more.

@export var id: StringName = &""
@export var tags: int = 0                                  # Enums.TAG_* / CombatRules.TAG_* bits a weapon must all carry (0: by id only)
@export var weapon_ids: Array[StringName] = []             # named outright (where no tag tells the weapon from another)
@export var kind: ExactWound.Kind = ExactWound.Kind.GASH
@export var length_m: Vector2 = Vector2(0.14, 0.30)
@export var half_width_m: Vector2 = Vector2(0.005, 0.016)
@export var depth: Vector2 = Vector2(0.15, 1.0)
@export var tines: bool = false                            # one puncture per point of the weapon's drawn model
@export var blood: float = 1.0                             # x the spray of the blow


static func make(class_id: StringName, wound_kind: ExactWound.Kind, class_tags: int, ids: Array[StringName], lengths: Vector2,
		half_widths: Vector2, depths: Vector2, spray: float = 1.0, per_tine: bool = false) -> ExactWoundClass:
	var out: ExactWoundClass = ExactWoundClass.new()
	out.id = class_id
	out.kind = wound_kind
	out.tags = class_tags
	out.weapon_ids = ids
	out.length_m = lengths
	out.half_width_m = half_widths
	out.depth = depths
	out.blood = spray
	out.tines = per_tine
	return out


## The default table, first match wins.
static func defaults() -> Array[ExactWoundClass]:
	var none: Array[StringName] = []
	var fork: Array[StringName] = [&"wpn_pitchfork"]
	var axe: Array[StringName] = [&"wpn_handaxe"]
	return [
		make(&"tines", ExactWound.Kind.STAB, 0, fork, Vector2.ZERO, Vector2(0.010, 0.013), Vector2(0.8, 1.0), 1.0, true),
		make(&"chop", ExactWound.Kind.GASH, 0, axe, Vector2(0.09, 0.14), Vector2(0.012, 0.020), Vector2(0.8, 1.0), 1.2),
		make(&"knife", ExactWound.Kind.GASH, Enums.TAG_SLASH | CombatRules.TAG_KNIFE, none, Vector2(0.06, 0.11),
				Vector2(0.004, 0.008), Vector2(0.2, 0.6), 0.7),
		make(&"slash", ExactWound.Kind.GASH, Enums.TAG_SLASH, none, Vector2(0.14, 0.30), Vector2(0.005, 0.016), Vector2(0.15, 1.0)),
		make(&"pierce", ExactWound.Kind.STAB, Enums.TAG_PIERCE, none, Vector2.ZERO, Vector2(0.011, 0.015), Vector2(0.8, 1.0)),
		make(&"crush", ExactWound.Kind.CRUSH, Enums.TAG_BLUNT, none, Vector2.ZERO, Vector2(0.038, 0.060), Vector2(0.4, 1.0), 0.35),
	]
