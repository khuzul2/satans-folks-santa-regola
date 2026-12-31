class_name NightTuning
extends Resource
## Every number of the valley's night ambushes (game-design.md 8.8, studio/night/plan.md). Values live in
## content/rules/night.tres; where the design gives none they are ours and tunable.

const PATH: String = "res://content/rules/night.tres"

@export_group("How many and when")
@export var only_types: Array[StringName] = []               # empty = all; narrows which waves may come, the Mob too
@export var count_percent: Array[PackedInt32Array] = []      # row 0 = Shadow 1; column = ambushes that night, in percent
@export var max_per_night: int = 0                           # also what Shadow 6 gets
@export var reckoning_shadow: int = 0
@export var window_start_hour: float = 0.0
@export var window_end_hour: float = 0.0                     # what is left of a wave dissolves then
@export var tell_min_s: float = 0.0
@export var tell_max_s: float = 0.0                          # also the room a slot's moment leaves before its slice ends
@export var first_meeting_size: float = 0.0                  # share of the fodder the first time a type is met
@export var sin_size_per_point: float = 0.0                  # the shades and the Penitents: fodder grows by this share per point of total sin
@export var sin_size_max: float = 1.0                        # and by no more than this factor
@export var gap_s: float = 0.0                               # end of one ambush to the tell of the next
@export var miclet_gap_s: float = 0.0                        # clear of a Miclet ambush or an Inquisition fight
@export var look_s: float = 0.0                              # the director looks this often
@export var prewarm_types_max: int = 0                        # kinds of wave read ahead at most; the rest are read in their tell
@export var prewarm_hour: float = 0.0                        # from this hour the night's bodies are read ahead

@export_group("Which wave")
@export var from_shadow: Dictionary[StringName, int] = {}    # a type that is not here is never rolled (the Mob)
@export var weights: Dictionary[StringName, Dictionary] = {} # region -> {type: weight}
@export var areas: Array[NightArea] = []                     # the first that holds a point gives its region
@export var fallback_region: StringName = &""                # for every point no area holds
@export var red_eyes_anywhere_shadow: int = 0                # from here unlit is enough, without a sin at the place
@export var struck_core_shadow: int = 0                      # from here the Struck come into the village core
@export var bloody_weight: Dictionary[StringName, float] = {}
@export var loud_weight: Dictionary[StringName, float] = {}
@export var cede_weight: Dictionary[StringName, float] = {}
@export var lit_weight: Dictionary[StringName, float] = {}
@export var noise_loud_m: float = 0.0
@export var noise_window_s: float = 0.0
@export var cede_window_s: float = 0.0
@export var sin_place_m: float = 0.0
@export var sin_places_max: int = 0                          # places of sin remembered, the newest

@export_group("Places")
@export var village_centre: Vector2 = Vector2.ZERO           # the well
@export var village_radius_m: float = 0.0
@export var consecrated: Array[Vector3] = []                 # circles: x, z, radius
@export var graveyard_xz: Vector2 = Vector2.ZERO             # the Revived's side
@export var square_xz: Vector2 = Vector2.ZERO                # the Mob's side

@export_group("Ground")
@export var lamp_lit_min: float = 1.0                        # lamp light (0..1, LightProbeSampler) from which no body is set on a spot
@export var no_ground_retry_s: float = 0.0                   # a slot whose wave found no ground is tried again after this long

@export_group("Dissolve")
@export var safety_dissolve_s: float = 0.0                   # this long safe during the fight
@export var far_dissolve_s: float = 0.0                      # or this long with every enemy farther than far_dissolve_m
@export var far_dissolve_m: float = 0.0

@export_group("The Mob")
@export var mob_rest_nights: int = 0                         # nights in which the same cause calls no other
@export var mob_search_s: float = 0.0                        # it searches this long for a player indoors
