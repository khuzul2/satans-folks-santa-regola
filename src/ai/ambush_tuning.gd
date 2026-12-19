class_name AmbushTuning
extends Resource
## The numbers of a night ambush in the combat yard (game-design.md 8.8, "Hordes in combat"; M2-18). Lives in
## content/rules/ambush_tuning.tres. Nothing here is code: the director, the coordinator and the player's multi-hit read it.

const PATH: String = "res://content/rules/ambush_tuning.tres"

@export_group("Tokens")
@export var fodder_pool: int = 4                     # melee tokens of the fodder tier, separate from the 2 melee and 1 ranged of 8.6
@export_group("Wave")
@export var fodder_actor: StringName = &"en_fodder_proto"
@export var elite_actor: StringName = &"en_elite_proto"
@export var fodder_min: int = 8
@export var fodder_max: int = 14
@export var elite_min: int = 1
@export var elite_max: int = 2
@export var alive_max: int = 16                      # wave actors alive at once
@export var bursts_min: int = 2
@export var bursts_max: int = 3
@export var burst_span_s: float = 10.0               # first burst to last
@export var spawn_min_m: float = 25.0                # from the player; clamped to what the yard allows
@export var spawn_max_m: float = 40.0
@export var spawn_fallback_min_m: float = 16.0       # when the yard has no spot as far as spawn_min_m
@export var edge_inset_m: float = 2.0                # spawns keep this far from the yard walls
@export var yard_min_x: float = -19.4
@export var yard_max_x: float = 19.4
@export var yard_min_z: float = -14.0
@export var yard_max_z: float = 19.4
@export var cluster_radius_m: float = 3.0            # a burst stands scattered in a ring this wide
@export var cluster_gap_m: float = 1.3
@export var first_wave_fodder_scale: float = 1.0     # the first meeting with a wave type (8.8): a smaller wave
@export_group("Tell")
@export var tell_s: float = 12.0                     # prototype 10 to 15 s (GD 20 to 60 s)
@export var tell_moan_every_s: float = 2.6
@export var tell_moan_start_m: float = 38.0          # the first moan comes from this far, the last from tell_moan_end_m
@export var tell_moan_end_m: float = 20.0
@export var tell_moan_pitch: float = 0.62            # the pain cue pitched down
@export var tell_moan_db: float = -4.0
@export var tell_fog_in_s: float = 5.0               # the fog rolls in over this long
@export var subtitle_s: float = 3.2
@export_group("Multi-hit")
@export var light_cleave: int = 2                    # fodder one light swing may hit
@export var weapon_cleave: Dictionary[StringName, int] = {&"wpn_sword": 3}   # the arming sword (the longsword of the design)
@export var heavy_cleave_bonus: int = 1              # a heavy swing hits this many more
@export var shove_line_m: float = 2.5                # a shove knocks fodder down in a line this long
@export var shove_line_half_width_m: float = 0.75


static func load_default() -> AmbushTuning:
	return load(PATH) as AmbushTuning


## Fodder one swing of `weapon_id` may hit: the weapon's number, plus the bonus for a heavy.
func cleave_for(weapon_id: StringName, heavy: bool) -> int:
	var n: int = weapon_cleave[weapon_id] if weapon_cleave.has(weapon_id) else light_cleave
	return n + (heavy_cleave_bonus if heavy else 0)
