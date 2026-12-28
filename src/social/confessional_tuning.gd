class_name ConfessionalTuning
extends Resource
## Numbers of the confessional and of Mass (content/rules/confessional.tres; studio/talk/plan.md step 6).

const PATH: String = "res://content/rules/confessional.tres"

# who comes
@export var nobody_from_hour: float = 8.0       # Mass hours: nobody comes
@export var nobody_until_hour: float = 9.25
@export var day_from_hour: float = 5.0          # day; outside these hours it is night
@export var day_until_hour: float = 20.0
@export var priest_wait_s: float = 12.0         # real seconds
@export var guest_wait_s: float = 16.0
@export var unholy_wait_s: float = 25.0
@export var crime_near_m: float = 12.0          # the priest does not come from this near the last seen crime
@export var crime_fresh_h: float = 24.0         # ...for this long
@export var thrown_out_m: float = 4.0           # a hostile this near throws the player out
# what is heard and seen
@export var steps_before_s: float = 4.0         # steps on stone in the last seconds of the wait
@export var step_every_s: float = 0.9
@export var shutter_before_s: float = 1.0
@export var breath_before_s: float = 5.0        # the Unholy's one breath
@export var breath_db: float = -14.0            # under the cue's own loudness
@export var curtain_slow_s: float = 1.5         # the curtain after the Unholy
@export var eyes_apart_m: float = 0.056         # the two points behind the lattice
@export var sign_s: float = 2.8                 # how long the flames lean
# kinds of deeds
@export var deeds: Dictionary[StringName, Array] = {}           # kind -> deed ids
@export var rumour_kinds: Dictionary[StringName, StringName] = {}   # a rumour whose kind is not that of its deeds
@export var unburden_sins: Dictionary[StringName, int] = {}     # kind -> Enums.Sin that rises
@export var murder_deeds: Array[StringName] = []                # whose victims' unfound bodies are evidence
# by morning
@export var smith_pennies: int = 6
@export var flour_standing: int = -25           # hundredths
# Mass
@export var mass_from_hour: float = 8.0
@export var mass_to_hour: float = 9.0
@export var mass_near_m: float = 14.0           # of the church door
@export var mass_share: float = 0.8             # of the hour
@export var mass_jump_h: float = 0.1            # the clock moved more than this at once: not heard
@export var mass_trait_m: float = 2.0           # how near the others stand: a trait seen from there is exposed
@export var mass_standing: int = 10             # hundredths, when the last Mass owed has been heard
