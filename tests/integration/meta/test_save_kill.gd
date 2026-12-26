extends TestCase
## M3-13: the game process is killed at random moments (a short round; the 50 of "Done when": tools/save_kill/kill_run.tscn).
## While it waits for the other process this test blocks its own.

const KILLS: int = 3


func test_a_killed_game_loses_at_most_a_minute_no_file_and_no_death() -> void:
	var dir: String = OS.get_cache_dir().path_join("sfsr_save_kill_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var run: SaveKillRun = SaveKillRun.new(dir, 5, 6000)
	for i: int in range(KILLS):
		run.step()
	run.step()                                        # judges what the last kill left
	assert_true(run.failures.is_empty(), "\n".join(PackedStringArray(run.failures)))
	assert_true(run.longest_session_s > 0, "the game did play")
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
