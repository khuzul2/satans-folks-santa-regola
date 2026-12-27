class_name TheftTuning
extends Resource
## When an unseen theft is laid at the player's door (content/rules/theft.tres; studio/talk/plan.md "Theft").

const PATH: String = "res://content/rules/theft.tres"

@export var near_m: float = 8.0              # BALANCE: seen this close to where the thing lay counts
@export var around_s: float = 60.0           # BALANCE: world seconds before and after the taking that count
@export var look_s: float = 1.0              # how often it is noted who sees the player
@export var counter_back_cycles: int = 2     # BALANCE: days until a thing taken from a counter lies there again
