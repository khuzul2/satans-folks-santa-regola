class_name ActorDef
extends Resource
## An NPC, enemy or ambient actor (architecture.md 10). Id prefix: npc_ en_ amb_.

@export var id: StringName
@export var name_key: StringName
@export var age_group: Enums.AgeGroup = Enums.AgeGroup.ADULT
@export var can_lust: bool = false
@export var faction: Enums.Faction = Enums.Faction.VILLAGE
@export var scene: PackedScene
@export var brain: StringName = &""
@export var combat_profile: StringName = &""         # an en_ id
@export var health: float = 100.0
@export_range(0.0, 1.0) var armour: float = 0.0
@export var loot: Array[StringName] = []             # item ids
@export var schedule_id: StringName = &""
@export var voice_id: StringName = &""
