class_name DefenderState
extends RefCounted
## A value copy of a defender; CombatRules never sees a node (architecture.md 5.4).

var is_player: bool = false       # true: wound_points count, health does not
var wound_points: int = 0
var stamina: float = 100.0
var age_group: Enums.AgeGroup = Enums.AgeGroup.ADULT
var health: float = 100.0
var health_max: float = 100.0
var armour: float = 0.0           # 0 to 1
var poise: float = 100.0          # 0 to 100; at 0 the actor staggers
var part_damage: Dictionary[Enums.BodyPart, float] = {}   # summed per limb
var blocking: bool = false
var block_age_s: float = 0.0      # seconds since block was pressed, for parries
var parry_window_s: float = 0.18  # 0.18, or 0.22 with the arming sword
var guard: float = 0.0            # 0 = no shield or shield knocked aside
var invulnerable: bool = false    # dodge frames
var resist_tags: int = 0
var weak_tags: int = 0
