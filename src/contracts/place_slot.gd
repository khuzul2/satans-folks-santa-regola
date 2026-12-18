class_name PlaceSlot
extends RefCounted
## Where a schedule puts somebody (architecture.md 5.4).

var from_place: StringName = &""
var to_place: StringName = &""    # same as from_place when not walking
var progress: float = 0.0         # 0 to 1 along the path
var activity: StringName = &""
