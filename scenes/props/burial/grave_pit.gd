class_name GravePit
extends Node3D
## One grave, dug and filled while one looks. Origin: ground level in the middle of the pit; it runs along Z, the head to -Z, the spoil heap on +X.
## `depth` 0 is untouched ground (nothing is drawn), then the turf is cut from the head end on (up to TURF), knee deep (KNEE), waist deep (WAIST),
## finished (1). `fill` puts the earth back; 1 is the fresh mound that stays. Both change without a jump, however little is added.
## The ground needs a hole: cut `cut_rect` out of its surface, the crumbled rim lies over the edge. No collision.

const TURF: float = 0.12
const KNEE: float = 0.40
const WAIST: float = 0.70
const DEEP_M: float = 1.5
## Share of the work -> metres of the floor under the ground.
const FLOORS: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.04, 0.10), Vector2(TURF, 0.15), Vector2(KNEE, 0.55), Vector2(WAIST, 1.0), Vector2(1.0, DEEP_M)]
const HALF: Vector2 = Vector2(0.5, 1.1)                  # the pit
const CUT: Vector2 = Vector2(0.54, 1.14)                 # the hole in the ground, wholly under the rim
const CLOSED: float = 0.97                               # from this fill on the mound covers everything: no hole any more
const MOUND_M: float = 0.24

@export_range(0.0, 1.0) var depth: float = 0.0:
	set(value):
		depth = clampf(value, 0.0, 1.0)
		_show()
@export_range(0.0, 1.0) var fill: float = 0.0:
	set(value):
		fill = clampf(value, 0.0, 1.0)
		_show()
@export_range(0, 1) var dead: int = 0:
	set(value):
		dead = clampi(value, 0, 1)
		_show()


func _ready() -> void:
	_show()


## Metres of the floor under the ground at `share` of the work.
static func metres(share: float) -> float:
	for i: int in range(1, FLOORS.size()):
		if share <= FLOORS[i].x:
			return lerpf(FLOORS[i - 1].y, FLOORS[i].y, inverse_lerp(FLOORS[i - 1].x, FLOORS[i].x, share))
	return DEEP_M


## How much of its length the pit has, from the head end: the turf is cut first.
func opened() -> float:
	return smoothstep(0.0, TURF, depth)


## The hole the ground needs, x and z in this node's own frame; no size before the first cut and once the mound lies over it.
func cut_rect() -> Rect2:
	if depth <= 0.0 or fill >= CLOSED:
		return Rect2()
	return Rect2(-CUT.x, -CUT.y, CUT.x * 2.0, CUT.y * 2.0 * opened())


## Where the feet of a man in it are (its own frame).
func floor_y() -> float:
	return lerpf(-metres(depth), MOUND_M, fill)


func _show() -> void:
	if not is_node_ready():
		return
	visible = depth > 0.0
	var box: Node3D = $StandIn as Node3D
	box.scale = Vector3(1.0, maxf(metres(depth) * (1.0 - fill), 0.01), maxf(opened(), 0.01))
	box.position = Vector3(0.0, 0.0, -HALF.y)
	var heap: Node3D = $Heap as Node3D
	heap.scale = Vector3.ONE * maxf(sqrt(depth) * (1.0 - fill), 0.01)
	($Dead as Node3D).visible = dead > 0
	($Dead as Node3D).position.y = floor_y() + 0.02
