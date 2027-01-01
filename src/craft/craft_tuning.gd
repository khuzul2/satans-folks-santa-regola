class_name CraftTuning
extends Resource
## The numbers of the potions (studio/craft/plan.md section 1), in content/rules/craft.tres. The bench (CR-2) reads the three
## steps of a brew: grind_*, heat_*, pour_*.

const PATH: String = "res://content/rules/craft.tres"

@export_group("Using")
@export var use_s: float = 2.0                           # both hands, in the world
@export var weak_share: float = 0.5                      # a weak thing: this share of the hits, the shots and the time
@export var coat_ranged_shots: int = 5                   # a bow, a crossbow or throwing knives, whatever the paste
@export var coat_tags: Dictionary[StringName, int] = {}  # item id -> the HitInfo tag its coating adds
@export var dress_max_tier: int = 3                      # Enums.WoundTier: a poultice reaches up to this
@export var dress_weak_max_tier: int = 2                 # ...a weak one only up to this
@export var tincture_band: float = 0.2                   # added to the temptation band (share of the needle's track)
@export_group("Hemlock")
@export var hemlock_slow_hits: int = 1                   # poisoned hits after which the body is slow
@export var hemlock_down_hits: int = 3                   # ...and after which it goes down, once
@export var hemlock_down_s: float = 4.0
@export_group("Plants")
@export var plant_regrow_days: int = 2
@export var plant_cut_s: float = 1.0                     # the key held
@export var plant_prompt_m: float = 0.45                 # the sphere that is looked at
@export_group("Between the work of the steps")
## Step -> seconds before its work: the hands bring what it needs (BrewMotion) and the line names the action; nothing is judged.
@export var intro_s: Dictionary[StringName, float] = {}
## ...and after it: they put away what they held.
@export var outro_s: Dictionary[StringName, float] = {}
@export var step_intro_s: float = 1.2           ## a step without a time of its own
@export var step_outro_s: float = 1.0

@export_group("Grind")
@export var grind_s: float = 9.0                ## the single press: how long the pestle takes until it is fine
@export var grind_limit_s: float = 14.0         ## not fine by then: missed
@export var grind_rad_full: float = 80.0        ## circles with the mouse or the stick: this much turned grinds it fine
@export var grind_rad_cap_per_s: float = 11.0   ## faster circling grinds no faster
@export var grind_beat_s: float = 0.9           ## the pestle comes down once in this time
@export var grind_beat_window_s: float = 0.2    ## a press this close to the stroke counts
@export var grind_beat_gain: float = 0.1        ## what one good press grinds

@export_group("Heat")
@export var heat_s: float = 10.0
@export var heat_warm_s: float = 2.0            ## a cold pan does not count against the brewer this long
@export var heat_start: float = 0.5
@export var heat_rise_per_s: float = 0.17       ## blowing on the coals
@export var heat_fall_per_s: float = 0.11       ## letting them sink
@export var heat_glow_rate: float = 3.0         ## how fast the coals answer the breath
@export var heat_cold: float = 0.42
@export var heat_simmer_lo: float = 0.55
@export var heat_simmer_hi: float = 0.75
@export var heat_boil: float = 0.86
@export var heat_off_limit_s: float = 2.5       ## boiled over or cold for more than this in all: missed
@export var heat_single_start: float = 0.2      ## the single press: the coals catch by themselves
@export var heat_single_rise_per_s: float = 0.07

@export_group("Pour")
@export var pour_line: float = 0.7              ## the scratched line, as a share of the vial
@export var pour_band: float = 0.07             ## let go this close to it
@export var pour_spill: float = 0.97
@export var pour_per_s: float = 0.24
@export var pour_limit_s: float = 8.0           ## nothing poured, or never let go, by then: missed
@export var pour_single_delay_s: float = 0.4


func intro_of(step: StringName) -> float:
	return intro_s.get(step, step_intro_s)


func outro_of(step: StringName) -> float:
	return outro_s.get(step, step_outro_s)
