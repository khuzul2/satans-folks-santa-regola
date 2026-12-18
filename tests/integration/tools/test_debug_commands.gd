extends TestCase
## M0-15: every debug command runs through the registry and changes the state it names.

var _cmd: DebugCommands


func before_each() -> void:
	Game.new_game(1)
	_cmd = DebugCommands.new(Engine.get_main_loop() as SceneTree)
	_cmd.tree = null       # never quit or move real nodes inside the test runner


func test_shadow() -> void:
	var out: Array[String] = _cmd.run("shadow 4")
	assert_eq(Soul.shadow(), 4, "\n".join(out))
	assert_eq(_cmd.errors, 0)
	assert_eq(_cmd.run("shadow 9").size(), 1)
	assert_eq(_cmd.errors, 1)
	assert_eq(Soul.shadow(), 4)


func test_time() -> void:
	_cmd.run("time 22")
	assert_almost(Clock.now_hours(), 22.0, 0.01)
	_cmd.run("time 3.5")
	assert_almost(Clock.now_hours(), 3.5, 0.01)


func test_give() -> void:
	_cmd.run("give itm_test 2")
	assert_eq(Game.state.player.items[&"itm_test"], 2)
	_cmd.run("give itm_test")
	assert_eq(Game.state.player.items[&"itm_test"], 3)
	assert_eq(_cmd.errors, 0)


func test_sin() -> void:
	_cmd.run("sin lust 5")
	assert_eq(Soul.sin_value(Enums.Sin.LUST), 5)
	_cmd.run("sin pride 3")
	assert_eq(Soul.sin_value(Enums.Sin.PRIDE), 3)
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 0)
	_cmd.run("sin wrath 2")
	assert_eq(_cmd.errors, 1)


func test_spawn_without_spawner() -> void:
	var out: Array[String] = _cmd.run("spawn en_wolf 3")
	assert_true("not available yet" in out[0], out[0])
	assert_eq(_cmd.errors, 0)


func test_tp() -> void:
	_cmd.run("tp poi_inn")
	assert_eq(Game.state.player.position, Vector3(18.0, 0.0, 92.0))
	_cmd.run("tp 5 -7")
	assert_eq(Game.state.player.position, Vector3(5.0, 0.0, -7.0))
	_cmd.run("tp poi_nowhere")
	assert_eq(_cmd.errors, 1)


func test_weather() -> void:
	_cmd.run("weather storm")
	assert_eq(Game.state.time.weather, Enums.Weather.STORM)
	_cmd.run("weather clear")
	assert_eq(Game.state.time.weather, Enums.Weather.CLEAR)


func test_kill() -> void:
	_cmd.run("kill")
	assert_eq(Game.state.valley.ended_by, int(Enums.RunEnd.DEATH))
	assert_eq(Game.state.player.wound_points, 9)


func test_kill_npc() -> void:
	_cmd.run("kill npc_baker")
	assert_false(Game.npc(&"npc_baker").alive)


func test_seed() -> void:
	_cmd.run("seed 7")
	assert_eq(Game.state.valley.world_seed, 7)
	var a: int = Rng.stream(&"dbg").randi()
	_cmd.run("seed 7")
	assert_eq(Rng.stream(&"dbg").randi(), a)


func test_multi_and_unknown() -> void:
	_cmd.run_line("shadow 2; time 10; give itm_x 4")
	assert_eq(Soul.shadow(), 2)
	assert_almost(Clock.now_hours(), 10.0, 0.01)
	assert_eq(Game.state.player.items[&"itm_x"], 4)
	_cmd.run("frobnicate")
	assert_eq(_cmd.errors, 1)
	assert_true(_cmd.run("help").size() >= 10)


func test_quit_flag() -> void:
	_cmd.run("quit")
	assert_true(_cmd.quit_requested)


func test_cmd_arg_parsing() -> void:
	assert_eq(DebugBoot.cmd_from_args(PackedStringArray(["--x", "--cmd=shadow 4; time 22"])), "shadow 4; time 22")
	assert_eq(DebugBoot.cmd_from_args(PackedStringArray(["--cmd=\"time 5\""])), "time 5")
	assert_eq(DebugBoot.cmd_from_args(PackedStringArray([])), "")


func test_perf_probe_reports() -> void:
	var probe: PerfProbe = PerfProbe.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(probe)
	var f: Dictionary = probe.report()
	assert_true(f.has("gpu_ms") and f.has("cpu_ms") and f.has("draws") and f.has("prims") and f.has("actors"))
	assert_true(probe.last_line.begins_with("[PERF] frame"), probe.last_line)
	probe.queue_free()
