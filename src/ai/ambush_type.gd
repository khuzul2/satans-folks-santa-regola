class_name AmbushType
extends Resource
## One kind of night ambush (game-design.md 8.8): who comes, how it announces itself (the tell), and the numbers that differ from the
## base wave. Lives as a sub-resource of content/rules/ambush_tuning.tres. A number of -1 means "the base value of AmbushTuning".

enum Tell { MOAN, EYES, TORCHES, BELL, CROWS, CANDLES, LIGHTS }

@export var id: StringName = &"struck"
@export var name_key: StringName = &"FIGHT_AMBUSH"
@export var tell: Tell = Tell.MOAN
@export_group("Who")
@export var fodder_actor: StringName = &"en_struck"
@export var elite_actor: StringName = &"en_elite_proto"
@export var fodder_min: int = -1                      # the total of the wave's fodder (two bursts and the stragglers)
@export var fodder_max: int = -1
@export var elite_min: int = -1
@export var elite_max: int = -1
@export var burst_fodder_min: int = -1
@export var burst_fodder_max: int = -1
@export var straggler_min: int = -1
@export var straggler_max: int = -1
@export var alive_max: int = -1
@export var bursts_min: int = -1                       # bursts: all but the last come in burst_fodder_min..max, the last in straggler_min..max
@export var bursts_max: int = -1
@export var burst_gap_min_s: float = -1.0              # first burst to the second (-1 = the pool's own)
@export var burst_gap_max_s: float = -1.0
@export var straggler_delay_s: float = -1.0            # last burst to the stragglers
@export var controller: StringName = &""               # P3-F: the type's own rules (WaveController.create): straw, penitents, mob, sisters
@export var elite_burst: int = 1                       # the burst the elites come in (the sisters come in the first)
@export var rises: bool = false                        # the bodies come up out of the ground (the Revived)
@export var spawn_min_m: float = -1.0                  # how far from the player the gates are (-1 = the base's); the Revived rise near
@export var spawn_max_m: float = -1.0
@export_group("Stages")
@export var pre_stages: Array[AmbushStage] = []        # before the first burst; empty = one tell stage of tell_s
@export var post_stages: Array[AmbushStage] = []       # after the fight; empty = the mist thins out
@export_group("Tell")
@export var tell_s: float = -1.0
@export var subtitle_open: StringName = &"SUB_MOANING_MIST"
@export var subtitle_close: StringName = &"SUB_SHUFFLING_NEAR"
@export var tell_every_s: float = -1.0                 # the tell's sound, every so many seconds (a moan, a whisper, a bell)
@export var tell_start_m: float = -1.0                 # the first sound comes from this far, the last from tell_end_m
@export var tell_end_m: float = -1.0
@export var tell_cue: StringName = &"ambush_moan"
@export var tell_cue_db: float = 0.0
@export var tell_unit_m: float = 0.0                   # 0 = the pool's own (a quarter of the cue's max distance)
@export var tell_cue2: StringName = &""                # a second voice of the tell (the Revived: the spade under the bell), "" = none
@export var tell_cue2_every_s: float = 3.0
@export var tell_cue2_db: float = 0.0
@export var tell_cue2_at_marks: bool = true            # it comes from the marks (the graves, the torches) instead of the bearing of the wave
@export var tell_mark_min_m: float = -1.0             # -1 = the base's mark_min_m: Red Eyes' eyes stand 20 m out at the least
@export var tell_visuals: int = 6                      # eyes, torches: how many marks there are at the end of the tell
@export var tell_visual_gap_m: float = 5.0             # spread of the marks: this far apart, at the least
@export_group("Mist")
@export var mist_color: Color = Color(0.62, 0.66, 0.72, 1.0)
@export var mist_density: float = -1.0                 # -1 = the base density; the sulphur haze of the shades is thicker and yellow
@export var mist_emission: float = -1.0
