class_name CraftTuning
extends Resource
## The numbers of a brew (game-design.md 9.1, studio/craft/plan.md): content/rules/craft.tres. Seconds, shares 0..1 and radians.

const PATH: String = "res://content/rules/craft.tres"

@export_group("Every step")
@export var step_intro_s: float = 1.2           ## the hands take up the thing and the line names the action; nothing is judged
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
@export var pour_line: float = 0.72             ## the scratched line, as a share of the vial
@export var pour_band: float = 0.07             ## let go this close to it
@export var pour_spill: float = 0.97
@export var pour_per_s: float = 0.24
@export var pour_limit_s: float = 8.0           ## nothing poured, or never let go, by then: missed
@export var pour_single_delay_s: float = 0.4
