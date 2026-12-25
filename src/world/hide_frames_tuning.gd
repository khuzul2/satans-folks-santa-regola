class_name HideFramesTuning
extends Resource
## How many raw hides hang in the square (MOOD-8), and when their number may change.

@export var at_zero: int = 2                       # hides at Shadow 0
@export var per_level: int = 1                     # more for each Shadow level
@export var most: int = 7
@export var check_s: float = 1.0                   # real seconds between looks
@export var near_m: float = 14.0                   # nothing appears closer to the eye than this
@export var far_m: float = 90.0                    # beyond this it may appear in view
@export var margin_m: float = 1.6                  # room round a frame that must be out of the view too


func count_for(shadow: int) -> int:
	return clampi(at_zero + per_level * shadow, at_zero, most)
