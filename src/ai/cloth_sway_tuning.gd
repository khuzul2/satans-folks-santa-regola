class_name ClothSwayTuning
extends Resource
## The numbers of ClothSway: the pendulum that cloth is, how much the body's walk and the wind move it, and how often it is read.
## Lives in content/rules/cloth_sway.tres. A weight of 1 is blown out fully one way (about 17 degrees for a cloak).

const PATH: String = "res://content/rules/cloth_sway.tres"

@export var omega_rad_s: float = 4.2       # how quickly it swings: a period of 1.5 s
@export var zeta: float = 0.35             # damping: a swing is a third as far the next time it passes
@export var drag_per_mps: float = 0.185    # lean per metre a second of air past the body: 0.26 walking, 0.74 running
@export var inertia: float = 0.08          # weight per m/s2 of the anchor: what a start, a stop or a turn throws it
@export var behind_m: float = 0.2          # the anchor, behind spine_03: turning drags the cloth sideways
@export var velocity_smooth_s: float = 0.08     # the anchor's speed is smoothed, so that animation steps do not shake it
@export var most_speed_mps: float = 8.0    # faster than this is not taken for more
@export var wind_share: float = 1.6        # metres a second of air per unit of the world's wind vector
@export var breeze_per_wind: float = 0.25  # weight of the slow gusts per unit of wind
@export var limit_from: float = 0.7        # the lean is eased from here toward 1, which it never passes
@export var upright_dot: float = 0.85      # up vector of pelvis and chest against world up: from here on the cloth swings fully
@export var lying_dot: float = 0.5         # ... and from here down not at all
@export var gap_s: float = 0.5             # not updated for this long: at rest again
@export var teleport_m: float = 2.0        # the anchor moved farther in one update: put there, at rest
@export var roof_check_s: float = 0.5      # how often it is looked up whether the body stands in a building
@export var roof_fade_s: float = 1.0       # the wind dies away, or comes back, in this time
@export var far_fade_s: float = 0.3        # beyond the last ring the weights go to 0 in this time
@export var full_under_m: float = 8.0      # nearer the camera than this: every frame
@export var half_under_m: float = 15.0     # every 2nd frame
@export var quarter_under_m: float = 25.0  # every 4th frame; beyond, the cloth hangs still


static func load_default() -> ClothSwayTuning:
	return load(PATH) as ClothSwayTuning
