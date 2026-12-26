extends AiTestBase
## P3-W: the pressure window of the fodder (game-design.md 8.8) is counted in ticks. As a difference of seconds since the process started, a blow
## exactly one window after the last wounded or not by how long the game had been running, and a sim passed or failed by the test before it.


## Lands a fodder blow on the player `ago` ticks after the last one that wounded him; true when it wounds.
func _wounds_after(ago: int) -> bool:
	var id: int = player.get_instance_id()
	EnemyHit._last_fodder_landed[id] = SimTicks.now() - ago
	var info: HitInfo = hit_info(10.0, 0.0, Enums.BodyPart.TORSO)
	info.severity = 1
	Game.state.player.wound_points = 0
	var r: HitResult = EnemyHit.land(info, player, null, load(CombatActor.RULES_PATH) as CombatTuning, true)
	return r.severity > 0


func test_the_window_opens_on_the_same_tick_whatever_the_clock_says() -> void:
	await make_world()
	var ticks: int = roundi(AmbushTuning.load_default().pressure_window_s * float(Engine.physics_ticks_per_second))
	for wait: int in [1, 7, 13, 31]:                   # the same two edges at several absolute times
		await frames(wait)
		assert_true(not _wounds_after(ticks - 1), "one tick inside the window it only presses (tick %d)" % Engine.get_physics_frames())
		await frames(1)
		assert_true(_wounds_after(ticks), "on the tick the window ends it wounds (tick %d)" % Engine.get_physics_frames())


func after_each() -> void:
	tree.paused = false
	Engine.time_scale = 1.0
	super.after_each()


func test_a_pause_freezes_the_window_and_the_gaps() -> void:
	await make_world()
	var tuning: AmbushTuning = AmbushTuning.load_default()
	var long: int = ceili(tuning.pressure_window_s * float(Engine.physics_ticks_per_second)) + 30
	var mark: int = SimTicks.now()                     # as a wolf's lunge and a straw man's pounce mark theirs
	assert_true(_wounds_after(long), "the first blow wounds")
	tree.paused = true
	await frames(long)
	tree.paused = false
	assert_true(SimTicks.now() - mark <= 1, "no tick of play went by in the pause (%d)" % (SimTicks.now() - mark))
	assert_true(not SimTicks.passed(mark, 1.0), "a gap of 1 s has not passed")
	var info: HitInfo = hit_info(10.0, 0.0, Enums.BodyPart.TORSO)
	info.severity = 1
	Game.state.player.wound_points = 0
	var r: HitResult = EnemyHit.land(info, player, null, load(CombatActor.RULES_PATH) as CombatTuning, true)
	assert_eq(r.severity, 0, "the blow after the pause is still inside the window: it only presses")


func test_no_gap_passes_while_time_stands_still() -> void:
	await make_world()
	var mark: int = SimTicks.now()
	await frames(5)
	Engine.time_scale = 0.0
	assert_true(not SimTicks.passed(mark, 0.01), "nothing passes at a time scale of 0")
	assert_true(SimTicks.passed(SimTicks.NEVER, 0.01), "what never happened holds nothing back")
	Engine.time_scale = 1.0
	assert_true(SimTicks.passed(mark, 0.05), "and it runs on afterwards")



func test_a_heavy_blow_stops_at_the_wound_cap_of_a_wave() -> void:
	await make_world()
	var cap: int = AmbushTuning.load_default().wave_wound_cap
	EnemyHit._last_fodder_landed[player.get_instance_id()] = SimTicks.now() - 100000
	Game.state.player.wound_points = cap - 1
	var info: HitInfo = hit_info(70.0, 0.0, Enums.BodyPart.TORSO)
	info.severity = 3
	EnemyHit.land(info, player, null, load(CombatActor.RULES_PATH) as CombatTuning, true)
	assert_eq(Game.state.player.wound_points, cap, "one wave never takes the player to Grievous")
