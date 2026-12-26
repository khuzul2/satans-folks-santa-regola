class_name VillageTuning
extends Resource
## Being seen and what follows (M3-05, M3-18; game-design.md 6, 7, 8.6). Values live in content/rules/village.tres.
## Metres and real seconds.

const PATH: String = "res://content/rules/village.tres"

@export_group("Light")
@export var light_day: float = 0.0
@export var light_dawn: float = 0.0
@export var light_dusk: float = 0.0
@export var light_night: float = 0.0
@export var lamp_gain: float = 0.0             # a lamp at full energy, at its own place
@export var lamp_min_energy: float = 0.0       # below this a lamp lights nobody

@export_group("Witnesses")
@export var all_round_m: float = 0.0           # this near, somebody notices whichever way they face
@export var hear_kill_m: float = 0.0           # a blow or a death cry is heard this far (walls halve it)

@export_group("Reactions")
@export var quiet_noise_m: float = 0.0         # see Perception.quiet_noise_m
@export var stare_stop_m: float = 0.0          # who stares comes this near and no nearer
@export var stare_max_s: float = 0.0
@export var stare_again_s: float = 0.0         # after that they leave it for this long
@export var listen_s: float = 0.0              # turned toward a noise
@export var lose_m: float = 0.0                # the player is gone
@export var flee_max_s: float = 0.0
@export var hide_s: float = 0.0                # at their own door, or by the watch
@export var hide_give_up_s: float = 0.0        # a way home that takes longer is given up
@export var arrive_m: float = 0.0
@export var order_stop_m: float = 0.0
@export var order_max_s: float = 0.0
@export var order_grace_s: float = 0.0         # to put the weapon away, or leave the place
@export var order_reach_m: float = 0.0         # within this the watchman takes "no" for resisting
@export var order_again_s: float = 0.0
@export var gesture_every_s: float = 0.0
@export var follow_max_s: float = 0.0          # Status -1 by day
@export var follow_again_s: float = 0.0
@export var follow_stop_m: float = 0.0
@export var fight_max_s: float = 0.0           # without a sight of the player

@export_group("Who saw a killing")
@export var fear_sight_m: float = 0.0          # seen again this near, somebody who saw the player kill minds it
@export var fear_near_m: float = 0.0           # ...this near they cry out and run; a watchman orders from fear_sight_m
@export var fear_keep_m: float = 0.0           # between the two they back away until this far

@export_group("Doors")
@export var wide_door: StringName = &""        # opened outwards by the village, and this far, to lie back along the wall
@export var wide_door_deg: float = 0.0

@export_group("Seats at the inn")
@export var seat_place: StringName = &""       # guests here may sit
@export var seat_door: StringName = &""        # the seats are measured from this door's hinge, in the building's own axes
@export var seats: PackedVector3Array = PackedVector3Array()   # where the body's origin is when it sits; it faces the building's -Z
@export var seat_back_m: float = 0.0           # one steps over the bench from this far behind the seat
@export var seat_from_hour: float = 0.0
@export var seat_acts: Array[StringName] = []  # who is there for this sits, the first in line first

@export_group("Consequences")
@export var violence_settle_s: float = 0.0     # a victim still alive then was not murdered: violence is booked
@export var find_every_s: float = 0.0
@export var find_max_m: float = 0.0            # a body lying is not noticed farther than this
@export var find_shout_s: float = 0.0
@export var gather_s: float = 0.0
@export var gather_min: int = 0
@export var gather_max: int = 0
@export var gather_from_m: float = 0.0         # who is nearer than this comes
@export var gather_stop_m: float = 0.0
@export var tell_m: float = 0.0
@export var fear_per_body: int = 0

@export_group("A crowd (66 people: only a few speak, the others look, back off or go indoors)")
@export var cries_max: int = 0                 # this many cry out within cries_window_s; the others do it silently
@export var cries_window_s: float = 0.0
@export var callers_max: int = 0               # this many run to the watch at a time
@export var call_quiet_s: float = 0.0          # after somebody has told the watch, nobody else runs for this long
@export var gather_total_max: int = 0          # this many at most stand round bodies at once, however many lie

@export_group("Blood on the player")
@export var blood_cut: float = 0.0             # added by one cut that draws blood; 1 is all there can be
@export var blood_pierce: float = 0.0
@export var blood_blunt: float = 0.0
@export var blood_kill_mult: float = 0.0       # a killing blow adds this many times as much
@export var blood_arms_max: float = 0.0        # the arms' cover when it is 1
@export var bloodless: Array[String] = []      # actor definitions with no blood to give (the straw man)
@export var wash_hold_s: float = 0.0           # held at the well or the basin

@export_group("Status")
@export var doors_every_s: float = 0.0
@export var never_locked: Array[String] = []   # parts of door ids that stay open whatever the Status (the inn)
@export var never_unlocked: Array[String] = [] # parts of door ids of special buildings, not unlocked by day
@export var trespass_m: float = 0.0            # this near a place with trespass hours is in it
@export var wake_s: float = 0.0                # walking about in a house at night wakes those who sleep there after this
