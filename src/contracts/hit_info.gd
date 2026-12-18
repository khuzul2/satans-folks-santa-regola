class_name HitInfo
extends RefCounted
## What an attack is, before the defender answers (architecture.md 5.4).

var attacker_id: StringName = &""
var attacker_faction: Enums.Faction = Enums.Faction.VILLAGE
var move_id: StringName = &""
var kind: Enums.MoveKind = Enums.MoveKind.LIGHT
var damage: float = 0.0           # weapon damage x MoveDef.damage_scale x multipliers
var armour_pierce: float = 0.0    # 0 to 1
var stagger: float = 0.0          # 0 to 100
var severity: int = 1             # 1 to 3, used only against the player
var tags: int = 0                 # Enums.TAG_* bits
var part: Enums.BodyPart = Enums.BodyPart.TORSO
var point: Vector3 = Vector3.ZERO
var direction: Vector3 = Vector3.ZERO
var is_ire: bool = false
var from_behind: bool = false
