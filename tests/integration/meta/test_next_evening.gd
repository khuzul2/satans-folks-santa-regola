extends TestCase
## After a run has ended (M3-13): the fall, black, the quiet screen, and "The next evening" in the same process, with and
## without saving. The game here is not the running scene, so the reload is the test's: close and open again.

const MAIN: String = "res://scenes/main.tscn"
const SLOT: StringName = &"valley_1"
const END_FRAMES: int = 600

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String
var _user_before: Dictionary
var _prepared: int = 0


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_next_evening_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_user_before = _user_folder()
	_prepared = 0
	Game.new_game(1)


func after_each() -> void:
	SaveStore.disk_room_bytes = -1
	await _close()
	assert_eq(_user_folder(), _user_before, "the player's own valleys are never touched")
	if DirAccess.dir_exists_absolute(_dir):
		for f: String in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(f))
		DirAccess.remove_absolute(_dir)
	Game.new_game(1)


func _user_folder() -> Dictionary:
	var out: Dictionary = {}
	if not DirAccess.dir_exists_absolute(SaveStore.DEFAULT_DIR):
		return out
	for f: String in DirAccess.get_files_at(SaveStore.DEFAULT_DIR):
		out[f] = FileAccess.get_modified_time(SaveStore.DEFAULT_DIR.path_join(f))
	return out


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _wait_until(cond: Callable, max_frames: int = 2400) -> bool:
	for i: int in range(max_frames):
		if cond.call():
			return true
		await _tree.physics_frame
	return false


func _open(saving: bool) -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	if saving:
		_main.save_dir = _dir
	_port.add_child(_main)
	_main.opening.fade_out_s = 0.05
	_main.opening.fade_in_s = 0.05
	_main.next_evening_prepared.connect(func() -> void: _prepared += 1)
	assert_true(await _wait_until(func() -> bool: return _main.is_ready_to_play), "the valley is up")


func _close() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)


func _saved() -> GameState:
	return GameState.from_dict(SaveStore.new(_dir).read(SLOT).data)


func _die() -> void:
	while not _main.player.wounds.dead:
		_main.player.wounds.hurt(3)


func _screen_up() -> bool:
	return await _wait_until(func() -> bool: return _main.curtain != null and _main.curtain.screen != null, END_FRAMES)


func _esc() -> void:
	var esc: InputEventAction = InputEventAction.new()
	esc.action = InputActions.PAUSE
	esc.pressed = true
	_main.pause_menu._unhandled_input(esc)


## What every start of a next run must look like.
func _assert_next_run(run: int, day: int) -> void:
	assert_eq(Game.state.valley.run_number, run)
	assert_eq(Clock.day(), day, "the evening after")
	assert_almost(Clock.now_hours(), Clock.tuning.start_hour, 0.05)
	assert_false(Clock.is_held())
	assert_almost(_main.player.global_position.x, GameMain.ARRIVAL_XZ.x, 1.0)
	assert_almost(_main.player.global_position.z, GameMain.ARRIVAL_XZ.y, 1.0, "up the south road")
	assert_eq(Game.state.player.wound_points, 0)
	var plate: WoundIndicator = _main.find_children("WoundIndicator", "Control", true, false)[0] as WoundIndicator
	assert_eq(plate.tier, Enums.WoundTier.UNHURT, "the plate of the dead is gone")
	assert_false(plate.is_showing())
	assert_eq(Game.state.player.blood, 0.0)
	assert_false(_main.player.wounds.dead)
	assert_false(_main.player.scripted, "the player has the controls")
	assert_eq(_main.player.process_mode, Node.PROCESS_MODE_INHERIT)
	assert_eq(_main.world.process_mode, Node.PROCESS_MODE_INHERIT)
	assert_false(Game.state.run.flags.has(NextRun.RUN_OVER))
	assert_true(Game.state.run.effects.is_empty())
	assert_eq(_main.opening.stage, OpeningDirector.Stage.ARRIVAL)
	assert_true(_main.sleep_spot.interactable.enabled)
	assert_eq(_main.fade.alpha(), 0.0)
	assert_null(_main.curtain)
	assert_false(_main.pause_menu.run_over)
	assert_false(_tree.paused)
	assert_eq(Engine.time_scale, 1.0)
	assert_false(Audio.combat.heartbeat_on)
	assert_false(Audio.combat.in_combat)
	assert_eq(BloodFx.smear_pending, 0)
	assert_eq(DismemberGuard.live_count(), 0)


func test_a_death_leads_to_the_next_evening_and_the_file_holds_it_once() -> void:
	await _open(true)
	Game.kill_npc(&"amb_05", &"player", 0)
	var day: int = Clock.day()
	Game.set_blood(3.0)
	Audio.set_combat(true)
	_die()
	await _frames(120)
	assert_null(_main.curtain.screen, "the fall is seen first")
	assert_eq(_main.fade.alpha(), 0.0)
	assert_true(await _screen_up())
	var screen: NextEveningScreen = _main.curtain.screen
	assert_almost(_main.fade.alpha(), 1.0, 0.001, "black")
	assert_true(screen.next_button.has_focus(), "focused")
	assert_eq(screen.label.text, tr(&"UI_NEXT_EVENING_LINE"))
	assert_ne(screen.label.text, "UI_NEXT_EVENING_LINE")
	assert_eq(screen.next_button.text, tr(&"UI_NEXT_EVENING"))
	assert_true(Clock.is_held(), "no days go by while the screen stands")
	assert_true(_saved().run.flags.has(NextRun.RUN_OVER))
	screen.next_button.pressed.emit()
	assert_eq(_prepared, 1)
	await _close()
	assert_true(_saved().run.flags.has(NextRun.RUN_OVER), "what a process killed here would read")
	Game.new_game(99)                                  # nothing comes from memory
	await _open(true)
	_assert_next_run(2, day + 1)
	assert_eq(Game.state.valley.deaths, 1)
	assert_false(Game.npc(&"amb_05").alive)
	assert_eq(_saved().valley.run_number, 2, "written")
	assert_false(_saved().run.flags.has(NextRun.RUN_OVER))
	assert_true(_main.pause_menu.new_valley_button.visible)
	await _close()
	await _open(true)
	assert_eq(Game.state.valley.run_number, 2, "once")
	assert_eq(Game.state.valley.deaths, 1)


func test_a_start_without_saving_goes_on_too_and_writes_nothing() -> void:
	await _open(false)
	Game.kill_npc(&"amb_05", &"player", 0)
	var day: int = Clock.day()
	_die()
	assert_true(await _screen_up())
	_main.curtain.screen.next_button.pressed.emit()
	assert_eq(_prepared, 1)
	await _close()
	await _open(false)
	_assert_next_run(2, day + 1)
	assert_eq(Game.state.valley.deaths, 1, "counted once")
	assert_false(Game.npc(&"amb_05").alive, "the dead stay dead")
	assert_eq(Game.state.valley.world_seed, 1)
	assert_null(_main.saves)
	assert_false(DirAccess.dir_exists_absolute(_dir))
	await _close()
	Game.new_game(1)
	await _open(false)
	assert_eq(Game.state.valley.run_number, 1, "the next run is carried over one reload only")


func test_pressing_twice_answers_once() -> void:
	await _open(true)
	_die()
	assert_true(await _screen_up())
	var screen: NextEveningScreen = _main.curtain.screen
	screen.next_button.pressed.emit()
	screen.next_button.pressed.emit()
	screen.quit_button.pressed.emit()                  # deaf as well: this must not end the test run
	_main.next_evening()
	assert_eq(_prepared, 1)
	assert_true(screen.next_button.disabled and screen.quit_button.disabled)
	await _close()
	await _open(true)
	assert_eq(Game.state.valley.run_number, 2)
	assert_eq(Game.state.valley.deaths, 1)


func test_the_pause_menu_and_the_yard_stay_shut() -> void:
	await _open(false)
	_main.pause_menu.open()
	_die()                                              # the console's kill, with the menu up
	assert_false(_main.pause_menu.is_open())
	assert_false(_tree.paused)
	for step: int in range(3):                          # the fall, the fade, the screen
		_esc()
		_main.pause_menu.open()
		_main.pause_menu.yard_requested.emit()
		assert_false(_main.pause_menu.is_open())
		assert_false(_tree.paused)
		if step == 0:
			await _frames(int(RunCurtain.FALL_S * 60.0) + 30)
			assert_true(_main.fade.alpha() > 0.0 and _main.fade.alpha() < 1.0, "fading")
		elif step == 1:
			assert_true(await _screen_up())
	await _frames(90)
	assert_false(_main.in_yard)
	assert_null(_main.yard)
	assert_true(_main.player.wounds.dead)
	assert_almost(_main.fade.alpha(), 1.0, 0.001)
	assert_true(_main.curtain.screen.next_button.has_focus())


func _key(event: InputEvent) -> void:
	_port.push_input(event)


func test_enter_space_and_the_pad_accept() -> void:
	for way: int in range(3):
		Game.new_game(1)
		await _open(false)
		_die()
		assert_true(await _screen_up())
		_prepared = 0
		for down: bool in [true, false]:
			if way == 2:
				var pad: InputEventJoypadButton = InputEventJoypadButton.new()
				pad.button_index = JOY_BUTTON_A
				pad.pressed = down
				_key(pad)
			else:
				var key: InputEventKey = InputEventKey.new()
				key.keycode = KEY_ENTER if way == 0 else KEY_SPACE
				key.physical_keycode = key.keycode
				key.pressed = down
				_key(key)
		assert_eq(_prepared, 1, "way %d" % way)
		await _close()
		await _open(false)                              # takes the carried run
		await _close()


func test_a_surrender_ends_the_run_once_and_counts_no_death() -> void:
	await _open(true)
	var day: int = Clock.day()
	_main.player.wounds.hurt(3)
	Game.end_run(Enums.RunEnd.SURRENDER)
	_main.player.wounds.hurt(9)
	assert_true(await _screen_up())
	assert_eq(Game.state.valley.deaths, 0)
	_main.curtain.screen.next_button.pressed.emit()
	await _close()
	await _open(true)
	_assert_next_run(2, day + 1)
	assert_eq(Game.state.valley.deaths, 0)


func test_an_end_that_could_not_be_written_is_not_undone() -> void:
	await _open(true)
	var day: int = Clock.day()
	SaveStore.disk_room_bytes = 100
	_die()
	assert_true(await _screen_up())
	_main.curtain.screen.next_button.pressed.emit()
	await _close()
	assert_false(_saved().run.flags.has(NextRun.RUN_OVER), "the file is older than the death")
	SaveStore.disk_room_bytes = -1
	await _open(true)
	_assert_next_run(2, day + 1)
	assert_eq(Game.state.valley.deaths, 1)
	assert_eq(_saved().valley.run_number, 2)


func test_a_death_while_falling_asleep_stops_the_opening() -> void:
	await _open(false)
	_main.opening.fade_out_s = 1.0
	_main.opening.begin_sleep()
	await _frames(10)
	_die()
	await _frames(150)
	assert_null(_main.opening.dream_node, "no Dream for the dead")
	assert_eq(_main.opening.stage, OpeningDirector.Stage.FALLING_ASLEEP)
	assert_true(await _screen_up())
	assert_almost(_main.fade.alpha(), 1.0, 0.001)
	_main.curtain.screen.next_button.pressed.emit()
	await _close()
	await _open(false)


func test_a_fall_in_the_yard_stays_in_the_yard() -> void:
	await _open(false)
	_main.pause_menu.yard_requested.emit()
	assert_true(await _wait_until(func() -> bool: return _main.in_yard and not _main.pause_menu.blocked, 900))
	Game.end_run(Enums.RunEnd.DEATH)
	await _frames(5)
	assert_null(_main.curtain)
	assert_false(_main.pause_menu.run_over)
