class_name FightManner
extends Resource
## One way of fighting (game-design.md 8.6): how a body moves about the player and which tricks it plays. It changes an
## ArchetypeDef's pace and choice, never its health or damage. The chances of the special moves are scaled by
## DifficultyDef.manners_boldness. Files: content/actors/manners/; an ArchetypeDef lists the ones its bodies are dealt.

const DEFAULT_SWAY_M: float = 0.3      # a body with no manner sways this far

@export var id: StringName
@export_group("Numbers on the archetype")
@export var heavy_weight_mult: float = 1.0      # on the weight of HEAVY attacks
@export var ring_add_m: float = 0.0             # waits this much farther out (or nearer) than the archetype's circle
@export var ring_speed_mult: float = 1.0
@export var sway_m: float = 0.3                 # sways in and out this far while it waits
@export var cooldown_mult: float = 1.0
@export var recover_mult: float = 1.0           # the open time after a blow
@export var combo_add: float = 0.0
@export var eagerness: float = 1.0              # share of the chances to strike it takes when nothing invites it
@export_group("Stalker: round to the back, one blow, away again")
@export var flank_deg: float = 0.0              # waits this far off the player's facing instead of its place in the ring (0 = in the ring)
@export var leave_chance: float = 0.0           # after a blow it steps back out of reach, facing the player
@export var step_back_s: float = 1.0
@export_group("Duellist: answers a swing")
@export var punish_chance: float = 0.0          # strikes while the player recovers from a swing
@export var punish_extra_m: float = 1.2         # ...from this far beyond its engage range
@export_group("Rusher: runs in and strikes at the end of the run")
@export var rush_chance: float = 0.0
@export var rush_min_m: float = 4.0
@export var rush_max_m: float = 7.0
@export var rush_speed_mult: float = 1.3
@export var rush_start_m: float = 1.8           # the windup begins this far before the engage range, still running
@export var rush_lunge_mps: float = 3.0         # carried on through the hit window
@export_group("Feinter")
@export var feint_chance: float = 0.0           # breaks a windup off before its top, steps aside and strikes for real
@export var feint_step_s: float = 0.3
@export var delay_chance: float = 0.0           # holds the top of a windup longer...
@export var delay_max_s: float = 0.0            # ...by up to this
@export_group("Waverer: strikes when not watched")
@export var waver: bool = false                 # takes every chance while the player looks away or at another; steps back when stared at
@export var watched_deg: float = 25.0
@export var away_deg: float = 60.0
@export var shy_m: float = 2.8
@export_group("The horde (FodderBrain)")
@export var hang_s: float = 0.0                 # hangs back this long before it first comes on
@export var sprint_mult: float = 1.0            # on the distance from which it sprints
@export var paired: bool = false                # comes side by side with another of the pair
