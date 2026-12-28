class_name VillageTuning
extends Resource
## Being seen and what follows (M3-05, M3-18; game-design.md 6, 7, 8.6). Values live in content/rules/village.tres.
## Metres and real seconds.

const PATH: String = "res://content/rules/village.tres"

@export_group("Bodies")
@export var old_pace: float = 1.0              # the old walk this share of the pace their legs would give
@export var hurry_from_hour: float = 0.0       # who sets out for home from this hour on walks briskly, whatever their legs

@export_group("Children")
@export var children_present: bool = false     # the eighteen children live in the village; off, it is the 66 grown people only
@export var kin_houses: Dictionary[StringName, StringName] = {}   # house -> the household of kin that takes its children in
@export var child_grow: PackedFloat32Array = PackedFloat32Array([1.0])  # the size of the body of its band at 3, 4, ... 16 years
@export var child_haste: float = 1.0           # of the grown walk at their size: children step quicker
@export var child_run: float = 1.0             # of their running speed when they run about
@export var child_lag_s: float = 0.0           # a little one sets out this long after their parent
@export var child_wake_hour: float = 0.0       # ...follows from this hour
@export var child_door_hour: float = 0.0       # no little one plays at the door before this
@export var child_in_hour: float = 0.0         # ...and is indoors by this one, half an hour before Vespers
@export var child_shadow: int = 0              # from this Shadow nobody under `child_alone_age` is out without a grown person
@export var child_alone_age: int = 0

@export_group("Infants")
@export var infant_out_from_hour: float = 0.0  # a mother steps out to her door with the infant between these hours...
@export var infant_out_to_hour: float = 0.0
@export var infant_stand_s: float = 0.0        # ...and stands there this long at the most
@export var infant_margin_s: float = 0.0       # time at home before and after, to take it up and lay it down
@export var infant_weapon_m: float = 0.0       # no infant goes out while the player has a weapon drawn this near
@export var infant_alarm_m: float = 0.0        # ...nor while a villager flees or fights, or an enemy is, this near
@export var infant_cradles: Dictionary[StringName, Vector3] = {}   # house -> where its cradle stands, in the house's own axes
@export var infant_cradle_yaw_deg: float = 0.0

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

@export_group("The watch musters (P3-140)")
@export var muster_deaths: int = 0             # this many killed by the player, seen or known to the watch, call it out; 0 = never
@export var muster_window_h: float = 0.0       # ...within this many in-game hours
@export var muster_duty_s: float = 0.0         # who is on duty sets out after this
@export var muster_rouse_s: float = 0.0        # ...who is off duty after this
@export var muster_wake_s: float = 0.0         # ...and who sleeps after this, then leaves by their door
@export var muster_wait_m: float = 0.0         # those out of the fight stand this far from the player
@export var muster_keep_m: float = 0.0         # ...and step back when the player comes this near
@export var muster_arc_deg: float = 0.0        # ...all within this arc on their own side, the rest is the way out
@export var muster_engage_m: float = 0.0       # who steps into a free place in the fight is this near
@export var muster_search_s: float = 0.0       # they search this long where the player was, then go back
@export var muster_max_s: float = 0.0          # ...and go back after this long without a sight, wherever they are
@export var muster_bell_strokes: int = 0       # the alarm: strokes of the church bell
@export var muster_bell_gap_s: float = 0.0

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
