class_name AudioTuning
extends Resource
## Every audio balance number (art-direction.md 11): mix tables, fades, bells, steps, drone. Loaded from
## res://content/audio/audio_tuning.tres. dB values are offsets from the file level (beds are -30 LUFS files).

const PATH: String = "res://content/audio/audio_tuning.tres"

@export_group("Fades and pool")
@export var silent_db: float = -80.0
@export var crossfade_s: float = 6.0                 # a layer fades in or out (equal-power) over this long
@export var fade_db_per_s: float = 6.0               # a present layer glides to a new level (rain, roof) at this speed
@export var pool_size: int = 16                      # 3D one-shot players, allocated once
@export var unit_size_ratio: float = 0.25            # AudioStreamPlayer3D.unit_size = max_distance * ratio

@export_group("Ambience mix")
@export var mix_dawn: Dictionary[StringName, float] = {}
@export var mix_day: Dictionary[StringName, float] = {}
@export var mix_dusk: Dictionary[StringName, float] = {}
@export var mix_night: Dictionary[StringName, float] = {}
@export var weather_base_cut_db: Array[float] = [0.0, -3.0, -6.0, -12.0]     # by Enums.Weather: all phase beds
@export var weather_layers_fog: Dictionary[StringName, float] = {}
@export var weather_layers_rain: Dictionary[StringName, float] = {}          # `cue_bed_rain` = roof or ground
@export var weather_layers_storm: Dictionary[StringName, float] = {}
@export var weather_layers_drizzle: Dictionary[StringName, float] = {}       # soft rain under the dry-day beds
@export var indoor_cut_db: float = -14.0             # beds heard through walls
@export var indoor_rain_roof_db: float = 0.0

@export_group("Accents (crow, dog)")
@export var crow_interval_s: Vector2 = Vector2(25.0, 70.0)
@export var dog_interval_s: Vector2 = Vector2(60.0, 150.0)
@export var accent_distance_m: Vector2 = Vector2(18.0, 45.0)

@export_group("Shadow drone")
@export var drone_sum_db: float = 0.0                # offset of the stacked sum from the stems' -30 LUFS
@export var rumble_min_shadow: int = 3
@export var rumble_db: float = -6.0
@export var max_shadow: int = 6

@export_group("Bells")
@export var bell_strokes: Array[int] = [3, 5, 3, 7, 4, 1]       # by Enums.Bell: Prime Mass Sext Vespers Compline Midnight
@export var stroke_interval_s: float = 3.5
@export var bell_position: Vector3 = Vector3(-6.1, 17.1, -41.0)   # the bell in the church tower
@export_subgroup("All Souls")
@export var knell_hour: float = 9.25                 # after Mass (08:00 to 09:00), well before Sext
@export var knell_latest_hour: float = 11.5          # a clock that leaves the window cuts the tolling off
@export var knell_strokes: int = 9                   # single slow strokes, once
@export var knell_interval_s: float = 6.0
@export var knell_max_step_h: float = 0.1            # a longer step of the clock is a jump: it rings nothing

@export_group("Footsteps")
@export var step_db_crouch: float = -9.0
@export var step_db_walk: float = 0.0
@export var step_db_sprint: float = 3.0

@export_group("Combat")
@export var combat_volume_jitter_db: float = 1.5        # each combat one-shot is +-this louder or quieter
@export var combat_flat_voices: int = 6                 # non-positional players (heartbeat, bandage, Ire)
@export var duck_ambience_db: float = -9.0              # under combat: beds
@export var duck_bells_db: float = -12.0                # under combat: the bell
@export var duck_drone_db: float = -3.0                 # under combat: the Shadow drone
@export var duck_attack_db_per_s: float = 30.0          # the mix sinks fast when a fight starts
@export var duck_release_db_per_s: float = 4.0          # and returns slowly
@export var combat_release_hold_s: float = 1.5          # the ducks stay this long after set_combat(false)
@export var combat_timeout_s: float = 8.0               # combat_ping() keeps "in combat" this long (game-design.md 8.2)
@export var heartbeat_interval_s: float = 1.05          # Grievous
@export_subgroup("Occlusion")
@export var occlusion_max_walls: int = 3
@export var occlusion_db: Array[float] = [0.0, -5.0, -9.0, -14.0]          # by walls between sound and listener
@export var occlusion_cutoff_hz: Array[float] = [5000.0, 2200.0, 900.0, 450.0]
@export var occlusion_min_distance_m: float = 1.5       # closer than this nothing is in the way
@export var occlusion_max_distance_m: float = 80.0      # farther sounds are not traced (cost); distance filters them anyway
