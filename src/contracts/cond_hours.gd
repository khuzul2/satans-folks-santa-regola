class_name CondHours
extends Cond
## True when the hour of the day is within [from_hour, to_hour); may cross midnight.

@export_range(0.0, 24.0) var from_hour: float = 0.0
@export_range(0.0, 24.0) var to_hour: float = 24.0
