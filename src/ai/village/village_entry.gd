class_name VillageEntry
extends ScheduleEntry
## A schedule line of the village (M3-06). With `leaves`, from_hour is the moment they set out ("at Vespers they walk home");
## without it, as in ScheduleEntry, it is the moment they have arrived.

@export var leaves: bool = false
@export var younger: bool = false           # the day of one of the youngest grown of a house: dealt among those
