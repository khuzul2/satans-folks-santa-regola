class_name MicletTuning
extends Resource
## Numbers of Baron Miclet's haunting at Shadow 1 and 2 (game-design.md 8.7): when the grey wolf is seen, where, and what
## makes it go (content/rules/miclet_tuning.tres). Distances are metres over the ground between the player's eye and the
## middle of the wolf's body.

const PATH: String = "res://content/rules/miclet_tuning.tres"

@export_group("When")
@export var night_from_hour: float = 20.0          # sightings only between these hours (the pale night mist is up)
@export var night_to_hour: float = 4.0
@export var s1_open_spread_h: float = 3.0          # Shadow 1: the night's sighting opens at a seeded moment this long after night_from
@export var s2_two_chance: float = 0.5             # Shadow 2: share of nights that allow a second sighting
@export var s2_slot_gap_h: float = 3.5             # Shadow 2: the second slot opens this much later
@export var s2_open_spread_h: float = 2.0
@export var weathers: Array[int] = [0, 2]          # Enums.Weather: clear and rain; fog and storm leave no pale backdrop
@export var retry_unseen_s: float = 25.0           # it stood there and was never looked at: wait this long
@export var rest_after_s: float = 120.0            # real seconds between two sightings

@export_group("Where")
# x, z, width, depth: the south-east woods, and a strip along the track to the manor, where most lines of sight are
@export var haunts: Array[Rect2] = [Rect2(40.0, 110.0, 205.0, 205.0), Rect2(40.0, 194.0, 190.0, 50.0)]
@export var village_keepout_m: float = 110.0       # never this close to the middle of the square
@export var spot_count: int = 2500                  # seeded places tried for one sighting
@export var spot_checks: int = 40                  # places that pass the cheap tests and are looked at closely, per look
@export var spawn_min_m: float = 47.0
@export var spawn_max_m: float = 61.0
@export var off_view_margin_deg: float = 8.0       # it only appears this far outside the edge of the view
@export var max_behind_deg: float = 125.0          # and not further round than this: a turn of the head finds it
@export var backdrop_m: float = 14.0               # open air or far ground behind it, so it stands against the pale mist
@export var backdrop_max_m: float = 60.0           # looked at this far; of the places that pass, the deepest wins ...
@export var spot_choice: int = 4                   # ... among this many
@export var slope_max_deg: float = 16.0

@export_group("Watching and leaving")
@export var floor_m: float = 36.0                  # never closer than this: at once out of the world (35 m plus half a body)
@export var near_m: float = 41.0                   # it turns to go
@export var closing_margin_m: float = 1.5
@export var approach_m: float = 6.0                # walked this much toward it since it was seen
@export var patience_min_s: float = 7.0            # seeded: watched this long it goes of its own accord
@export var patience_max_s: float = 11.0
@export var lantern_beat_s: float = 0.6            # after the lantern is raised
@export var seen_after_s: float = 0.4              # in view this long counts as seen
@export var notice_after_s: float = 1.6            # seen this long before it turns its head
@export var far_gone_m: float = 80.0               # walked away from it: it is gone
@export var unseen_life_s: float = 40.0
@export var walk_chance: float = 0.5               # it walks a few metres along before it stands
@export var walk_max_m: float = 5.0
@export var walk_speed: float = 0.8
@export var leave_speed: float = 1.8
@export var turn_s: float = 0.55
@export var fade_s: float = 1.4
@export var sink_m: float = 0.3

@export_group("Look")
@export var body_scale: float = 1.2                # a shade too big for a wolf; the timber wolf is 0.8 m at the shoulder
@export var body_color: Color = Color(0.012, 0.012, 0.012, 1.0)       # its own tone, never lit and not fogged: at 35 m ...
@export var body_far_color: Color = Color(0.038, 0.040, 0.043, 1.0)  # ... and at 60 m, still under the pale night mist behind it
@export var body_near_m: float = 35.0
@export var body_far_m: float = 60.0
@export var eye_offset: Vector3 = Vector3(0.082, 0.791, -0.747)   # model space, the right eye (the left is mirrored in x)
@export var muzzle_offset: Vector3 = Vector3(0.0, 0.74, -0.93)
@export var head_turn_deg: float = 100.0
@export var head_turn_speed_deg: float = 110.0
@export var glint_color: Color = Color(0.82, 0.82, 0.82, 1.0)     # pale, no hue: only blood, fire, embers and Cede keep colour
@export var glint_dim: float = 0.5                 # moonlight
@export var glint_lit: float = 0.95                # the player's light is up
@export var glint_radius_m: float = 0.016
@export var glint_min_px: float = 1.6              # at 45 m an eye is under a pixel: never smaller than this on screen
@export var glint_full_deg: float = 22.0           # full while the head is within this of the player
@export var glint_gone_deg: float = 45.0
