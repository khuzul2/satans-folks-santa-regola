class_name SkirtBendTuning
extends Resource
## The numbers of SkirtBend: the leg pose each corrective shape of a long skirt was simulated for, and how often the legs are read.
## Lives in content/rules/skirt_bend.tres; the pose table is copied from tools/forge/people/recipes/leg_poses.json.

const PATH: String = "res://content/rules/skirt_bend.tres"
const ANGLES: int = 7                     # per pose

@export var names: PackedStringArray = []      # blend shape names
## Degrees, ANGLES per name: left thigh forward, right thigh forward, left knee bent, right knee bent, hips tipped forward,
## left thigh outward, right thigh outward.
@export var angles: PackedFloat32Array = []
@export var follow_s: float = 0.06         # time constant of the weights: cloth never snaps
@export var gap_s: float = 0.5             # not updated for this long: the pose is taken over at once
@export var full_under_m: float = 8.0      # nearer the camera than this: every frame
@export var half_under_m: float = 15.0     # every 2nd frame
@export var quarter_under_m: float = 25.0  # every 4th frame; beyond, the weights are left as they are


static func load_default() -> SkirtBendTuning:
	return load(PATH) as SkirtBendTuning
