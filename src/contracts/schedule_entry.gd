class_name ScheduleEntry
extends Resource
## One line of a schedule: from this hour, do this activity at this place.

@export var from_hour: float = 0.0
@export var activity: StringName = &""
@export var place_id: StringName = &""
