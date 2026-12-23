extends AiTestBase
## P3-Z4: an ambush asked for, or the yard cleared, while another is being announced. The old director goes at once: it ticks no more over
## the mist the new one has freed (a script error, and eight times over a crash).


func _directors() -> int:
	return tree.get_nodes_in_group(WaveDirector.GROUP).size()


func test_eight_ambushes_two_ticks_apart_leave_one_director() -> void:
	await make_world(33)
	var weather_before: Enums.Weather = Game.state.time.weather
	var d: WaveDirector = null
	for i: int in range(8):
		d = WaveDirector.start(arena, player, 1.0, WaveDirector.TYPE_STRUCK if i % 2 == 0 else &"brigands")
		assert_eq(_directors(), 1, "ambush %d: the one before is gone at once" % i)
		await frames(2)
	await frames(30)
	assert_eq(_directors(), 1)
	assert_true(is_instance_valid(d.mist), "the last wave has its mist")
	assert_eq(Game.state.time.weather, Enums.Weather.FOG, "and its fog: the one before does not put the weather back over it")
	YardFights.clear(arena)
	await frames(3)
	assert_eq(_directors(), 0)
	assert_eq(Game.state.time.weather, weather_before, "the weather of before the first of them")


func test_an_ambush_during_the_tell_of_another() -> void:
	await make_world(34)
	var first: WaveDirector = WaveDirector.start(arena, player, 0.1)
	await frames(20)
	assert_eq(first.phase, WaveDirector.Phase.TELL)
	var second: WaveDirector = WaveDirector.start(arena, player, 0.1)
	assert_false(first.is_inside_tree(), "the first is out of the tree")
	var came: int = await wait_for(func() -> bool: return second.actors.size() > 0, 60 * 10)
	assert_true(came >= 0, "the second wave comes")
	assert_eq(_directors(), 1)


func test_clearing_the_yard_during_the_tell() -> void:
	await make_world(35)
	var d: WaveDirector = WaveDirector.start(arena, player, 0.1)
	await frames(20)
	assert_eq(d.phase, WaveDirector.Phase.TELL)
	YardFights.clear(arena)
	assert_eq(_directors(), 0, "gone at once")
	await frames(30)
	assert_eq(tree.get_nodes_in_group(&"combat_actor").size(), 0)
	assert_eq(tree.get_nodes_in_group(AmbushMist.GROUP).size(), 0, "no mist left")
