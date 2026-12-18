extends TestCase
## PM1-F3: the swinging leaf never carries or pushes a body. A player standing in the swing stops the leaf
## (every door scene type); and Player.set_look keeps the stored pitch in step with the head.

const PLAYER: String = "res://scenes/player/player.tscn"
const DOORS: Array[String] = [
	"res://scenes/world/props/door.tscn",
	"res://scenes/world/poi/inn_door.tscn",
	"res://scenes/world/props/village_door_flat.tscn",
	"res://scenes/world/props/village_door_round.tscn",
]

var _tree: SceneTree
var _port: SubViewport


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)


func after_each() -> void:
	_tree.root.remove_child(_port)
	_port.free()
	_port = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _floor() -> void:
	var f: StaticBody3D = StaticBody3D.new()
	var cs: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(20.0, 1.0, 20.0)
	cs.shape = box
	f.add_child(cs)
	f.position = Vector3(0.0, -0.5, 0.0)
	_port.add_child(f)


func _check_door(path: String, swing_z: float) -> void:
	_floor()
	var door: Door = (load(path) as PackedScene).instantiate() as Door
	door.door_id = StringName("door_test_swing_%d" % path.hash())
	_port.add_child(door)
	var p: Player = (load(PLAYER) as PackedScene).instantiate() as Player
	_port.add_child(p)
	p.global_position = Vector3(0.6, 0.05, swing_z)
	p.feed(PlayerCommand.new())
	await _frames(15)
	var before: Vector3 = p.global_position
	door.set_state(Enums.DoorState.OPEN)   # target +open angle: the leaf swings toward -Z
	await _frames(60)
	var moved: float = p.global_position.distance_to(before)
	if swing_z < 0.0:
		assert_true(door.is_blocked(), "%s: leaf held by the player in its swing" % path)
		assert_true(not door.is_settled(), "%s: leaf did not complete the swing through the player" % path)
	assert_true(moved < 0.02, "%s: player not displaced (moved %.3f m)" % [path, moved])
	# Step out of the way: the leaf finishes.
	p.global_position = Vector3(0.6, 0.05, 3.0)
	await _frames(60)
	assert_true(door.is_settled(), "%s: leaf completes once the way is clear" % path)
	assert_true(not door.is_blocked(), "%s: no longer blocked" % path)


func test_every_door_type_stops_for_a_player_in_the_swing() -> void:
	for path: String in DOORS:
		await _check_door(path, -0.6)
		for c: Node in _port.get_children():
			c.queue_free()
		await _frames(3)


func test_a_free_swing_is_not_blocked() -> void:
	await _check_door(DOORS[0], 2.0)


func test_set_look_sets_yaw_pitch_and_clamps() -> void:
	var p: Player = (load(PLAYER) as PackedScene).instantiate() as Player
	_port.add_child(p)
	await _frames(2)
	p.set_look(1.25, -0.3)
	assert_almost(p.rotation.y, 1.25, 0.0001, "yaw")
	assert_almost(p.head.rotation.x, -0.3, 0.0001, "pitch")
	p.set_look(0.0, 5.0)
	assert_true(p.head.rotation.x < 1.6 and p.head.rotation.x > 0.5, "pitch clamped %f" % p.head.rotation.x)
	p.set_look(0.0, 0.0)
	var c: PlayerCommand = PlayerCommand.new()
	c.look = Vector2(0.0, 0.001)
	p.feed(c)
	await _frames(2)
	assert_almost(p.head.rotation.x, 0.001, 0.01, "first mouse move after set_look does not snap")
