class_name VillageFlockTuning
extends Resource
## The village flock (VillageFlock; game-design.md 3: 4 goats and 6 sheep). Values live in content/rules/flock.tres.
## Metres, real seconds, in-game hours.

const PATH: String = "res://content/rules/flock.tres"

@export var flock_present: bool = true          # off: a village without animals
@export var species: Array[FlockSpecies] = []

@export_group("Day")
@export var place_prefix: String = ""           # the places of the herd legs of the schedules
@export var fold_prefix: String = ""            # ...of which these are the fold
@export var herd_activity: StringName = &""
@export var rear_lag_s: float = 0.0             # the second herder sets out this long after the first: the flock goes between them
@export var lead_gap_m: float = 0.0             # the first animal walks this far behind the herder ahead
@export var column_gap_m: float = 0.0           # ...each further one this much behind it
@export var column_side_m: float = 0.0
@export var night_from_hour: float = 0.0        # lies down from this hour...
@export var night_until_hour: float = 0.0       # ...to this one
@export var fold_roam: float = 1.0              # share of `roam_m` in the fold
@export var rule_spread_m: float = 0.0          # between animals where the rule alone places them (far away)

@export_group("Going")
@export var body_m: float = 0.0                 # the player this near the flock: bodies
@export var drop_m: float = 0.0                 # ...taken away beyond this
@export var think_ticks: int = 1                # an animal makes up its mind this often
@export var far_m: float = 0.0                  # farther than this from the player...
@export var anim_near_ticks: int = 1            # ...the pose is moved on this often, nearer
@export var anim_far_ticks: int = 1
@export var apart_m: float = 0.0                # animals keep this far from each other
@export var player_apart_m: float = 0.0         # ...and step aside from the player and the herders this near
@export var turn_rate_deg: float = 0.0
@export var graze_s: Vector2 = Vector2.ZERO
@export var look_s: Vector2 = Vector2.ZERO
@export var lie_s: Vector2 = Vector2.ZERO
@export var step_m: float = 0.0                 # one steps on this far while grazing
@export var lie_chance: float = 0.0             # by day
@export var look_chance: float = 0.0
@export var bleat_chance: float = 0.0           # when one looks up or starts to graze
@export var night_stir_s: Vector2 = Vector2.ZERO   # after the night they get up one by one, this long after

@export_group("Ground")
@export var cell_m: float = 0.5                 # the ground is asked once per cell of this size and remembered
@export var cells_per_tick: int = 1
@export var clear_radius_m: float = 0.0         # nothing solid this near a cell's middle
@export var roof_m: float = 0.0                 # nothing over it up to this height (indoors, under a roof)
@export var stuck_s: float = 0.0                # no headway this long: by the navigation mesh

@export_group("Fright")
@export var run_speed_mps: float = 0.0          # the player faster than this is running
@export var run_scare_m: float = 0.0
@export var noise_min_m: float = 0.0            # a noise that carries this far frightens...
@export var noise_scare_m: float = 0.0          # ...a flock this near to it
@export var shot_scare_m: float = 0.0           # the player's bow or crossbow this near
@export var torch_scare_m: float = 0.0
@export var hostile_scare_m: float = 0.0        # a wolf, or anybody fighting
@export var flee_m: float = 0.0
@export var flee_s: float = 0.0
@export var halt_s: float = 0.0                 # then they stand and look back
@export var gather_s: float = 0.0               # ...and are gathered again
@export var leash_m: float = 0.0                # no flight leads farther from the flock's ground

@export_group("Herders")
@export var herd_ring_m: float = 0.0            # they stand or walk round the flock this far from its middle
@export var post_s: Vector2 = Vector2.ZERO      # ...and change place this often
@export var stray_m: float = 0.0                # one farther from the middle than this is turned back
@export var rest_chance: float = 0.0
@export var set_out_s: float = 0.0              # this long before a drive, plus the walk, they head for where its way begins
@export var rest_acts: Array[StringName] = []   # what a herder does resting at a post (logical clips)
@export var stand_acts: Array[StringName] = []
