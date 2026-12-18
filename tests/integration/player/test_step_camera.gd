extends TestCase
## PM1-R2-D: the camera does not pop when the step assist lifts the body: the head height changes by at
## most 40 mm per physics frame on the 0.35 m and 0.20 m stair flights of the movement yard, and the head
## ends at the standing eye height above the floor.

const YARD: String = "res://scenes/arenas/movement_yard.tscn"
const PLAYER: String = "res://scenes/player/player.tscn"
const MAX_JUMP_M: float = 0.04

var _root: Node
var _p: Player
var _tree: SceneTree


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


## Runs the flight and returns [max per-frame head jump, final eye height above the feet, body rise].
func _climb(lane: String, stop_z: float) -> Array[float]:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	var yard: Node3D = (load(YARD) as PackedScene).instantiate() as Node3D
	_root.add_child(yard)
	_p = (load(PLAYER) as PackedScene).instantiate() as Player
	_root.add_child(_p)
	var marker: Marker3D = yard.get_node("Lanes/" + lane) as Marker3D
	_p.global_position = marker.global_position + Vector3(0.0, 0.02, 0.0)
	_p.feed(PlayerCommand.new())
	for i: int in range(8):
		await _tree.physics_frame
	var y0: float = _p.global_position.y
	var last: float = _p.head.global_position.y
	var worst: float = 0.0
	_p.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
	for i: int in range(500):
		await _tree.physics_frame
		var now: float = _p.head.global_position.y
		worst = maxf(worst, absf(now - last))
		last = now
		if _p.global_position.z < stop_z:
			break
	_p.feed(PlayerCommand.new())
	for i: int in range(60):
		await _tree.physics_frame
	return [worst, _p.head.global_position.y - _p.global_position.y, _p.global_position.y - y0]


func test_035_flight_has_no_camera_pop() -> void:
	var r: Array[float] = await _climb("Stairs035", -9.0)
	assert_true(r[2] > 0.9, "the flight was climbed: rise %.2f" % r[2])
	assert_true(r[0] <= MAX_JUMP_M, "head moved %.0f mm in one frame on 0.35 m steps" % (r[0] * 1000.0))
	assert_almost(r[1], 1.62, 0.03, "head back at the standing eye height")


func test_020_flight_has_no_camera_pop() -> void:
	var r: Array[float] = await _climb("Stairs020", -9.5)
	assert_true(r[2] > 0.9, "the flight was climbed: rise %.2f" % r[2])
	assert_true(r[0] <= MAX_JUMP_M, "head moved %.0f mm in one frame on 0.20 m steps" % (r[0] * 1000.0))
	assert_almost(r[1], 1.62, 0.03, "head back at the standing eye height")
