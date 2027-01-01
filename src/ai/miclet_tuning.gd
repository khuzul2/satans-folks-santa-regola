class_name MicletTuning
extends Resource
## Numbers of Baron Miclet's haunting at Shadow 1 and 2 (game-design.md 8.7): when the grey wolf is seen, where, and what
## makes it go (content/rules/miclet_tuning.tres). Distances are metres over the ground between the player's eye and the
## middle of the wolf's body.

const PATH: String = "res://content/rules/miclet_tuning.tres"

@export_group("When")
@export var night_from_hour: float = 20.0          # sightings only between these hours (the pale night mist is up)
@export var night_to_hour: float = 4.0
@export var s1_night_chance: float = 0.35          # Shadow 1: share of nights on which the run's one sighting may happen
@export var s1_open_spread_h: float = 3.0          # Shadow 1: the night's sighting opens at a seeded moment this long after night_from
@export var s2_two_chance: float = 0.5             # Shadow 2: share of nights that allow a second sighting
@export var s2_slot_gap_h: float = 3.5             # Shadow 2: the second slot opens this much later
@export var s2_open_spread_h: float = 2.0
@export var weathers: Array[int] = [0, 2]          # Enums.Weather: clear and rain; fog and storm leave no pale backdrop
@export var retry_unseen_s: float = 25.0           # it stood there and was never looked at: wait this long
@export var rest_after_s: float = 120.0            # real seconds between two sightings

@export_group("Where")
# the ways a player walks by night on the south-east side, as x, z points (from content_src/world/roads.json: the south road
# below the village and the track toward the manor); places beside them are tried first
@export var routes: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(3, 118), Vector2(2, 160), Vector2(0, 196), Vector2(-6, 250), Vector2(0, 300)]),
		PackedVector2Array([Vector2(0, 196), Vector2(45, 205), Vector2(95, 222), Vector2(145, 232), Vector2(195, 214), Vector2(230, 200)])]
@export var route_step_m: float = 1.5
@export var route_side_m: float = 3.0              # this far to either side of the way, seeded
# x, z, width, depth: the south-east woods and the strip along the track, for the places off the ways
@export var haunts: Array[Rect2] = [Rect2(40.0, 110.0, 205.0, 205.0), Rect2(40.0, 194.0, 190.0, 50.0)]
@export var village_keepout_m: float = 105.0       # never this close to the middle of the square
@export var spot_count: int = 2000                 # seeded places off the ways for one sighting
@export var spots_per_tick: int = 150            # the list of places off the ways is made this many at a time
@export var way_checks: int = 24                 # places beside the ways looked at closely in one pass
@export var search_budget_ms: float = 0.3        # the look for a place stops for this tick after so long
@export var spot_checks: int = 30                  # of those, looked at closely per look
@export var spawn_min_m: float = 42.0             # near enough to be found on a dark night, far enough that a walker sees it
@export var spawn_max_m: float = 45.0
@export var view_max_deg: float = 48.0             # only roughly ahead of the player: it must be found
@export var backdrop_m: float = 7.0                # open this far behind it, where the bank of mist hangs
@export var backdrop_max_m: float = 40.0           # looked at this far; deeper is better ...
@export var rise_weight: float = 6.0               # ... and so is a rise: metres of depth one metre up is worth
@export var flank_m: float = 1.6                   # head and tail must be in sight too
@export var slope_max_deg: float = 16.0

@export_group("Called by a rite")
@export var called_min_m: float = 40.0            # outside floor_m and near_m, so that it stands
@export var called_max_m: float = 58.0
@export var called_step_m: float = 2.0
@export var called_view_deg: float = 45.0         # of where the chanter looks when his head is up
@export var called_turn_step_deg: float = 5.0
@export var called_off_weight: float = 0.3        # metres of backdrop one degree off his look is worth
@export var called_pack_near_m: float = 30.0      # a pack's wolf within this keeps it away; those farther off do not

@export_group("Watching and leaving")
@export var floor_m: float = 36.0                  # closer than this it is gone in vanish_s, turning or not
@export var never_under_m: float = 35.0            # closer than this (a jump, a rush) it is out of the world at once
@export var vanish_s: float = 0.2
@export var near_m: float = 37.5                   # it stands its whole look until the player is this near, then turns to go
@export var approach_m: float = 4.0                # walked this much toward it since it was seen
@export var patience_min_s: float = 7.0            # seeded: watched this long it goes of its own accord
@export var patience_max_s: float = 11.0
@export var lantern_beat_s: float = 0.6            # after the lantern is raised
@export var seen_after_s: float = 0.4              # in view this long counts as seen
@export var notice_after_s: float = 0.6            # seen this long before it turns its head
@export var far_gone_m: float = 80.0               # walked away from it: it is gone
@export var unseen_life_s: float = 40.0
@export var leave_speed: float = 1.8
@export var turn_s: float = 1.05
@export var fade_s: float = 1.4
@export var sink_m: float = 0.3

@export_group("Body")
# the wolf that looks wrong (tools/forge/forge_mist_beast.py): what names a part of the model. It carries its own hump, low
# head and long forelegs
@export var body_scene: PackedScene = preload("res://scenes/props/creatures/cr_mist_beast.tscn")
@export var body_scale: float = 1.3                # the limit: its hump stands about 2.1 m
@export var clip_stand: StringName = &"Stand"
@export var clip_step: StringName = &"Step"
@export var bone_head: StringName = &"Head"        # the eyes ride it
@export var head_turn_bones: Dictionary[StringName, float] = {&"Neck": 0.45, &"Head": 0.55}   # shares of the turn
@export var bones_fore: Array[StringName] = [&"Torso", &"Torso2"]          # what swings round before the hips, the forelegs with it
@export var eye_offset: Vector3 = Vector3(0.058, 1.105, -0.868)   # model space, the right eye (the left is mirrored in x): the model's eye_r

@export_group("Look")
@export var body_color: Color = Color(0.006, 0.006, 0.006, 1.0)       # its own tone, never lit and not fogged
@export var hurry_pace: float = 1.6              # how much faster it goes when an ambush breaks over it
@export var howls_unseen: int = 2                # howls for one sighting of a night that nobody looks at
@export var emerge_delay_s: float = 0.15           # it forms inside the bank, never pops; quickly, for a walker has little time
@export var emerge_s: float = 0.5
@export var head_turn_deg: float = 100.0
@export var head_turn_speed_deg: float = 110.0
@export var glint_color: Color = Color(0.7, 0.7, 0.7, 1.0)        # pale, no hue: only blood, fire, embers and Cede keep colour
@export var glint_dim: float = 0.25                # moonlight
@export var glint_lit: float = 0.38                # the player's light is up
@export var glint_px: float = 1.0                  # an eye's width on screen, at any distance
@export var glint_rise_s: float = 0.12             # a short glint as the head comes round, not two steady dots:
@export var glint_hold_s: float = 0.35             # held this long after it began,
@export var glint_gone_s: float = 0.9              # and out
@export var glint_full_deg: float = 22.0           # full while the head is within this of the player
@export var glint_gone_deg: float = 45.0

@export_group("Mist and sound")
@export var mist_color: Color = Color(0.115, 0.115, 0.115, 1.0)       # grey, under the night sky's own glow
@export var mist_alpha: float = 0.85
@export var mist_size_m: Vector2 = Vector2(24.0, 4.2)
@export var mist_behind_m: PackedFloat32Array = PackedFloat32Array([2.5, 4.0, 5.5])
@export var mist_side_m: PackedFloat32Array = PackedFloat32Array([0.6, -1.8, 1.6])
@export var mist_centre_m: float = 1.3             # the middle of a card above the ground
@export var mist_soft_m: float = 1.2
@export var mist_in_s: float = 1.0
@export var mist_out_s: float = 2.5
@export var howl_cue: StringName = &"cue_wolf_howl"
@export var howl_beyond_m: float = 45.0            # heard from past it: far off
