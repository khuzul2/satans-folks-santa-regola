class_name GazeTuning
extends Resource
## The numbers of Gaze: whom people look at, for how long, and how head and eyes turn. Lives in content/rules/gaze.tres.

const PATH: String = "res://content/rules/gaze.tres"

@export var seen_under_m: float = 14.0          # farther from the camera than this nobody's head or eyes are turned
@export_group("whom")
@export var notice_m: float = 5.0               # a passer-by nearer than this is worth a look
@export var fight_m: float = 14.0               # an opponent is watched from here on
@export var same_floor_m: float = 2.2
@export var behind_deg: float = 100.0           # nobody looks at what is farther round than this
@export var look_min_s: float = 1.4             # a look at a passer-by lasts ...
@export var look_max_s: float = 4.0
@export var away_min_s: float = 3.0             # ... and then they mind their own business
@export var away_max_s: float = 9.0
@export_range(0, 100) var starer_every: int = 6 # one in so many never looks away again (0: nobody)
@export var bowed_deg: float = 48.0             # who is bent or lies like this looks at nobody
@export_group("in a talk")
@export var aside_min_s: float = 3.0            # the eyes leave the other's face now and then ...
@export var aside_max_s: float = 8.0
@export var aside_s: float = 0.7
@export var aside_deg: Vector2 = Vector2(16.0, 7.0)
@export var nod_deg: float = 3.2                # the head goes with the words
@export var sway_deg: float = 2.6
@export_group("how")
@export var head_share: float = 0.78            # of the way the head goes, the eyes the rest
@export var fight_share: float = 0.6            # an armed body has its own way of holding the head
@export var head_yaw_deg: float = 62.0          # farthest from the body's front
@export var head_up_deg: float = 24.0
@export var head_down_deg: float = 32.0
@export var eyes_yaw_deg: float = 26.0
@export var eyes_pitch_deg: float = 14.0
@export var neck_share: float = 0.42
@export var head_rate: float = 7.0              # how fast the head follows (1/s) ...
@export var fight_rate: float = 12.0
@export var eyes_rate: float = 30.0             # ... and the eyes, which are there first
@export var blink_from_deg: float = 24.0        # a turn of the head this wide goes with a blink
@export var idle_deg: Vector2 = Vector2(7.0, 3.0)      # the small jumps of eyes that look at nothing
@export var idle_min_s: float = 0.5
@export var idle_max_s: float = 2.8
@export_group("light eyes")
@export var light_eyes: Dictionary[StringName, Vector2] = {}      # by actor id: 1 for a light blue iris, right and left; bodies marked by odd_eyes.py can have two
@export_range(0, 100) var light_every: int = 0                    # of all who have no name, one in so many has them (0: nobody)

static var _shared: GazeTuning = null


func light_of(id: StringName) -> Vector2:
	if light_eyes.has(id):
		return light_eyes[id]
	var some: bool = light_every > 0 and not String(id).begins_with("npc_") and absi(("eyes " + String(id)).hash()) % light_every == 0
	return Vector2.ONE if some else Vector2.ZERO


static func load_default() -> GazeTuning:
	if _shared == null:
		_shared = load(PATH) as GazeTuning
	return _shared
