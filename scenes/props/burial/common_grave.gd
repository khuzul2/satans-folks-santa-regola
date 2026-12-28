class_name CommonGrave
extends Node3D
## The common grave: 4.5 m along X, 2.2 m along Z, 1.6 m deep. Origin: ground level in its middle; the spoil heap lies on -Z, the bearers swing
## the dead in from the +Z edge (`swing_from`). `depth` as in GravePit. `dead`: how many lie in it; `landing(i)` says where the i-th comes to
## rest. The first dozen lie on the floor as they were thrown, later ones on the layer of lime and earth that rises over the older.

const LONG_M: float = 4.5
const WIDE_M: float = 2.2
const DEEP_M: float = 1.6
const MOST: int = 60
const SINGLE: int = 12                                   # so many lie to be seen one by one; the older ones are under the layer
const TOP_M: float = 0.5                                 # the layer never comes nearer to the rim
const EARTH_M: float = 0.2
const CUT: Vector2 = Vector2(2.29, 1.14)
const TURF: float = 0.12
const FLOORS: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.04, 0.10), Vector2(TURF, 0.15), Vector2(0.40, 0.55), Vector2(0.70, 1.05), Vector2(1.0, DEEP_M)]

@export_range(0.0, 1.0) var depth: float = 0.0:
	set(value):
		depth = clampf(value, 0.0, 1.0)
		_show()
@export_range(0, MOST) var dead: int = 0:
	set(value):
		dead = clampi(value, 0, MOST)
		_show()
@export_range(0.0, 1.0) var earth: float = 0.0:          # the thin layer over the last ones
	set(value):
		earth = clampf(value, 0.0, 1.0)
		_show()

var _lying: Array[WrappedDead] = []


func _ready() -> void:
	_show()


static func metres(share: float) -> float:
	for i: int in range(1, FLOORS.size()):
		if share <= FLOORS[i].x:
			return lerpf(FLOORS[i - 1].y, FLOORS[i].y, inverse_lerp(FLOORS[i - 1].x, FLOORS[i].x, share))
	return DEEP_M


func opened() -> float:
	return smoothstep(0.0, TURF, depth)


## The hole the ground needs, x and z in this node's own frame; it grows from the -X end.
func cut_rect() -> Rect2:
	return Rect2(-CUT.x, -CUT.y, CUT.x * 2.0 * opened(), CUT.y * 2.0) if depth > 0.0 else Rect2()


## Where the feet of a man in it are (its own frame): on the bare floor, or on the layer.
func floor_y() -> float:
	return -metres(depth) + layer_m(dead)


## How high the layer of the older dead, lime and earth stands over the floor with `n` in the grave.
static func layer_m(n: int) -> float:
	return (DEEP_M - TOP_M) * float(maxi(n - SINGLE, 0)) / float(MOST - SINGLE)


## Where the `i`-th (from 0) comes to rest, in this node's own frame; as a WrappedDead stands: the middle of the body, the head to -Z.
func landing(i: int) -> Transform3D:
	var k: int = clampi(i, 0, MOST - 1)
	var x: float = -1.25 + 0.83 * float((k * 2) % 4) + 0.2 * sin(float(k) * 2.1)
	var z: float = 0.55 * sin(float(k) * 1.7)
	var yaw: float = PI * 0.5 + 0.5 * sin(float(k) * 2.9)
	@warning_ignore("integer_division")
	var high: float = 0.14 + 0.2 * float(k / 4) if k < SINGLE else 0.6 + layer_m(k)
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, minf(-DEEP_M + high, -TOP_M), z))


## The place of the two bearers who swing in the `i`-th, as BurialPair has it: -Z to the head of the dead, the grave on +X.
func swing_from(i: int) -> Transform3D:
	var x: float = clampf(landing(i).origin.x, -1.3, 1.3)
	return Transform3D(Basis(Vector3(0.0, 0.0, -1.0), Vector3.UP, Vector3(1.0, 0.0, 0.0)), Vector3(x, 0.0, WIDE_M * 0.5 + 0.55))


func _show() -> void:
	if not is_node_ready():
		return
	visible = depth > 0.0
	var box: Node3D = $StandIn as Node3D
	box.scale = Vector3(maxf(opened(), 0.01), maxf(metres(depth), 0.01), 1.0)
	($Heap as Node3D).scale = Vector3.ONE * maxf(sqrt(depth), 0.01)
	var layer: Node3D = $Layer as Node3D
	layer.visible = dead > SINGLE or earth > 0.0
	layer.position.y = -metres(depth) + layer_m(dead) + earth * EARTH_M
	var first: int = maxi(dead - SINGLE, 0)
	while _lying.size() < mini(dead, SINGLE):
		var one: WrappedDead = (load("res://scenes/props/burial/wrapped_dead.tscn") as PackedScene).instantiate() as WrappedDead
		add_child(one)
		_lying.append(one)
	while _lying.size() > mini(dead, SINGLE):
		_lying[_lying.size() - 1].queue_free()
		_lying.resize(_lying.size() - 1)
	for i: int in range(_lying.size()):
		_lying[i].variant = (first + i) % 3
		_lying[i].transform = landing(first + i)
