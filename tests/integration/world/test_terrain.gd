extends TestCase
## M1-07: the built terrain can be walked, has real holes and keeps the player inside.
## Test methods await physics frames; the runner must await test_* calls.

var _prover: TerrainProver


func before_each() -> void:
	_prover = TerrainProver.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(_prover)
	assert_true(_prover.setup(), "slice_world.tscn and the height field load")
	await _prover.wait_physics(5)


func after_each() -> void:
	_prover.queue_free()


func test_walk_arrival_to_well() -> void:
	var result: Dictionary = await _prover.walk_road()
	var ok: bool = result["ok"]
	var message: String = result["message"]
	assert_true(ok, "capsule walks (0,470) to the well: %s" % message)


func test_balls_fall_through_holes_and_rest_elsewhere() -> void:
	var result: Dictionary = await _prover.ball_proof()
	var ok: bool = result["ok"]
	var message: String = result["message"]
	assert_true(ok, "balls: %s" % message)


func test_boundary_turns_walkers_back() -> void:
	var result: Dictionary = await _prover.edge_proof()
	var ok: bool = result["ok"]
	var message: String = result["message"]
	assert_true(ok, "boundary: %s" % message)


func test_holes_are_marked_in_data() -> void:
	var field: HeightField = HeightField.load_default()
	assert_true(field != null, "height field loads")
	assert_true(field.hole_rects.size() >= 2, "crypt stair and test hole exist")
	var test_count: int = 0
	for flag: bool in field.hole_is_test:
		if flag:
			test_count += 1
	assert_true(test_count == 1, "exactly one hole is marked test")
