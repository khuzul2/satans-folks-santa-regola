class_name NamedStonesTuning
extends Resource
## Numbers of the named stones (game-design.md 3): how they stand, and when Pontirol may move.

const PATH: String = "res://content/rules/named_stones.tres"

@export_group("Standing")
@export var tilt_share: float = 0.35            # how much of the ground's slope the stone leans with
@export var tilt_max_deg: float = 7.0
@export var sink_m: float = 0.08                # the models carry their own foot under the ground
@export_group("Pontirol")
@export var move_chance: float = 0.5            # at each Compline
@export var view_margin_deg: float = 12.0       # the camera's frustum is grown by this
@export var sight_max_m: float = 220.0          # farther than this nothing is noticed
@export var near_m: float = 14.0                # nearer than this he is noticed behind the player's back too
@export var seen_max_m: float = 90.0            # this near and in view, the map learns where he is
@export var body_clear_m: float = 2.0           # beyond the stone's foot nobody and nothing may lie where he arrives
@export var tick_s: float = 0.25
