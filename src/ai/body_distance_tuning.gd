class_name BodyDistanceTuning
extends Resource
## The numbers of BodyDistance: how far off a detailed body shows its light sibling. Lives in content/rules/body_distance.tres.

const PATH: String = "res://content/rules/body_distance.tres"

@export var light_from_m: float = 7.0       # farther than this from the camera: the light mesh
@export var detailed_under_m: float = 6.0   # nearer than this: the detailed one again (between, it stays as it is)
@export var far_from_m: float = 25.0        # farther than this the mesh's own levels of detail step down sooner
@export var far_lod_bias: float = 0.35
@export var check_s: float = 0.25           # how often each body is looked at
@export var max_detailed: int = 12          # at most this many detailed at once, the nearest first
@export var keep_m: float = 0.5             # one already detailed ranks this much nearer, so two at the limit do not swap


static func load_default() -> BodyDistanceTuning:
	return load(PATH) as BodyDistanceTuning
