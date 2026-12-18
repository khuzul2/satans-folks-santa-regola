class_name WeaponDef
extends Resource
## A weapon or shield (architecture.md 10). Ids: wpn_ shd_. No scale: meshes are already in metres.

@export var id: StringName
@export var name_key: StringName
@export_range(1, 2) var hands: int = 1
@export var reach: float = 1.0                       # metres
@export var damage_light: float = 10.0
@export var damage_heavy: float = 20.0
@export_range(0.0, 1.0) var armour_pierce: float = 0.0
@export var tags: int = Enums.TAG_SLASH              # Enums.TAG_* bits
@export var is_shield: bool = false
@export var parry_window_s: float = 0.18
@export var move_ids: Array[StringName] = []         # MoveDef ids
@export var model: PackedScene
