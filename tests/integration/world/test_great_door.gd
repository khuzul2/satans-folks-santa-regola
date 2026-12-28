extends TestCase
## The great doors of the church: the left leaf opens into the nave for whoever comes from either side, wide enough for a body, and shut it
## lets no light by. Against the right wall, seven metres in, there is room for the confessional.

const CHURCH: String = "res://scenes/world/buildings/poi_church.tscn"
const BODY_RADIUS: float = 0.35
const BODY_HEIGHT: float = 1.8
const FLOOR: float = 0.13
const ALTAR_STEP_Z: float = -12.7          # where the step in front of the altar begins
const BOX: Vector3 = Vector3(1.2, 2.6, 2.2)
const BOX_WALL: Vector3 = Vector3(3.45, 0.0, PlaceLoader.CONFESSIONAL_AT.z)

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


func _door() -> Door:
	for node: Node in _church.find_children("*", "Door", true, false):
		if (node as Door).door_id == &"door_church":
			return node as Door
	return null


## Opens or shuts it as somebody standing at `z` would, and waits until it stands still.
func _use(door: Door, z: float) -> void:
	var actor: Node3D = Node3D.new()
	_church.add_child(actor)
	actor.position = Vector3(-0.5, 0.0, z)
	door.interactable.interacted.emit(actor)
	actor.free()
	for i: int in range(90):
		await _tree.physics_frame


## Whether a standing body gets straight from one side to the other, `x` beside the middle of the doors.
func _passes(x: float) -> bool:
	var body: CapsuleShape3D = CapsuleShape3D.new()
	body.radius = BODY_RADIUS
	body.height = BODY_HEIGHT
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = Layers.WORLD | Layers.DOOR
	query.transform = Transform3D(Basis.IDENTITY, Vector3(x, FLOOR + 0.03 + BODY_HEIGHT * 0.5, 0.6))
	query.motion = Vector3(0.0, 0.0, -4.0)
	return _tree.root.world_3d.direct_space_state.cast_motion(query)[0] > 0.999


func test_its_leaf_opens_into_the_nave_from_both_sides() -> void:
	await _setup()
	var door: Door = _door()
	assert_not_null(door, "the church has its great door")
	if door == null:
		return
	assert_false(door.locked or door.is_open(), "it starts shut, and unlocked")
	assert_false(_passes(-0.52), "shut it stops a body")
	for from: float in [0.5, -4.0]:
		await _use(door, from)
		assert_true(door.is_open() and door.is_settled(), "it opens")
		assert_true(door.leaf_dir().dot(Vector3.FORWARD) > 0.99, "into the nave, opened from z %.1f (%s)" % [from, door.leaf_dir()])
		for x: float in [-0.66, -0.52, -0.38]:
			assert_true(_passes(x), "a body gets in at x %.2f" % x)
		await _use(door, from)
		assert_false(door.is_open(), "it shuts again")


## Past the rims of the leaves too: from the yard's side into the nave and back, straight and aslant.
func test_no_light_gets_past_the_shut_doors() -> void:
	await _setup()
	var faces: PackedVector3Array = (_church.get_node("Mesh") as MeshInstance3D).mesh.get_faces()
	var door: Door = _door()
	for corner: Vector3 in (door.get_node("Leaf") as MeshInstance3D).mesh.get_faces():
		faces.append(door.position + corner)
	var solid: TriangleMesh = TriangleMesh.new()
	solid.create_from_faces(faces)
	var through: PackedStringArray = PackedStringArray()
	for from: Vector3 in [Vector3(0.0, 1.6, 0.6), Vector3(-0.9, 1.6, -0.6), Vector3(0.9, 1.6, -0.6), Vector3(-0.6, 0.35, 0.4), Vector3(0.6, 2.6, -0.3)]:
		for i: int in range(-24, 25):
			for j: int in range(1, 73):
				var to: Vector3 = Vector3(i * 0.05 + 0.003, 0.1 + j * 0.05, -1.45)
				if solid.intersect_segment(from, to).is_empty() or solid.intersect_segment(to, from).is_empty():
					through.append("%s > %s" % [from, to])
	assert_true(through.is_empty(), "%d rays get through: %s" % [through.size(), ", ".join(through.slice(0, 4))])


func test_the_confessional_has_room_at_the_right_wall() -> void:
	await _setup()
	var space: PhysicsDirectSpaceState3D = _tree.root.world_3d.direct_space_state
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = BOX - Vector3.ONE * 0.04
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = Layers.WORLD | Layers.DOOR
	query.transform = Transform3D(Basis.IDENTITY, BOX_WALL + Vector3(-BOX.x * 0.5 - 0.12, FLOOR + 0.02 + BOX.y * 0.5, 0.0))
	assert_true(space.intersect_shape(query, 2).is_empty(), "nothing stands there")
	for x: float in [-1.2, -0.7, -0.2]:
		for z: float in [-1.0, 0.0, 1.0]:
			var at: Vector3 = BOX_WALL + Vector3(x, 1.0, z)
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 2.0, Layers.WORLD))
			assert_false(hit.is_empty(), "there is a floor at %s" % at)
			if not hit.is_empty():
				var foot: Vector3 = hit["position"]
				assert_almost(foot.y, FLOOR, 0.02, "level with the nave's")


## The real box where PlaceLoader puts it: off the wall, reached from the open door, and room to stand where one steps out of it.
func test_the_confessional_is_reached_and_left() -> void:
	await _setup()
	var box: Node3D = (load(PlaceLoader.CONFESSIONAL_SCENE) as PackedScene).instantiate() as Node3D
	box.position = PlaceLoader.CONFESSIONAL_AT
	box.rotation.y = deg_to_rad(PlaceLoader.CONFESSIONAL_YAW_DEG)
	_church.add_child(box)
	await _use(_door(), 0.6)
	var body: CapsuleShape3D = CapsuleShape3D.new()
	body.radius = BODY_RADIUS
	body.height = BODY_HEIGHT
	var space: PhysicsDirectSpaceState3D = _tree.root.world_3d.direct_space_state
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = Layers.WORLD | Layers.DOOR
	var lift: Vector3 = Vector3.UP * (0.03 + BODY_HEIGHT * 0.5)
	var out: Vector3 = (box.find_child("Exit", true, false) as Node3D).global_position
	assert_almost(out.y, FLOOR, 0.05, "on the floor")
	assert_true(out.x < PlaceLoader.CONFESSIONAL_AT.x - 1.0, "on the nave's side: %s" % out)
	query.transform = Transform3D(Basis.IDENTITY, out + lift)
	assert_true(space.intersect_shape(query, 2).is_empty(), "room to stand at %s" % out)
	var inside: Vector3 = Vector3(-0.5, FLOOR, -3.0)
	query.transform = Transform3D(Basis.IDENTITY, inside + lift)
	query.motion = out - inside
	assert_true(space.cast_motion(query)[0] > 0.999, "a free way to it from the door")
	query.motion = Vector3(0.0, 0.0, ALTAR_STEP_Z + BODY_RADIUS + 0.02 - inside.z)
	assert_true(space.cast_motion(query)[0] > 0.999, "and past it to the altar's step")
