extends TestCase
## An unseen theft (studio/talk/plan.md "Theft"): missed at a discovery bell, laid at the player's door only if they were seen
## near the place about that time.

const AT: Vector3 = Vector3(10.0, 0.0, 10.0)


func before_each() -> void:
	Game.new_game(1)


func after_each() -> void:
	Game.new_game(1)


func _deeds() -> int:
	return Game.state.run.deed_counts.get("deed_theft:spot_club", 0)


func _take() -> void:
	Theft.book(AT, &"spot_club", &"npc_blacksmith")


func _tuning() -> TheftTuning:
	return load(TheftTuning.PATH) as TheftTuning


func test_unseen_nothing_until_the_owner_misses_it_and_then_only_a_flag() -> void:
	_take()
	assert_eq([_deeds(), Game.state.run.standing_hundredths], [0, 0])
	Theft.on_bell(Enums.Bell.COMPLINE)
	assert_false(Game.flag(&"robbed_blacksmith"), "no discovery bell")
	Theft.on_bell(Enums.Bell.SEXT)
	assert_true(Game.flag(&"robbed_blacksmith"))
	assert_eq(_deeds(), 0)
	assert_true(Game.state.run.thefts.is_empty(), "missed once")


func test_seen_near_the_place_about_that_time_the_deed_is_done_at_the_bell() -> void:
	_take()
	var now: float = Soul.world_seconds()
	var near: Vector3 = AT + Vector3(_tuning().near_m - 1.0, 0.0, 0.0)
	Theft.note_seen(near, [&"amb_01", &"amb_02"] as Array[StringName], now + 5.0, _tuning())
	var saved: Dictionary = JSON.parse_string(Game.state.to_json())
	Game.state = GameState.from_dict(saved)
	assert_eq(_deeds(), 0, "not before the bell")
	Theft.on_bell(Enums.Bell.PRIME)
	assert_eq(_deeds(), 1, "over a save and a load")
	assert_eq(Game.state.run.standing_hundredths, -50)
	assert_true(Game.flag(&"robbed_blacksmith"))


func test_seen_far_off_or_much_later_does_not_count() -> void:
	_take()
	var now: float = Soul.world_seconds()
	Theft.note_seen(AT + Vector3(_tuning().near_m + 1.0, 0.0, 0.0), [&"amb_01"] as Array[StringName], now + 1.0, _tuning())
	Theft.note_seen(AT, [&"amb_01"] as Array[StringName], now + _tuning().around_s + 1.0, _tuning())
	Theft.on_bell(Enums.Bell.VESPERS)
	assert_eq(_deeds(), 0)


func test_the_sighting_just_before_the_taking_counts() -> void:
	var watch: TheftWatch = TheftWatch.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(watch)
	watch.note(AT, [&"amb_01"] as Array[StringName])
	_take()
	watch.free()
	Theft.on_bell(Enums.Bell.SEXT)
	assert_eq(_deeds(), 1)


func test_a_dead_owner_misses_nothing() -> void:
	_take()
	Theft.note_seen(AT, [&"amb_01"] as Array[StringName], Soul.world_seconds(), _tuning())
	Game.kill_npc(&"npc_blacksmith", &"en_wolf#1", 0)
	Theft.on_bell(Enums.Bell.SEXT)
	assert_eq(_deeds(), 0)
	assert_false(Game.flag(&"robbed_blacksmith"))
