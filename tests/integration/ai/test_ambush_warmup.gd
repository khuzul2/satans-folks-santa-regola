extends AiTestBase
## P3-Z3: a wave does not freeze the game as it arrives: what its bodies load is asked for during the tell and held, and a burst is built
## one body a tick.


func test_the_tell_holds_what_the_bodies_load_and_a_burst_is_built_a_body_a_tick() -> void:
	await make_world(33)
	player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	var d: WaveDirector = WaveDirector.start(arena, player, 0.25)
	var wanted: Array[String] = d.warmup.paths()
	assert_true(wanted.size() >= 2, "bodies and clips are asked for: %s" % str(wanted))
	var ready: int = await wait_for(func() -> bool: return d.warmup.is_done(), 60 * 10)
	assert_true(ready >= 0, "all of it is in before long")
	for path: String in wanted:
		assert_true(AmbushWarmup.held(path) and ResourceLoader.has_cached(path), "%s is held" % path)
	assert_eq(d.warmup.get_child_count(), 0, "nothing of it is left behind")
	var made: Array[int] = []
	d.burst_spawned.connect(func(_i: int, burst: Array[CombatActor]) -> void: made.append(burst.size()))
	var most: int = 0
	var seen: int = 0
	for i: int in range(60 * 25):
		await frames(1)
		most = maxi(most, d.actors.size() - seen)
		seen = d.actors.size()
		if d.phase == WaveDirector.Phase.FIGHT:
			break
	assert_eq(most, 1, "never more than one body in a tick")
	var total: int = 0
	for n: int in made:
		total += n
	assert_eq(total, d.actors.size(), "each burst is told whole, once all of it stands")
