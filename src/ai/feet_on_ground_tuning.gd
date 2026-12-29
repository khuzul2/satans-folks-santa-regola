class_name FeetOnGroundTuning
extends Resource
## The numbers of FeetOnGround. Lives in content/rules/feet_on_ground.tres.

const PATH: String = "res://content/rules/feet_on_ground.tres"

@export var seen_under_m: float = 16.0          # farther from the camera than this nobody's feet are looked after
@export var level_m: float = 0.02               # with both feet nearer than this to their ground the clip is left as it is
@export var up_m: float = 0.28                  # ground this far over or under the body's own is still stepped on ...
@export var down_m: float = 0.30
@export var reach: float = 0.985                # of a leg's length: the lower leg stretches this far before the hips go down
@export var bends_m: float = 0.05               # a leg this much shorter than in the clip ...
@export var knees_ahead: float = 0.8            # ... has turned its knee so far from the clip's way to straight ahead ...
@export var comes_in: float = 0.8               # ... and its foot so far in under its hip
@export var long_hips: float = 0.5              # in a long skirt the hips go down only this much of their way ...
@export var long_bends_m: float = 0.008         # ... and a leg gets no shorter than this under the clip's
@export var feet_rate: float = 16.0             # per second: how fast feet and hips follow the ground
@export var hips_rate: float = 9.0
@export var rise_from_m: float = 0.004          # a clip whose soles are this much under the floor is raised ...
@export var rise_most_m: float = 0.06           # ... by no more than this
@export var rise_rate: float = 5.0              # per second: slow, so that no step of a walk shows in it
@export var hangs_from_m: float = 0.008         # a foot of who stands, this much over the floor by its clip, is set down ...
@export var hangs_most_m: float = 0.1           # ... unless it is as high as this: that foot is meant to be up
@export var still_mps: float = 0.1              # slower than this somebody stands
@export var lifted_from_m: float = 0.03         # a foot this much higher than at rest leaves the ground ...
@export var lifted_m: float = 0.16              # ... and here it is quite off it: it no longer tilts with the slope
@export var tilt_most_deg: float = 32.0
@export var stands_from: float = 0.62           # of the hips' height at rest: lower than this they sit, kneel or lie, and are left alone ...
@export var stands_at: float = 0.78             # ... and from here on both feet carry them


static func load_default() -> FeetOnGroundTuning:
	return load(PATH) as FeetOnGroundTuning
