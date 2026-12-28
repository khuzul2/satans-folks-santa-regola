class_name RumourTuning
extends Resource
## Numbers of rumours and the name (content/rules/rumours.tres; studio/talk/plan.md step 5). Hours are in-game hours.

const PATH: String = "res://content/rules/rumours.tres"

@export var stood_h: float = 2.0              # a rumour stands this long before a bell moves it on
@export var runs_h: float = 48.0              # at the last stage it runs this much longer
@export var traced_h: float = 6.0             # after reaching the last stage a told one is traced
@export var hear_chance: float = 0.5          # a press of small talk gives a rumour
@export var name_greet_chance: float = 0.6667 # a greeting uses the name
@export var price_factor: float = 0.8         # of the shop of who is talked about, from stage 1
