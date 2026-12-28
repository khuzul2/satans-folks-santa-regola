class_name NeedleTuning
extends Resource
## The picture of a temptation check (game-design.md 4). The needle runs on a track from -1 to 1; the band's share of it is
## SinRules.band_width, so the needle is inside while it is no farther from the middle than that share. Values live in
## content/rules/needle.tres.

const PATH: String = "res://content/rules/needle.tres"

@export var lean_speed: float = 0.0          # track units/s the needle always pulls to one side
@export var wobble_speed: float = 0.0        # ...plus or minus this, less than the lean: it never pulls back by itself
@export var wobble_hz: float = 0.0
@export var off_centre_gain: float = 0.0     # the further out, the harder it pulls
@export var push_speed: float = 0.0          # track units/s of A, D or the pad's stick, held full
@export var look_gain: float = 0.0           # track units per radian the mouse would have turned the head
@export var sweep_period_s: float = 0.0      # the single timed press: the needle swings from side to side
@export var sweep_reach: float = 0.0
