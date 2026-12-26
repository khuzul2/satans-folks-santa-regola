extends TestCase
## M3-13: the real game and its save: what a file holds comes back, a start without saving writes nothing, the yard is
## never saved, the opening starts again from a sensible point, a death leads to the next run, a new valley keeps the old.

const MAIN: String = "res://scenes/main.tscn"
const SLOT: StringName = &"valley_1"

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String
var _user_before: Dictionary


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_save_game_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_user_before = _user_folder()
	Game.new_game(1)


func after_each() -> void:
	SaveStore.disk_room_bytes = -1
	await _close()
	assert_eq(_user_folder(), _user_before, "the player's own valleys are never touched")
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	Game.new_game(1)


## Every file of the real save folder with its time.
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


func _open(saving: bool = true) -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	if saving:
		_main.save_dir = _dir
	_port.add_child(_main)
	_main.opening.fade_out_s = 0.05
	_main.opening.fade_in_s = 0.05
	assert_true(await _wait_until(func() -> bool: return _main.is_ready_to_play), "the valley is up")


func _close() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)


## Quit and start again, with another game in between so that nothing can come from memory.
func _restart() -> void:
	await _close()
	Game.new_game(99)
	await _open()


func _saved() -> GameState:
	return GameState.from_dict(SaveStore.new(_dir).read(SLOT).data)


func test_without_a_folder_nothing_is_written() -> void:
	await _open(false)
	assert_null(_main.saves)
	assert_false(Saves.save_now(), "saving is off")
	Bus.bell_rang.emit(Enums.Bell.SEXT)
	Game.end_run(Enums.RunEnd.DEATH)
	await _frames(5)
	assert_false(Game.state.run.flags.has(NextRun.RUN_OVER))
	assert_false(_main.pause_menu.new_valley_button.visible)


func test_what_a_file_holds_comes_back() -> void:
	await _open()
	var p: Player = _main.player
	_main.opening.stage = OpeningDirector.Stage.DONE
	var at: Vector3 = Vector3(6.0, _main.ground_y(6.0, 120.0) + 0.05, 120.0)
	p.global_position = at
	p.set_look(2.0, -0.3)
	await _frames(20)
	at = p.global_position
	Clock.set_hour(13.25)
	Game.state.time.weather = Enums.Weather.STORM
	Game.state.time.weather_until = Clock.absolute_hours() + 3.0
	p.wounds.hurt(3)
	p.wounds.hurt(2)
	Game.state.player.bandage_charge = 1
	p.set_lantern_lit(false)
	Game.add_item(&"itm_garlic", 2)
	Game.kill_npc(&"amb_03", &"player", 1)
	Game.state.world.doors[&"door_test"] = Enums.DoorState.BROKEN
	var body: Evidence = Evidence.new()
	body.kind = Enums.EvidenceKind.BODY
	body.subject_id = &"amb_03"
	Game.add_evidence(body)
	var draw: int = Rng.stream(&"save_test").randi()
	await _frames(2)
	var points: int = Game.state.player.wound_points
	var stamina: float = p.stamina.value
	var day: int = Clock.day()
	var writes: int = Saves.service.writes
	assert_true(Saves.save_now())
	assert_eq(Saves.service.writes, writes + 1)
	var copy: RandomNumberGenerator = RandomNumberGenerator.new()
	copy.seed = 1
	copy.state = Rng.stream(&"save_test").state       # looks ahead without drawing
	var expected: int = copy.randi()
	await _restart()
	p = _main.player
	assert_true(p.global_position.distance_to(at) < 0.3, "place %s, was %s" % [p.global_position, at])
	assert_almost(p.rotation.y, 2.0, 0.001, "yaw")
	assert_almost(p.head.rotation.x, -0.3, 0.001, "pitch")
	assert_almost(Clock.now_hours(), 13.25, 0.05)
	assert_eq(Clock.day(), day)
	assert_false(Clock.is_held())
	assert_eq(Game.state.time.weather, Enums.Weather.STORM)
	assert_eq(Game.state.player.wound_points, points)
	assert_true(points > 0)
	assert_eq(Game.state.player.bandage_charge, 1)
	assert_almost(p.stamina.value, stamina, 2.0)
	assert_false(p.lantern.lit, "the lantern stays out")
	assert_eq(Game.state.player.items.get(&"itm_garlic"), 2)
	assert_false(Game.npc(&"amb_03").alive)
	assert_true(Game.state.valley.dead_npcs.has(&"amb_03"))
	assert_eq(Game.state.world.doors.get(&"door_test"), Enums.DoorState.BROKEN)
	assert_eq(Game.state.world.evidence.size(), 1)
	assert_eq(_main.opening.stage, OpeningDirector.Stage.DONE)
	assert_false(_main.sleep_spot.interactable.enabled)
	assert_ne(draw, expected)
	assert_eq(Rng.stream(&"save_test").randi(), expected, "the streams go on where they were")


func test_a_loaded_valley_shows_the_snow_at_its_shadow_level() -> void:
	await _open()
	Soul.debug_set_shadow(3)
	Game.state.time.day += 2                 # two nights: the line has come all the way down
	Saves.save_now()
	await _restart()
	assert_eq(Soul.shadow(), 3, "the level was saved")
	var tuning: SnowLineTuning = load(SnowLine.TUNING_PATH) as SnowLineTuning
	var shown: PackedFloat32Array = SnowLine.shown()
	assert_eq(shown.size(), SnowLine.SECTORS)
	for y: float in shown:
		assert_almost(y, SnowLineRules.height_of(3, tuning.heights), 0.01, "every wedge at once, seen or not")


func test_a_door_and_a_dropped_lantern_come_back() -> void:
	await _open()
	var doors: Array[Node] = _main.world.find_children("*", "Door", true, false)
	assert_true(doors.size() > 0, "doors in the valley")
	var door: Door = doors[0] as Door
	var id: StringName = door.door_id
	door.set_state(Enums.DoorState.OPEN)
	_main.player.off_hand.drop_light()
	await _frames(90)
	var lay: Vector3 = _main.player.off_hand.dropped[0].global_position
	Saves.save_now()
	await _restart()
	for n: Node in _main.world.find_children("*", "Door", true, false):
		if (n as Door).door_id == id:
			assert_true((n as Door).is_open(), "the door stands open")
	assert_eq(_main.player.off_hand.dropped.size(), 1, "the lantern lies on the ground")
	assert_eq(_main.player.off_hand.kind, OffHand.Kind.NONE)
	assert_true(_main.player.off_hand.dropped[0].global_position.distance_to(lay) < 0.5)


func test_a_death_in_the_game_is_on_disk_at_once_and_starts_the_next_run() -> void:
	await _open()
	Game.kill_npc(&"amb_05", &"player", 0)
	_main.player.wounds.hurt(3)
	while not _main.player.wounds.dead:
		_main.player.wounds.hurt(3)
	var on_disk: GameState = _saved()                 # no frame has passed since Game.end_run
	assert_eq(on_disk.valley.deaths, 1)
	assert_true(on_disk.run.flags.has(NextRun.RUN_OVER))
	await _restart()
	assert_eq(Game.state.valley.run_number, 2)
	assert_eq(Game.state.valley.deaths, 1)
	assert_eq(Game.state.player.wound_points, 0)
	assert_true(Game.state.valley.dead_npcs.has(&"amb_05"))
	assert_eq(Game.state.valley.world_seed, 1)
	assert_eq(_main.opening.stage, OpeningDirector.Stage.ARRIVAL)
	assert_almost(_main.player.global_position.z, 470.0, 1.0, "up the south road")
	assert_false(_main.player.wounds.dead)
	await _restart()
	assert_eq(Game.state.valley.run_number, 2, "once")


func test_a_restart_in_the_dream_begins_again_at_the_bed() -> void:
	await _open()
	var p: Player = _main.player
	p.global_position = _main.sleep_spot.global_position + Vector3(0.6, -0.4, 0.0)
	await _frames(10)
	var bed: Vector3 = p.global_position
	_main.sleep_spot.interactable.trigger(p)
	assert_true(await _wait_until(func() -> bool: return _main.opening.dream_node != null, 200))
	await _frames(20)
	assert_true(_main.player.global_position.distance_to(bed) > 100.0, "far away in the Dream")
	Saves.save_now()
	assert_true(_saved().player.position.distance_to(bed) < 0.5, "the file holds the bed")
	await _restart()
	assert_eq(_main.opening.stage, OpeningDirector.Stage.ARRIVAL)
	assert_false(Clock.is_held())
	assert_eq(Clock.day(), 0)
	assert_true(_main.player.global_position.distance_to(bed) < 1.0, "by the bed")
	assert_true(_main.sleep_spot.interactable.enabled, "the Dream can be begun again")


func test_the_yard_is_never_written() -> void:
	await _open()
	_main.pause_menu.yard_requested.emit()
	assert_true(await _wait_until(func() -> bool: return _main.in_yard and not _main.pause_menu.blocked, 900))
	var writes: int = Saves.service.writes
	Game.set_wounds(6, 0.0)
	Game.kill_npc(&"amb_09", &"player", 0)
	Bus.bell_rang.emit(Enums.Bell.SEXT)
	Game.end_run(Enums.RunEnd.DEATH)
	await _frames(5)
	assert_false(Saves.save_now())
	assert_eq(Saves.service.writes, writes)
	await _restart()                                   # quit inside the yard
	assert_eq(Game.state.player.wound_points, 0)
	assert_eq(Game.state.valley.run_number, 1)
	assert_true(Game.npc(&"amb_09").alive)


func test_the_pause_menu_asks_before_a_new_valley_and_keeps_the_old() -> void:
	await _open()
	Game.kill_npc(&"amb_02", &"player", 0)
	var menu: PauseMenu = _main.pause_menu
	menu.open()
	assert_true(menu.new_valley_button.visible)
	menu.new_valley_button.pressed.emit()
	assert_true(menu.new_valley_page.visible and not menu.main_page.visible, "asks first")
	menu.new_valley_no.pressed.emit()
	assert_true(menu.main_page.visible)
	var prepared: Array[bool] = [false]
	_main.new_valley_prepared.connect(func() -> void: prepared[0] = true)
	menu.new_valley_button.pressed.emit()
	menu.new_valley_yes.pressed.emit()
	assert_true(prepared[0])
	await _restart()
	assert_eq(Game.state.valley.world_seed, 2, "another valley")
	assert_true(Game.state.valley.dead_npcs.is_empty())
	assert_eq(SaveStore.new(_dir).current().get("slot"), &"valley_2")
	assert_true(_saved().valley.dead_npcs.has(&"amb_02"), "the old valley's file is kept")


func test_an_unreadable_valley_is_told_and_nothing_is_written_before_the_answer() -> void:
	DirAccess.make_dir_recursive_absolute(_dir)
	var file: String = SaveStore.new(_dir).path(SLOT)
	var f: FileAccess = FileAccess.open(file, FileAccess.WRITE)
	f.store_string("rubbish")
	f.close()
	await _open()
	assert_not_null(_main.save_notice)
	assert_true(_tree.paused)
	assert_false(Saves.save_now())
	assert_eq(FileAccess.get_file_as_string(file), "rubbish")
	_main.save_notice.begin_button.pressed.emit()
	assert_false(_tree.paused)
	assert_eq(_saved().valley.run_number, 1)
	assert_eq(FileAccess.get_file_as_string(file + ".broken1"), "rubbish")


func _to_yard_and_back() -> void:
	_main.pause_menu.yard_requested.emit()
	assert_true(await _wait_until(func() -> bool: return _main.in_yard and not _main.pause_menu.blocked, 900))
	_main.pause_menu.valley_requested.emit()
	assert_true(await _wait_until(func() -> bool: return not _main.in_yard and not _main.pause_menu.blocked, 2400))


func test_a_failed_write_is_told_once_and_quietly() -> void:
	await _open()
	var told: Array[int] = [0]
	var count: Callable = func() -> void: told[0] += 1
	Saves.service.write_failed.connect(count)
	SaveStore.disk_room_bytes = 100
	assert_false(Saves.save_now())
	assert_false(Saves.save_now())
	await _frames(3)
	assert_eq(told[0], 1)
	var note: SaveNotice = _main.get_node_or_null(^"SaveFailed") as SaveNotice
	assert_not_null(note)
	if note != null:
		assert_eq(note.label.text, tr(&"UI_SAVE_FAILED"))
		assert_ne(note.label.text, "UI_SAVE_FAILED")
	assert_false(_tree.paused)
	SaveStore.disk_room_bytes = -1
	assert_true(Saves.save_now())
	SaveStore.disk_room_bytes = 100
	assert_false(Saves.save_now())
	assert_eq(told[0], 2, "a new failure after a good write")
	Saves.service.write_failed.disconnect(count)


func test_the_dead_do_not_walk_into_the_yard() -> void:
	await _open()
	while not _main.player.wounds.dead:
		_main.player.wounds.hurt(3)
	_main.pause_menu.open()
	assert_true(_main.pause_menu.yard_button.disabled)
	_main.pause_menu.close()
	_main.pause_menu.yard_requested.emit()
	await _frames(90)
	assert_false(_main.in_yard)
	assert_true(_main.player.wounds.dead)


func test_a_save_leaves_the_other_slots_of_the_body_alone() -> void:
	await _open()
	Game.state.player.equipped[&"head"] = &"itm_hood"
	Game.state.player.equipped[&"hands"] = &"itm_gloves"
	Game.state.player.equipped[&"feet"] = &"itm_boots"
	Saves.save_now()
	var equipped: Dictionary[StringName, StringName] = _saved().player.equipped
	for id: StringName in [&"head", &"hands", &"feet"]:
		assert_true(equipped.has(id), str(id))


func test_a_yard_visit_keeps_the_dropped_lantern() -> void:
	await _open()
	_main.player.off_hand.drop_light()
	await _frames(90)
	var lay: Vector3 = _main.player.off_hand.dropped[0].global_position
	await _to_yard_and_back()
	assert_eq(_main.player.off_hand.dropped.size(), 1)
	assert_eq(_main.player.off_hand.kind, OffHand.Kind.NONE)
	assert_eq(_main.find_children("*", "DroppedLight", false, false).size(), 1, "one lantern, not two")
	Saves.save_now()
	assert_eq(_saved().world.dropped_lights.size(), 1)
	assert_true(JsonUtil.get_vec3(_saved().world.dropped_lights[0], "position").distance_to(lay) < 0.5)


func test_a_trampled_lantern_stays_out_beside_a_two_handed_weapon() -> void:
	await _open()
	var two: WeaponDef = null
	for res: Resource in Content.all_of(WeaponDef):
		if (res as WeaponDef).hands >= 2 and two == null:
			two = res as WeaponDef
	var list: Array[WeaponDef] = [two]
	_main.player.combat.set_loadout(list)                 # both hands: the lantern drops
	await _frames(60)
	_main.player.off_hand.dropped[0].extinguish(DroppedLight.REASON_TRAMPLED)
	Saves.save_now()
	await _restart()
	assert_eq(_main.player.combat.weapon.id, two.id)
	assert_eq(_main.player.off_hand.dropped.size(), 1)
	assert_false(_main.player.off_hand.dropped[0].lit)
	assert_false(_main.player.off_hand.owned.has(OffHand.Kind.LANTERN), "no second lantern in the pack")


func test_a_burnt_out_torch_in_the_hand_stays_burnt_out() -> void:
	await _open()
	var hand: OffHand = _main.player.off_hand
	hand.grant(OffHand.Kind.TORCH)
	hand.select(OffHand.Kind.TORCH)
	hand.torch.burn_left_s = 0.0
	hand.torch.set_lit(false)
	Saves.save_now()
	await _restart()
	assert_eq(_main.player.off_hand.kind, OffHand.Kind.TORCH)
	assert_false(_main.player.off_hand.torch.lit)
	assert_almost(_main.player.off_hand.torch.burn_left_s, 0.0, 0.01)


func test_a_newer_games_valley_is_told_and_left_alone() -> void:
	DirAccess.make_dir_recursive_absolute(_dir)
	var file: String = SaveStore.new(_dir).path(SLOT)
	var newer: GameState = GameState.new()
	newer.version = GameState.CURRENT_VERSION + 1
	var f: FileAccess = FileAccess.open(file, FileAccess.WRITE)
	f.store_string(newer.to_json())
	f.close()
	await _open()
	assert_not_null(_main.save_notice)
	assert_true(_tree.paused)
	var told: Label = _main.save_notice.label
	assert_true(told != null and told.text == tr(&"UI_SAVE_NEWER"), "says why")
	_main.save_notice.begin_button.pressed.emit()
	assert_false(_tree.paused)
	assert_false(Saves.save_now(), "played without saving")
	assert_false(_main.pause_menu.new_valley_button.visible)
	await _close()
	assert_eq(FileAccess.get_file_as_string(file), newer.to_json())
	assert_eq(DirAccess.get_files_at(_dir).size(), 1, "nothing renamed, nothing written")


func test_one_write_a_frame_and_the_time_it_takes() -> void:
	await _open()
	var writes: int = Saves.service.writes
	Bus.bell_rang.emit(Enums.Bell.SEXT)
	Game.add_item(&"itm_garlic", 1)
	Game.kill_npc(&"amb_11", &"", 0)
	await _frames(2)
	assert_eq(Saves.service.writes, writes + 1, "gathered")
	for i: int in range(24):
		Game.kill_npc(StringName("amb_%d" % (20 + i)), &"player", 0)
	for i: int in range(100):
		Game.state.world.doors[StringName("door_%d" % i)] = 1
		Game.add_evidence(Evidence.new())
	var best: float = 1000.0
	for i: int in range(5):
		Saves.save_now()
		best = minf(best, Saves.service.last_serialise_ms)
	Log.info(&"saves", &"serialise_measured", {"ms": best, "bytes": FileAccess.get_file_as_bytes(SaveStore.new(_dir).path(SLOT)).size()})
	assert_true(best < 6.0, "serialise %s ms (budget 2 ms on the target machine)" % best)


func test_the_timer_writes_within_a_minute() -> void:
	await _open()
	var writes: int = Saves.service.writes
	Saves.service._process(SaveService.INTERVAL_S + 0.1)
	await _frames(2)
	assert_eq(Saves.service.writes, writes + 1)
