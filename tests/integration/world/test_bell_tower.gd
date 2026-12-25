extends TestCase
## The bell tower as it stands in the village, baked: higher than the nave, its bell between the lamps, its door opens on a way in.

const CHURCH: String = "res://scenes/world/buildings/poi_church.tscn"
const AXIS: Vector2 = Vector2(-6.0, -3.0)
const BODY_RADIUS: float = 0.35
const BODY_HEIGHT: float = 1.75
const FLOOR: float = 0.1
const ARCHES: float = 1.2                 # half the width of a pair of arches

var _tree: SceneTree
var _church: Node3D


func _setup() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_church = (load(CHURCH) as PackedScene).instantiate() as Node3D
	_tree.root.add_child(_church)
	for i: int in range(3):
		await _tree.physics_frame


func after_each() -> void:
	if _church != null:
		_church.free()
		_church = null
	Game.new_game(1)


func test_it_stands_over_the_nave() -> void:
	await _setup()
	var tower: float = 0.0
	var ridge: float = 0.0
	for p: Vector3 in (_church.get_node("Mesh") as MeshInstance3D).mesh.get_faces():
		if maxf(absf(p.x - AXIS.x), absf(p.z - AXIS.y)) < 1.5:
			tower = maxf(tower, p.y)
		elif absf(p.x) < 1.0 and p.z < -2.0:
			ridge = maxf(ridge, p.y)
	assert_true(ridge > 8.0 and tower > ridge * 1.8, "the tower ends at %.1f m, the nave's ridge at %.1f m" % [tower, ridge])


func test_the_bell_lamp_hangs_under_the_bell_in_the_open_storey() -> void:
	await _setup()
	var lamps: Array[Node] = _church.find_children("belfry_lamp*", "OmniLight3D", true, false)
	assert_eq(lamps.size(), 1, "one lamp at the bell")
	if lamps.size() != 1:
		return
	var at: Vector3 = (lamps[0] as Node3D).position
	assert_true(absf(at.x - AXIS.x) < 0.3 and absf(at.z - AXIS.y) < 0.3, "on the tower's axis (%s)" % at)
	assert_true(at.y > 14.3 and at.y < 16.3, "between sill and spring of the arches (%.1f m)" % at.y)
	assert_almost((lamps[0] as OmniLight3D).omni_range, 38.0, 0.01, "its reach is the old one")


## The high lantern hangs off the corner: seen from the yard and the square it hides neither the arches nor the bell.
func test_the_high_lantern_hangs_clear_of_the_arches() -> void:
	await _setup()
	var lamps: Array[Node] = _church.find_children("dormer_lamp*", "OmniLight3D", true, false)
	assert_eq(lamps.size(), 1, "one high lantern")
	if lamps.size() != 1:
		return
	var at: Vector3 = (lamps[0] as Node3D).position
	for eye: Vector3 in [Vector3(0.6, 1.7, 13.4), Vector3(2.5, 1.7, 42.0), Vector3(2.2, 1.7, 53.0), Vector3(-2.2, 15.2, 7.5)]:
		var front: float = AXIS.y + 2.0
		var x: float = lerpf(eye.x, at.x, (eye.z - front) / (eye.z - at.z)) - AXIS.x      # where it lies on the front wall, seen from there
		assert_true(x > ARCHES + 0.2, "from %s it shows %.2f m right of the axis, the arches end at %.2f" % [eye, x, ARCHES])


## The way of a body from the yard through the doorway, 0 to 1.
func _way_in(at: Vector3) -> float:
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = BODY_RADIUS
	shape.height = BODY_HEIGHT
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = Layers.WORLD | Layers.DOOR
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3(0.0, FLOOR + 0.03 + BODY_HEIGHT * 0.5, 1.4))
	query.motion = Vector3(0.0, 0.0, -2.4)
	return _tree.root.world_3d.direct_space_state.cast_motion(query)[0]


func test_the_door_shuts_the_tower_and_opens_it() -> void:
	await _setup()
	var doors: Array[Node] = _church.find_children("door_church_tower*", "", true, false)
	assert_eq(doors.size(), 1, "one tower door")
	if doors.size() != 1:
		return
	var door: Door = doors[0] as Door
	assert_eq(door.door_id, &"door_church_tower")
	var middle: Vector3 = door.position + Vector3(0.6, 0.0, 0.0)
	assert_true(_way_in(middle) < 0.6, "the shut door stops a body")
	door.set_state(Enums.DoorState.OPEN)
	for i: int in range(240):
		if door.is_settled():
			break
		await _tree.physics_frame
	await _tree.physics_frame
	assert_true(door.is_settled(), "the door swings open")
	assert_almost(_way_in(middle), 1.0, 0.001, "a body walks through the open door")
