extends TestCase
## Files with meshes are read a few at a time. Each read keeps one of the engine's pool threads and waits for shaders that only those
## threads compile: with a pool full of readers the first start of a build stood still for good (TerrainConsts.reads_at_once).

const WAIT_MS: int = 60000                # by the clock: frames without a picture pass faster than anything is read


func test_the_ground_is_read_a_few_chunks_at_a_time_nearest_first() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var streamer: WorldStreamer = WorldStreamer.new()
	streamer.reads_max = 2
	tree.root.add_child(streamer)
	var most: int = 0
	var first: Array[Vector2i] = []
	streamer.chunk_loaded.connect(func(key: Vector2i) -> void: first.append(key))
	var until: int = Time.get_ticks_msec() + WAIT_MS
	while not streamer.is_settled() and Time.get_ticks_msec() < until:
		await tree.process_frame
		most = maxi(most, streamer._requested.size())
	assert_true(streamer.is_settled(), "all of the ground is in before long")
	assert_eq(most, 2, "read at once")
	assert_true(first.size() > 12, "the arrival and the village: %d chunks" % first.size())
	assert_true(streamer._distance_to(first[0], TerrainConsts.ARRIVAL_POINT) <= 0.0, "first the ground one stands on, not %s" % str(first[0]))
	streamer.queue_free()


func test_a_wave_is_read_ahead_a_few_files_at_a_time() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var warmup: AmbushWarmup = AmbushWarmup.new()
	warmup.reads_max = 1
	for file: String in ["c_7_7", "c_7_8", "c_8_7", "c_8_8"]:
		warmup._want("%s%s.tscn" % [TerrainConsts.CHUNK_DIR, file])
	tree.root.add_child(warmup)
	var most: int = 0
	var until: int = Time.get_ticks_msec() + WAIT_MS
	while not warmup.is_done() and Time.get_ticks_msec() < until:
		await tree.process_frame
		most = maxi(most, warmup._asked.size() - warmup.paths().filter(func(p: String) -> bool: return AmbushWarmup.held(p)).size())
	assert_true(warmup.is_done(), "all of it is in before long")
	assert_eq(most, 1, "read at once")
	warmup.queue_free()
	for path: String in warmup.paths():
		AmbushWarmup._held.erase(path)        # held for the whole run otherwise


## Whoever reads files on the pool keeps to `reads_at_once`: a new name here has to be looked at.
func test_nobody_else_reads_on_the_engine_pool() -> void:
	var found: Array[String] = []
	_scan("res://src", found)
	found.sort()
	var known: Array[String] = ["res://src/ai/ambush_warmup.gd", "res://src/audio/music_library.gd", "res://src/world/world_streamer.gd"]
	assert_eq(found, known, "music has no meshes, the others count what they ask for")


func _scan(dir: String, found: Array[String]) -> void:
	for sub: String in DirAccess.get_directories_at(dir):
		_scan("%s/%s" % [dir, sub], found)
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".gd") and FileAccess.get_file_as_string("%s/%s" % [dir, file]).contains("ResourceLoader.load_threaded_request("):
			found.append("%s/%s" % [dir, file])
