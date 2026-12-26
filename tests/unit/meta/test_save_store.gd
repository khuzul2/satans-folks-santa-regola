extends TestCase
## M3-13: the files of a valley (architecture.md 9): round trip through real files, every broken-file case, the versions,
## the run after a death, and which command lines save at all.

const GOLDEN: String = "res://tests/golden/saves/valley_v1.json"
const SLOT: StringName = &"valley_1"

var _dir: String
var _store: SaveStore


func before_each() -> void:
	_dir = OS.get_cache_dir().path_join("sfsr_save_test_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_dir)
	_store = SaveStore.new(_dir)


func after_each() -> void:
	SaveStore.disk_room_bytes = -1
	for d: String in DirAccess.get_directories_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(d))
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)


func _golden() -> String:
	return FileAccess.get_file_as_string(GOLDEN)


func _state(day: int) -> String:
	var s: GameState = GameState.from_json(_golden())
	s.time.day = day
	return s.to_json()


func _put(file: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(file, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _day(read: SaveStore.Result) -> int:
	return GameState.from_dict(read.data).time.day if read.status == SaveStore.Status.OK else -1


func test_golden_version_1_loads_and_keeps_every_value() -> void:
	_put(_store.path(SLOT), _golden())
	var read: SaveStore.Result = _store.read(SLOT)
	assert_eq(read.status, SaveStore.Status.OK)
	var s: GameState = GameState.from_dict(read.data)
	assert_eq(s.version, GameState.CURRENT_VERSION)
	assert_eq(s.to_json(), _golden(), "nothing of the version 1 file is lost or changed")
	assert_eq(s.valley.world_seed, 9007199254740993, "64-bit seed")
	assert_eq(s.rng[&"weather"], -5764607523034234880, "64-bit stream state")
	assert_eq(s.player.position, Vector3(12.5, 3.25, 88.0))
	assert_eq(s.world.doors[&"door_inn_room"], 2)
	assert_eq(s.world.evidence[0].subject_id, &"amb_07")
	assert_false(s.npcs[&"amb_07"].alive)


func test_migrations_run_step_by_step_and_refuse_what_they_cannot() -> void:
	var steps: Dictionary[int, Callable] = {
		1: func(d: Dictionary) -> Dictionary:
			d["a"] = 1
			return d,
		2: func(d: Dictionary) -> Dictionary:
			var a: int = d["a"]
			d["b"] = a + 1
			return d,
	}
	var out: Dictionary = SaveMigrations.migrate({"version": 1}, steps, 3)
	assert_eq(out.get("version"), 3)
	assert_eq(out.get("b"), 2)
	assert_true(SaveMigrations.migrate({"version": 4}, steps, 3).is_empty(), "a newer game wrote it")
	assert_true(SaveMigrations.migrate({}, steps, 3).is_empty(), "no version")
	steps.erase(2)
	assert_true(SaveMigrations.migrate({"version": 1}, steps, 3).is_empty(), "a step is missing")


func test_write_keeps_the_file_before_and_leaves_no_tmp() -> void:
	var file: String = _store.path(SLOT)
	assert_eq(SaveStore.write_atomic(file, _state(1)), OK)
	assert_eq(SaveStore.write_atomic(file, _state(2)), OK)
	assert_eq(_day(_store.read(SLOT)), 2)
	assert_false(FileAccess.file_exists(file + SaveStore.TMP))
	assert_eq(JsonUtil.get_int(JsonUtil.get_dict(SaveStore.parse(FileAccess.get_file_as_string(file + SaveStore.BAK)), "time"), "day"), 1)


func test_the_writer_thread_leaves_the_last_text() -> void:
	var writer: SaveWriter = SaveWriter.new()
	for day: int in range(1, 21):
		writer.push(_store.path(SLOT), _state(day))
	writer.drain()
	assert_eq(_day(_store.read(SLOT)), 20)
	writer.stop()


func test_rubbish_in_the_main_file_goes_to_tmp_and_is_kept() -> void:
	var file: String = _store.path(SLOT)
	_put(file, "not a save \u0001\u0002{{")
	_put(file + SaveStore.TMP, _state(5))
	_put(file + SaveStore.BAK, _state(4))
	var read: SaveStore.Result = _store.read(SLOT)
	assert_eq(_day(read), 5, "the .tmp holds the newest state")
	assert_eq(read.kept.size(), 1)
	assert_true(read.kept[0].contains(".broken"), str(read.kept))
	assert_eq(FileAccess.get_file_as_string(read.kept[0]), "not a save \u0001\u0002{{", "kept as it was")
	assert_true(FileAccess.file_exists(file), "the .tmp state now stands as the main file")
	assert_false(FileAccess.file_exists(file + SaveStore.TMP))


func test_cut_short_main_and_tmp_fall_back_to_bak() -> void:
	var file: String = _store.path(SLOT)
	_put(file, _state(6).left(300))
	_put(file + SaveStore.TMP, _state(7).left(10))
	_put(file + SaveStore.BAK, _state(4))
	var read: SaveStore.Result = _store.read(SLOT)
	assert_eq(_day(read), 4)
	assert_eq(read.kept.size(), 2)


func test_a_missing_main_loads_tmp_before_bak() -> void:
	var file: String = _store.path(SLOT)
	_put(file + SaveStore.TMP, _state(9))
	_put(file + SaveStore.BAK, _state(8))
	assert_eq(_day(_store.read(SLOT)), 9, "died between the two renames: .bak would undo what .tmp holds")


func test_a_good_main_wins_over_a_stale_tmp() -> void:
	var file: String = _store.path(SLOT)
	_put(file, _state(3))
	_put(file + SaveStore.TMP, _state(7).left(100))
	var read: SaveStore.Result = _store.read(SLOT)
	assert_eq(_day(read), 3)
	assert_true(read.kept.is_empty())


func test_nothing_readable_touches_nothing_until_told() -> void:
	var file: String = _store.path(SLOT)
	_put(file, "{}")
	_put(file + SaveStore.BAK, _state(2).left(200))
	var read: SaveStore.Result = _store.read(SLOT)
	assert_eq(read.status, SaveStore.Status.UNREADABLE)
	assert_true(FileAccess.file_exists(file) and FileAccess.file_exists(file + SaveStore.BAK), "left where they are")
	var kept: Array[String] = _store.keep_aside(read.unreadable)
	assert_eq(kept.size(), 2)
	assert_eq(_store.read(SLOT).status, SaveStore.Status.NONE)
	assert_eq(FileAccess.get_file_as_string(kept[0]), "{}")


func test_current_valley_and_a_lost_pointer() -> void:
	assert_true(_store.current().is_empty())
	_put(_store.path(&"valley_2"), _state(1))
	assert_eq(_store.current().get("slot"), &"valley_2", "no pointer: the valley there is, not a new one")
	_store.set_current(&"valley_3", 77)
	assert_eq(_store.current().get("slot"), &"valley_3")
	assert_eq(_store.current().get("seed"), 77)


func test_three_valleys_and_a_fourth_retires_one_without_deleting() -> void:
	for slot: StringName in SaveStore.SLOTS:
		assert_eq(_store.free_slot(), slot)
		_put(_store.path(slot), _state(1))
	var freed: StringName = _store.free_slot(&"valley_1")
	assert_ne(freed, &"valley_1", "never the one being left")
	assert_false(_store.has_files(freed))
	var retired: int = 0
	for f: String in DirAccess.get_files_at(_dir):
		retired += 1 if f.contains(".retired") else 0
	assert_eq(retired, 1)


func test_the_run_after_a_death() -> void:
	var old: GameState = GameState.from_json(_golden())
	old.run.flags[NextRun.RUN_OVER] = 1
	old.valley.deaths = 2
	old.npcs[&"amb_02"] = NpcState.new()
	var next: GameState = NextRun.make(old, 18.5)
	assert_eq(next.valley.run_number, 3)
	assert_eq(next.valley.deaths, 2, "Game.end_run had counted it")
	assert_eq(next.valley.world_seed, old.valley.world_seed)
	assert_eq(next.valley.dead_npcs.size(), 1)
	assert_eq(next.time.day, 4)
	assert_eq(next.time.hour, 18.5)
	assert_eq(next.player.wound_points, 0)
	assert_eq(next.player.items.size(), 0)
	assert_eq(next.run.shadow_points, 0)
	assert_eq(next.run.flags.keys(), [ValleyCalendar.RUN_START], "only the run's own first day (LORE-5)")
	assert_eq(next.run.flags[ValleyCalendar.RUN_START], 4)
	assert_true(next.npcs.has(&"amb_07") and not next.npcs.has(&"amb_02"), "the dead stay dead; the living forget")
	assert_eq(next.world.doors.size(), 2)
	assert_eq(next.world.containers.size(), 1)
	assert_true(next.world.evidence.is_empty())
	old.run.flags.erase(NextRun.RUN_OVER)
	old.player.wound_points = 9
	assert_true(NextRun.is_over(old, 9), "killed between the last wound and Game.end_run")
	assert_eq(NextRun.make(old, 18.5).valley.deaths, 3)


func _newer(day: int) -> String:
	var s: GameState = GameState.from_json(_state(day))
	s.version = GameState.CURRENT_VERSION + 1
	return s.to_json()


func _day_in(file: String) -> int:
	var d: Dictionary = SaveStore.parse(FileAccess.get_file_as_string(file))
	return JsonUtil.get_int(JsonUtil.get_dict(d, "time"), "day", -1)


func test_a_full_disk_fails_the_write_and_costs_nothing() -> void:
	var file: String = _store.path(SLOT)
	assert_eq(SaveStore.write_atomic(file, _state(1)), OK)
	assert_eq(SaveStore.write_atomic(file, _state(2)), OK)
	SaveStore.disk_room_bytes = 200
	for i: int in 3:
		assert_ne(SaveStore.write_atomic(file, _state(3 + i)), OK, "cut short")
	assert_eq(_day_in(file), 2, "the file")
	assert_eq(_day_in(file + SaveStore.BAK), 1, "and the one before")
	assert_false(FileAccess.file_exists(file + SaveStore.TMP))
	SaveStore.disk_room_bytes = -1
	assert_eq(SaveStore.write_atomic(file, _state(6)), OK)
	assert_eq(_day_in(file), 6)


func test_an_unreadable_main_never_becomes_the_bak() -> void:
	var file: String = _store.path(SLOT)
	_put(file + SaveStore.BAK, _state(4))
	_put(file, _state(5).left(300))
	assert_eq(SaveStore.write_atomic(file, _state(6)), OK)
	assert_eq(_day_in(file + SaveStore.BAK), 4)
	assert_eq(FileAccess.get_file_as_string(file + ".broken1"), _state(5).left(300), "kept aside")


func test_a_tmp_that_could_not_be_put_in_place_is_never_truncated() -> void:
	var file: String = _store.path(SLOT)
	DirAccess.make_dir_recursive_absolute(file)                    # nothing can be renamed onto it
	assert_ne(SaveStore.write_atomic(file, _state(2)), OK)
	assert_eq(_day_in(file + SaveStore.TMP), 2)
	assert_ne(SaveStore.write_atomic(file, _state(3)), OK)
	assert_eq(_day_in(file + SaveStore.TMP), 2, "the only copy of that state is not opened for writing")
	DirAccess.remove_absolute(file)
	assert_eq(SaveStore.write_atomic(file, _state(3)), OK)
	assert_eq(_day_in(file), 3)
	assert_eq(_day_in(file + SaveStore.BAK), 2, "it was put in place first")


func test_a_complete_newer_tmp_wins_over_the_main_file() -> void:
	var file: String = _store.path(SLOT)
	_put(file, _state(3))
	_put(file + SaveStore.TMP, _state(4))
	var read: SaveStore.Result = _store.read(SLOT)
	assert_eq(_day(read), 4, "a death in .tmp stays a death")
	assert_eq(_day_in(file), 4)
	assert_eq(_day_in(file + SaveStore.BAK), 3)
	_put(file + SaveStore.TMP, _state(9))
	OS.delay_msec(1100)                                            # file times count in seconds
	_put(file, _state(10))
	assert_eq(_day(_store.read(SLOT)), 10, "an older .tmp does not")


func test_a_newer_games_save_is_not_touched() -> void:
	var file: String = _store.path(SLOT)
	_put(file, _newer(8))
	_put(file + SaveStore.BAK, _state(7))
	var read: SaveStore.Result = _store.read(SLOT)
	assert_eq(read.status, SaveStore.Status.NEWER)
	assert_true(read.data.is_empty() and read.kept.is_empty())
	assert_ne(SaveStore.write_atomic(file, _state(1)), OK, "not written over either")
	assert_eq(FileAccess.get_file_as_string(file), _newer(8))
	assert_eq(FileAccess.get_file_as_string(file + SaveStore.BAK), _state(7))
	assert_eq(DirAccess.get_files_at(_dir).size(), 2)


func test_the_next_run_forgets_locks_for_standing_and_pays_ahead() -> void:
	var old: GameState = GameState.from_json(_golden())
	old.run.flags[NextRun.RUN_OVER] = 1
	old.world.doors[&"door_a"] = Enums.DoorState.LOCKED
	old.run.flags[StringName(VillageWatch.LOCKED_FLAG + "door_a")] = 1
	old.world.doors[&"door_b"] = Enums.DoorState.LOCKED           # locked anyway
	old.world.doors[&"door_c"] = Enums.DoorState.BROKEN
	old.run.flags[StringName(VillageWatch.LOCKED_FLAG + "door_c")] = 1
	var next: GameState = NextRun.make(old, 18.5)
	assert_eq(next.world.doors[&"door_a"], int(Enums.DoorState.CLOSED))
	assert_eq(next.world.doors[&"door_b"], int(Enums.DoorState.LOCKED))
	assert_eq(next.world.doors[&"door_c"], int(Enums.DoorState.BROKEN))
	assert_eq(next.player.rent_paid_until, next.time.day + PlayerState.new().rent_paid_until)


func test_which_starts_save() -> void:
	var game: PackedStringArray = []
	var none: PackedStringArray = []
	assert_eq(SaveSession.directory_for("", none, game, true, false), SaveStore.DEFAULT_DIR, "the player's own game")
	assert_eq(SaveSession.directory_for("", none, game, false, false), "", "main.tscn under a test or a tool")
	assert_eq(SaveSession.directory_for("", none, game, true, true), "", "headless")
	assert_eq(SaveSession.directory_for("", ["--seed=4"], game, true, false), "")
	for arg: String in ["--yard", "--exact-yard", "--exact-perf", "--quit-after-s=5"]:
		assert_eq(SaveSession.directory_for("", [arg], game, true, false), "", arg)
	assert_eq(SaveSession.directory_for("", ["--cmd=time 12"], game, true, false), "")
	assert_eq(SaveSession.directory_for("", [BackgroundMode.ARG], game, true, false), "", "bots and smoke runs")
	assert_eq(SaveSession.directory_for("", none, ["res://tools/playtest/pm1_walk.tscn"], true, false), "")
	assert_eq(SaveSession.directory_for("", ["--save-dir=/x", "--seed=4"], game, false, true), "/x")
	assert_eq(SaveSession.directory_for("", ["--new-valley"], game, true, false), SaveStore.DEFAULT_DIR)
