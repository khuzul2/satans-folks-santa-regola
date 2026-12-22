extends AiTestBase
## P3-W: the pressure window of the fodder (game-design.md 8.8) is counted in ticks. As a difference of seconds since the process started, a blow
## exactly one window after the last wounded or not by how long the game had been running, and a sim passed or failed by the test before it.


## Lands a fodder blow on the player `ago` ticks after the last one that wounded him; true when it wounds.
func _wounds_after(ago: int) -> bool:
	var id: int = player.get_instance_id()
	EnemyHit._last_fodder_landed[id] = Engine.get_physics_frames() - ago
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
