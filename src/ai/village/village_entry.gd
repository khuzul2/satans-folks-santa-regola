class_name VillageEntry
extends ScheduleEntry
## A schedule line of the village (M3-06). With `leaves`, from_hour is the moment they set out ("at Vespers they walk home");
## without it, as in ScheduleEntry, it is the moment they have arrived.

@export var leaves: bool = false
@export var child_later: bool = false       # the day of somebody who will be a child (round two): stays theirs
