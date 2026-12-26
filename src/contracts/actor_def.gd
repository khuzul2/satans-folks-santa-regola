class_name ActorDef
extends Resource
## An NPC, enemy or ambient actor (architecture.md 10). Id prefix: npc_ en_ amb_.

@export var id: StringName
@export var name_key: StringName
@export var age_group: Enums.AgeGroup = Enums.AgeGroup.ADULT
@export var age_years: int = 0                       # 0 = unknown; when set, under 17 <=> age_group CHILD (ChildRules)
@export var infant: bool = false                     # a CHILD in arms or a cradle: never harmed, whatever the setting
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
# Combat profile fields (en_ ids; also usable by npc_ that fight)
@export var severity: int = 0                        # how grave killing/hurting this actor is for deeds
@export var resist_tags: int = 0                     # Enums.TAG_* bits it resists
@export var weak_tags: int = 0                       # Enums.TAG_* bits it is weak to
@export var poise_max: float = 0.0                   # stagger threshold
@export var weapon_id: StringName = &""              # WeaponDef id it wields
@export var from_shadow: int = 0                     # Shadow level from which it appears
@export var aggression_on_blood: float = 0.0         # aggression added per second of player blood
