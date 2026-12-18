class_name CombatTuning
extends Resource
## Combat numbers (game-design.md 8.2, 8.3). Values live in content/rules/combat.tres.

@export var stamina_max: float = 0.0
@export var stamina_regen_per_s: float = 0.0
@export var stamina_regen_delay_s: float = 0.0
@export var winded_s: float = 0.0
@export var parry_window_s: float = 0.0
@export var parry_window_arming_sword_s: float = 0.0
@export var parry_stamina: float = 0.0
@export var parry_stagger_s: float = 0.0
@export var riposte_multiplier: float = 0.0
@export var ire_damage_multiplier: float = 0.0
@export var backstab_knife: float = 0.0
@export var backstab_melee: float = 0.0
@export var backstab_avarice: float = 0.0
@export var head_multiplier: float = 0.0
@export var head_stun_s: float = 0.0
@export var arm_disarm_damage: float = 0.0
@export var leg_slow_damage: float = 0.0
@export var leg_knockdown_damage: float = 0.0
@export var sever_limb_damage: float = 0.0
@export var sever_limb_damage_falchion: float = 0.0
@export var stagger_light: float = 0.0
@export var stagger_heavy: float = 0.0
@export var stagger_shove: float = 0.0
@export var stagger_bolt: float = 0.0
@export var stagger_blunt_multiplier: float = 0.0
@export var poise_default: float = 0.0
@export var poise_large: float = 0.0
@export var poise_regen_per_s: float = 0.0
@export var stagger_duration_s: float = 0.0
@export var npc_vs_npc_severity_damage: float = 0.0
@export var block_stamina_per_severity: float = 0.0
@export var guard_per_severity: float = 0.0
@export var fire_damage_per_s: float = 0.0
@export var fire_plague_multiplier: float = 0.0
@export var bleed_damage_per_s: float = 0.0
@export var bleed_duration_s: float = 0.0
@export var in_combat_window_s: float = 0.0
@export var wound_points_max: int = 0
@export var wound_grievous_from: int = 0
@export var wound_after_bandage: int = 0
@export var glancing_fade_s: float = 0.0
@export var bleed_out_s: float = 0.0
@export var bandage_s: float = 0.0
@export var bandage_walk_speed: float = 0.0
