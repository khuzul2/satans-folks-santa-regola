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
@export_group("Grind", "grind_")
@export var grind_fine_s: float = 9.0                    # of good work until it is fine
@export var grind_limit_s: float = 14.0                  # not fine by then: missed
@export var grind_circles_per_s: float = 1.0             # turning this fast is good work
@export var grind_beat_s: float = 0.8                    # or a press in the pestle's beat, one each this long
@export var grind_beat_window_s: float = 0.25            # ...this far around the beat
@export_group("Heat", "heat_")
@export var heat_simmer_s: float = 10.0                  # kept at the simmer this long: done
@export var heat_off_limit_s: float = 2.5                # boiled over or cold for more than this in all: missed
@export var heat_start: float = 0.3                      # heat of the coals, 0..1
@export var heat_rise_per_s: float = 0.35                # while blowing
@export var heat_fall_per_s: float = 0.2                 # let go
@export var heat_simmer_low: float = 0.45
@export var heat_simmer_high: float = 0.75
@export_group("Pour", "pour_")
@export var pour_per_s: float = 0.3                      # share of the vial while tipped
@export var pour_line: float = 0.75                      # the scratched line
@export var pour_band: float = 0.08                      # let go this far either side of it
