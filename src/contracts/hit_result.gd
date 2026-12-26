class_name HitResult
extends RefCounted
## The answer of CombatRules.resolve() (architecture.md 5.4).

var outcome: Enums.HitOutcome = Enums.HitOutcome.HIT
var reaction: Enums.Reaction = Enums.Reaction.NONE
var stagger_s: float = 0.0
var damage_dealt: float = 0.0
var severity: int = 0             # after blocking; 0 = no wound
var points_max: int = -1          # the wound points this blow may take the target to at most (a wave's cap); -1 = no limit
var stamina_cost: float = 0.0     # paid by a blocking defender
var guard_damage: float = 0.0
var part: Enums.BodyPart = Enums.BodyPart.TORSO
var part_disabled: bool = false
var wants_sever: bool = false     # CombatRules asks; DismemberGuard decides
var killed: bool = false
