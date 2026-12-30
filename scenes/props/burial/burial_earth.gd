class_name BurialEarth
extends Node3D
## What a man's grave (GravePit) and the common one (CommonGrave) share: the forged earth of tools/forge/forge_graves.py under `Earth` (Walls,
## Floor, Rim, Heap) and how it is moved. The walls stand at their full depth from the start, hidden below the floor; the floor sinks as they dig.
## Nothing jumps, however little `depth` is changed. Heap and rim follow the ground's slope (`fit_ground`), the floor stays level.

const TURF: float = 0.12                                 # of `depth`: the turf is cut, from one end to the other
const KNEE: float = 0.40
const WAIST: float = 0.70
const RIM_FLAT: float = 0.35                             # the rim's shape `flat`: this share of its height
const STEPS: Array[float] = [0.0, 0.12, 0.35, 0.66, 1.0]  # the heap's shapes, by the share of its earth (heap_steps of the recipe)
const FLOOR_GAIN: float = 0.60                           # the floor's own tone where no light is left
const FLOOR_MIRROR: float = 0.35                         # how much it mirrors the sky at the top (`specular` of its earth): down there it does so less, or it shone paler than linen
const DARK: Array[Vector2] = [Vector2(0.0, 1.0), Vector2(0.15, 0.94), Vector2(0.55, 0.72), Vector2(1.0, 0.54), Vector2(1.6, 0.42)]      # metres down -> light on the floor

@export_range(0.0, 1.0) var depth: float = 0.0:
	set(value):
		depth = clampf(value, 0.0, 1.0)
		_changed()

## The ground's rise per metre along x and z, at most 6 degrees either way.
var slope: Vector2 = Vector2.ZERO:
	set(value):
		slope = value.limit_length(0.12)
		_changed()

var _floor_mat: ShaderMaterial

@onready var ground: Node3D = $Earth
@onready var walls: MeshInstance3D = $Earth/Walls
@onready var bed: MeshInstance3D = $Earth/Floor
@onready var rim: MeshInstance3D = $Earth/Rim
@onready var heap: MeshInstance3D = $Earth/Heap


func _ready() -> void:
	_floor_mat = bed.mesh.surface_get_material(0).duplicate() as ShaderMaterial
	bed.set_surface_override_material(0, _floor_mat)
	RainCover.leave_out(self)                              # its shapes are what the digging changes
	_show()


## Lays rim and heap on uneven ground. `height_at` takes a place in the world (Vector2: x, z) and gives the height of the ground there.
func fit_ground(height_at: Callable) -> void:
	var out: Rect2 = _footprint()
	var s: Vector3 = Vector3.ZERO                          # least squares of a plane through this node's origin, on a grid that is even both ways
	for i: int in range(5):
		for j: int in range(5):
			var p: Vector2 = Vector2(float(i) - 2.0, float(j) - 2.0) * out.size * 0.25
			var at: Vector3 = global_transform * Vector3(p.x, 0.0, p.y)
			var h: float = height_at.call(Vector2(at.x, at.z))
			s += Vector3(p.x * h, p.y * h, 0.0)
	slope = Vector2(s.x / (out.size.x * out.size.x * 0.125 * 25.0), s.y / (out.size.y * out.size.y * 0.125 * 25.0))


## The hole the ground needs under it (x, z in its own frame); no size where there is none.
func cut_rect() -> Rect2:
	return Rect2()


## Where the feet of a man in it are (its own frame).
func floor_y() -> float:
	return 0.0


## How much of its length is open: the turf is cut first.
func opened() -> float:
	return smoothstep(0.0, TURF, depth)


## The first crumbs grow out of the ground.
func _raised() -> float:
	return maxf(smoothstep(0.0, 0.03, depth), 0.001)


## Straight lines between the points of `table`.
static func along(table: Array[Vector2], x: float) -> float:
	for i: int in range(1, table.size()):
		if x <= table[i].x:
			return lerpf(table[i - 1].y, table[i].y, inverse_lerp(table[i - 1].x, table[i].x, x))
	return table[table.size() - 1].y


## The rim grows out of the ground, low while only the turf is cut. By its shape, not by a scale: that would turn its normals the wrong way.
func _raise_rim() -> void:
	var high: float = lerpf(RIM_FLAT, 1.0, smoothstep(0.0, KNEE, depth)) * _raised()
	rim.set_blend_shape_value(0, (1.0 - high) / (1.0 - RIM_FLAT))


## A wrapped one down here gets this share of the light (WrappedDead.light).
static func light_at(metres_down: float) -> float:
	return along(DARK, maxf(metres_down, 0.0))


func _footprint() -> Rect2:
	return Rect2(-1.0, -1.0, 2.0, 2.0)


func _show() -> void:
	pass


func _changed() -> void:
	if is_node_ready():
		_show()


## The ground's slope as a basis: what stands upright still does.
func _leaning() -> Basis:
	return Basis(Vector3(1.0, slope.x, 0.0), Vector3.UP, Vector3(0.0, slope.y, 1.0))


## The floor `level` over the ground, level itself, or as the ground lies by the share `tilted`. `shape`: its share of the length.
func _lay_bed(shape: Transform3D, level: float, tilted: float) -> void:
	var on: Basis = Basis(Vector3(1.0, slope.x * tilted, 0.0), Vector3.UP, Vector3(0.0, slope.y * tilted, 1.0))
	bed.transform = Transform3D(_leaning().inverse(), Vector3.ZERO) * Transform3D(on, Vector3.UP * level) * shape
	_dim(_floor_mat, -level)


## Earth that lies so far down.
static func _dim(earth_mat: ShaderMaterial, metres_down: float) -> void:
	var lit: float = light_at(metres_down)
	earth_mat.set_shader_parameter(&"value_gain", lerpf(FLOOR_GAIN, 1.0, lit))
	earth_mat.set_shader_parameter(&"specular", FLOOR_MIRROR * lit)


func _pile(earth_share: float) -> void:
	var share: float = clampf(earth_share, 0.0, 1.0)
	heap.visible = share > 0.0
	for i: int in range(1, STEPS.size()):
		var w: float = 0.0
		if share > STEPS[i - 1] and share <= STEPS[i]:
			w = inverse_lerp(STEPS[i - 1], STEPS[i], share)
		elif i + 1 < STEPS.size() and share > STEPS[i] and share < STEPS[i + 1]:
			w = 1.0 - inverse_lerp(STEPS[i], STEPS[i + 1], share)
		heap.set_blend_shape_value(i - 1, w)
