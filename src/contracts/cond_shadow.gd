class_name CondShadow
extends Cond
## True when the Shadow level is within [min_level, max_level].

@export_range(1, 6) var min_level: int = 1
@export_range(1, 6) var max_level: int = 6
