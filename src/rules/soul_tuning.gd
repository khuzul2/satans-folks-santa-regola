class_name SoulTuning
extends Resource
## Numbers of the Cede effects and of the murder and ending hooks that SinTuning has no field for
## (game-design.md 4, 5, 6, 10, 13). Values live in content/rules/soul.tres.

# Modifiers while a Cede effect is active (1.0 = no change). Durations are in sin.tres.
@export var ire_melee_mult: float = 1.0
@export var ire_stagger_mult: float = 1.0
@export var ire_exhausted_regen_mult: float = 1.0
@export var ire_slow_regen_mult: float = 1.0
@export var ire_stamina_cost_mult: float = 1.0
@export var avarice_lockpick_mult: float = 1.0
@export var avarice_price_mult: float = 1.0
@export var pride_stagger_mult: float = 1.0
@export var pride_detection_mult: float = 1.0
@export var renunciation_speed_per_mark: float = 0.0   # speed lost per mark in the Renunciation

# Bells at which a victim discovers an Avarice theft or a humbled person complains.
@export var discovery_bells: Array[int] = []           # Enums.Bell
@export var discovery_witnesses: int = 1

# Murder bookkeeping.
@export var player_id: StringName = &"player"
@export var murder_factions: Array[int] = []           # Enums.Faction whose death is murder
@export var key_cast: Array[StringName] = []
@export var murder_deed: StringName = &"deed_murder"
@export var murder_key_deed: StringName = &"deed_murder_key"
@export var murder_child_deed: StringName = &"deed_murder_child"
@export var truth_deed: StringName = &"deed_truth"
@export var gossip_deed: StringName = &"deed_gossip"
@export var theft_deed: StringName = &"deed_theft"
@export var persistent_deeds: Array[StringName] = []

# Obsession of a Lust victim: 1 gossips, 2 follows by day, 3 comes to the door.
@export var obsessed_max_stage: int = 3

# Ending: possible from this Shadow, and the Shadow it starts at.
@export var ending_min_shadow: int = 5
@export var ending_shadow: int = 6
