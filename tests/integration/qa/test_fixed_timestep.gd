extends TestCase
## QA-01: tests run under `--fixed-fps 60` (gd.py adds it): every rendered and every physics frame is exactly
## 1/60 s of game time, whatever the wall clock does. Game-time tests (lock pick 6.0 s, clock, coyote time)
## count frames/deltas and rely on this. Engine.time_scale stays 1.0 (architecture.md 5.2).

const FRAMES: int = 120


class DeltaProbe extends Node:
	var process_deltas: Array[float] = []
	var physics_deltas: Array[float] = []

	func _process(delta: float) -> void:
		process_deltas.append(delta)

	func _physics_process(delta: float) -> void:
		physics_deltas.append(delta)


func test_frames_are_exactly_one_sixtieth_second() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var probe: DeltaProbe = DeltaProbe.new()
	tree.root.add_child(probe)
	for i: int in range(FRAMES):
		await tree.process_frame
	probe.queue_free()
	assert_true(probe.process_deltas.size() >= FRAMES - 1, "_process ran every frame (%d)" % probe.process_deltas.size())
	assert_true(probe.physics_deltas.size() >= FRAMES - 2, "_physics_process ran every frame (%d)" % probe.physics_deltas.size())
	for d: float in probe.process_deltas:
		assert_almost(d, 1.0 / 60.0, 0.000001)
	for d: float in probe.physics_deltas:
		assert_almost(d, 1.0 / 60.0, 0.000001)
	assert_eq(Engine.physics_ticks_per_second, 60)
	assert_almost(Engine.time_scale, 1.0)
