class_name ScheduleDef
extends Resource
## A daily schedule (architecture.md 10). Id prefix: sch_. Entries are sorted by from_hour.

@export var id: StringName
@export var entries: Array[ScheduleEntry] = []
