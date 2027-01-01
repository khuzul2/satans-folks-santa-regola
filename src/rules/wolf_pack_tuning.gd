class_name WolfPackTuning
extends Resource
## Every number of the two wolf packs that roam the valley by night (content/rules/wolf_packs.tres; NIGHT-W). How a wolf
## fights is not here: that is arch_wolf.tres, the same as in the yard.

const PATH: String = "res://content/rules/wolf_packs.tres"

@export var min_shadow: int = 1
@export var hour_from: float = 20.0
@export var hour_to: float = 5.0
@export var size_min: int = 3
@export var size_max: int = 4
@export var refill_nights: int = 3

## One loop of way points (x, z) a pack: along the forest edges and the roads of the built valley, never near the village.
## Pack 0: the eastern woods and the south-east track (north of z 30 the east side cannot be walked to). Pack 1: the west
## track, the crossroads and the south road.
@export var territories: Array[PackedVector2Array] = [
	PackedVector2Array([Vector2(165, 50), Vector2(215, 80), Vector2(225, 120), Vector2(195, 165), Vector2(195, 214),
		Vector2(145, 232), Vector2(95, 222), Vector2(145, 190), Vector2(160, 135), Vector2(160, 80)]),
	PackedVector2Array([Vector2(-90, 192), Vector2(-50, 200), Vector2(0, 196), Vector2(-6, 250), Vector2(0, 300),
		Vector2(6, 350), Vector2(3, 390), Vector2(6, 350), Vector2(0, 300), Vector2(-6, 250), Vector2(0, 196),
		Vector2(45, 205), Vector2(0, 196), Vector2(-50, 200)])]
## Where there is ground (x, z, width, depth): the slice's chunks, a little inside their edges.
@export var ground: Array[Rect2] = [Rect2(-122.0, -122.0, 372.0, 436.0), Rect2(-58.0, 300.0, 116.0, 206.0)]

@export_group("Distances from the well (m)")
@export var roam_keepout_m: float = 140.0       # way points, places, bodies and ways off are never nearer
@export var never_near_m: float = 130.0         # no wolf is ever nearer than this
@export var chase_wolf_m: float = 132.0         # a hunting wolf this near ends the chase...
@export var chase_player_m: float = 135.0       # ...and so does the player this near (the village's edge)

@export_group("Distances from the player (m)")
@export var howl_m: float = 115.0               # nearer than this a pack is heard...
@export var howl_again_m: float = 170.0         # ...and again only after it was farther than this
@export var howl_lead_s: float = 3.0            # the howl goes this long before the first body
@export var body_m: float = 95.0                # nearer than this it has bodies...
@export var body_min_m: float = 45.0            # ...which never appear nearer than this
@export var free_m: float = 125.0               # a calm pack farther than this loses them, out of view
@export var leave_free_m: float = 40.0          # one trotting off is freed out of view beyond this

@export_group("Roaming")
@export var walk_share: float = 0.8             # the pack's point moves at this share of a wolf's walk
@export var speed_spread: float = 0.15          # each wolf's own walk is this much faster or slower
@export var catch_up_mps: float = 2.2
@export var behind_m: float = 6.0               # this far behind its place a wolf hurries
@export var wait_for_pack_m: float = 9.0        # the point waits while the wolves are this far behind it (mean)
@export var spread_min_m: float = 2.0           # each wolf's own place round the point
@export var spread_max_m: float = 6.5
@export var stop_min_s: float = 4.0             # the pack stands at a way point
@export var stop_max_s: float = 12.0
@export var sniff_every_min_s: float = 7.0      # one wolf stands to sniff
@export var sniff_every_max_s: float = 18.0
@export var sniff_min_s: float = 2.0
@export var sniff_max_s: float = 6.0

@export_group("Hunting and leaving")
@export var lost_s: float = 6.0                 # all of them calm this long: the hunt is over
@export var provoked_s: float = 12.0            # struck: they know where the player is this long
@export var leave_mps: float = 4.7              # the trot off
@export var leave_m: float = 80.0               # to a place this far away
@export var rest_s: float = 90.0                # no bodies again this long after a pack was sent away

@export_group("Held off by a rite")
@export var hush_ring_min_m: float = 35.0       # the edge of sight: nearer than this or farther than the most, a wolf hurries
@export var hush_ring_max_m: float = 60.0
@export var hush_ring_m: float = 44.0           # where they circle
@export var hush_turn_deg: float = 20.0         # the place ahead on the ring that each makes for
@export var hush_bite_m: float = 8.0            # a hunting wolf within this is already at him, and goes on
@export var hush_howl_first_min_s: float = 2.0
@export var hush_howl_first_max_s: float = 8.0
@export var hush_howl_every_s: float = 18.0

@export_group("Cost")
@export var idle_s: float = 0.5                 # how often the packs are looked at while they have no bodies
@export var control_s: float = 0.25             # how often the places of bodies are set
@export var place_tries: int = 4                # places tried in one tick for one body

@export_group("Sound")
@export var howl_cue: StringName = &"cue_wolf_howl"
@export var howl_subtitle: StringName = &"SUB_WOLF_HOWL"
@export var subtitle_s: float = 3.5
