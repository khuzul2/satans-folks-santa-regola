class_name BurialTuning
extends Resource
## Hours, distances and counts of the graves dug by day (studio/village/plan-graves.md). Values live in content/rules/burial.tres.
## Hours are game hours of the morning after; metres in the churchyard.

const PATH: String = "res://content/rules/burial.tres"

@export_group("Hours")
@export var leave_home_hour: float = 5.0       # the diggers set out with their spades
@export var dig_start_hour: float = 6.4
@export var dig_end_hour: float = 9.0
@export var mass_out_hour: float = 9.0         # the mourners walk over from church
@export var gather_end_hour: float = 9.5       # ...and stand by now; the lowering begins
@export var lowered_hour: float = 9.9          # the body is in the grave
@export var mourners_leave_hour: float = 10.3  # ...and the filling begins
@export var filled_hour: float = 10.6          # the grave is filled, the cross set; the others are taken to the common grave
@export var end_hour: float = 11.5             # done, before Sext

@export_group("Digging")
@export var depth_stages: PackedFloat32Array = PackedFloat32Array([0.0, 0.1, 0.35, 0.65, 1.0])   # turf off, knee, waist, done: evenly over the digging
@export var one_in_pit_depth: float = 0.35     # from this depth on one digs in the pit and one above
@export var step_down_most_m: float = 0.8      # into a deeper pit nobody steps while looked at: he digs from above
@export var lean_every_s: float = 17.0         # now and then one leans on the spade...
@export var lean_for_s: float = 3.5            # ...this long
@export var throw_every_s: float = 2.4         # without a clip that has the marker

@export_group("Common grave")
@export var common_at: Vector2 = Vector2(-9.3, -13.6)     # its middle, in the church's frame
@export var common_yaw_deg: float = 0.0                   # its long side along X, the heap toward the wall (-Z)
@export var watched_common: int = 4            # more than this many in one morning: the rest are in when nobody looks
@export var pair_takes: int = 2                # more than this many for the common grave: two more come for it
@export var pair_lead_h: float = 0.15          # ...and take up the first this long before the hour it may be in
@export var plots: int = 16                    # graves of their own, the three of old among them
@export var later_sites: PackedVector4Array = PackedVector4Array()   # graves 4 to 16: x, z (middle of the pit), yaw deg, heap side (+1: +X)

@export_group("Where")
@export var head_of_grave_old: float = 1.85    # the cross stands this far behind the middle of a pit of the old three...
@export var head_of_grave: float = 1.25        # ...and of a later grave
@export var yard: Rect2 = Rect2(-12.45, -16.5, 24.9, 28.1)    # inside the fence and the dry wall
@export var nave: Rect2 = Rect2(-4.6, -15.8, 9.2, 15.6)       # the church itself

@export_group("People")
@export var digger_near_m: float = 75.0        # who lives farther than this digs only when nobody nearer is free
@export var walk_late_share: float = 0.8       # of the time there is: who lives far walks briskly, so as to be there
@export var bearer_apart_m: float = 1.6        # between the two who carry, head and feet
@export var work_reach_m: float = 0.5          # this near their place they work
@export var work_walk_mps: float = 1.2         # between the places of the churchyard, with or without a load
@export var flee_fight_m: float = 30.0

