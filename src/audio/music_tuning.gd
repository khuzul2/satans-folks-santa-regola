class_name MusicTuning
extends Resource
## Every number of the MusicDirector (art-direction.md 11): fades, levels, hours, distances. Loaded from
## res://content/audio/music_tuning.tres. Per-track mix levels are in content/audio/music_table.json.

const PATH: String = "res://content/audio/music_tuning.tres"

@export_group("Fades")
@export var min_fade_s: float = 0.03              # no start, stop or change is faster than this
@export var fade_s: float = 3.0                   # one score gives way to the next
@export var sin_fade_s: float = 0.4               # ...but a sin takes over at once
@export var sin_in_s: float = 0.05
@export var collapse_fade_s: float = 0.06         # a sin effect cut short: jump to the collapse
@export var silence_fade_s: float = 1.0           # bleeding out, a child's death
@export var shadow_fade_s: float = 6.0            # a Shadow layer comes or goes
@export var shadow_duck_fade_s: float = 2.5
@export var pause_out_s: float = 0.3
@export var pause_in_s: float = 0.3
@export var theme_delay_s: float = 1.5
@export var theme_fade_in_s: float = 3.0
@export var theme_fade_out_s: float = 0.6
@export var theme_db: float = -8.0
@export var unload_after_s: float = 90.0          # a stream nobody played for this long is let go

@export_group("Shadow bed")
@export var shadow_under_score_db: float = -6.0   # how far the bed sinks under any score
@export var shadow_core_low_db: float = -8.0      # layer 6 (core drums) at Shadow 5

@export_group("South road and village")
@export var road_delay_s: float = 4.0
@export var village_radius_m: float = 42.0        # about the square (0, 0)
@export var village_cooldown_s: float = 1200.0    # real seconds of silence after it
@export var village_fallen_shadow: int = 5

@export_group("Inn")
@export var inn_from_hour: float = 17.0
@export var inn_to_hour: float = 22.0
@export var ballad_from_hour: float = 19.0
@export var ballad_one_in: int = 3                # about one evening in this many
@export var inn_offset: Vector3 = Vector3(0.0, 1.5, -3.5)   # common room, in the inn's own space
@export var inn_range_m: float = 30.0
@export var inn_unit_m: float = 4.0

@export_group("Church")
@export var mass_delay_s: float = 18.0            # after the Mass bell
@export var mass_window_s: float = 60.0
@export var mass_offset: Vector3 = Vector3(0.0, 2.0, 0.0)
@export var mass_range_m: float = 34.0
@export var mass_unit_m: float = 5.0

@export_group("Dusk, dawn, sun")
@export var dusk_delay_s: float = 24.0            # the Vespers peal rings out first
@export var dusk_one_in: int = 2
@export var dawn_delay_s: float = 1.0
@export var sun_delay_s: float = 2.0              # after the Shadow stroke

@export_group("Fights")
@export var close_m: float = 12.0
@export var close_count: int = 3                  # this many close by start the music, and bring the drums
@export var drums_off_count: int = 1              # drums leave when no more than this are close...
@export var drums_off_s: float = 5.0              # ...for this long, with no elite alive
@export var drums_fade_s: float = 2.0
@export var fight_fade_in_s: float = 0.8
@export var fight_end_fade_s: float = 1.0
@export var penitent_far_m: float = 40.0
@export var penitent_near_m: float = 14.0
@export var penitent_range_m: float = 70.0
@export var penitent_unit_m: float = 12.0
@export var sister_range_m: float = 60.0
@export var sister_unit_m: float = 8.0
@export var sister_height_m: float = 1.5

@export_group("Circle, death, endings")
@export var circle_drums_after_s: float = 14.0
@export var death_delay_s: float = 2.5
@export var chant_cut_s: float = 4.0              # the Unfinished Mass: a blow silences the chant this long
@export var ending_after_sun_s: float = 2.0       # after the last sun-goes-black stroke
@export var ending_tracks: Dictionary[int, StringName] = {}    # by Enums.Ending: what plays when it begins
@export var epilogue_tracks: Dictionary[int, StringName] = {}  # by Enums.Ending: after run_ended(ENDING)

@export_group("Occlusion (positional music)")
@export var occlusion_check_s: float = 0.25
@export var occlusion_glide_db_per_s: float = 20.0
