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
@export var slit_m: float = 0.0                            # > 0: its thrust (or point) leaves a slit this long, the blade's width
@export var slit_half_m: float = 0.0045                    # ... and half this wide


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
	var thrown: Array[StringName] = [&"wpn_throwing_knife", &"proj_throwing_knife"]
	var out: Array[ExactWoundClass] = [
		# a tine is 9 to 14 mm across and tears its hole a little wider, to be read at arm's length of the haft: each leaves its own
		make(&"tines", ExactWound.Kind.STAB, 0, fork, Vector2.ZERO, Vector2(0.0064, 0.0086), Vector2(0.8, 1.0), 1.0, true),
		# as long as the axe's edge, and gaping
		make(&"chop", ExactWound.Kind.GASH, 0, axe, Vector2(0.098, 0.108), Vector2(0.010, 0.0125), Vector2(0.85, 1.0), 1.2),
		make(&"thrown_knife", ExactWound.Kind.STAB, 0, thrown, Vector2.ZERO, Vector2(0.008, 0.010), Vector2(0.8, 1.0)),
		make(&"knife", ExactWound.Kind.GASH, Enums.TAG_SLASH | CombatRules.TAG_KNIFE, none, Vector2(0.06, 0.11),
				Vector2(0.004, 0.008), Vector2(0.2, 0.6), 0.7),
		make(&"slash", ExactWound.Kind.GASH, Enums.TAG_SLASH, none, Vector2(0.14, 0.30), Vector2(0.005, 0.016), Vector2(0.15, 1.0)),
		make(&"pierce", ExactWound.Kind.STAB, Enums.TAG_PIERCE, none, Vector2.ZERO, Vector2(0.011, 0.015), Vector2(0.8, 1.0)),
		make(&"crush", ExactWound.Kind.CRUSH, Enums.TAG_BLUNT, none, Vector2.ZERO, Vector2(0.054, 0.068), Vector2(0.4, 1.0), 0.35),
	]
	out[2].slit_m = 0.036
	out[3].slit_m = 0.036
	out[3].slit_half_m = 0.0052
	out[4].slit_m = 0.056
	out[4].slit_half_m = 0.0062
	return out
