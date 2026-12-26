extends AiTestBase
## The watch musters (P3-140, studio/village/plan-66.md part D) on the arena's ground: the dead that call it out, how many fight at
## each level, where the others wait, and how it ends. The real village is in test_village_muster_real.gd.

const R = VillageRules.Reaction
const WATCHMEN: int = 8


## A villager's brain with the seam and no routine of its own.
class StillBrain:
	extends VillagerBrain

	func tick(delta: float) -> void:
		if mood != null and mood.call(&"tick", delta):
			return
		actor.play(&"idle")


var watch: VillageWatch
var watchmen: Array[CombatActor] = []
var victims: Array[CombatActor] = []
var _deaths_was: int = 0


func after_each() -> void:
	Difficulty.forced = null
	if _deaths_was > 0:
		(load(VillageTuning.PATH) as VillageTuning).muster_deaths = _deaths_was
		_deaths_was = 0
	watchmen.clear()
	victims.clear()
	super.after_each()


## Four to be killed in front of the player, and the watch some way off on one side of the ground.
func _village(level: int = 1) -> void:
	Difficulty.forced = Difficulty.def_of(level)
	await make_world(5)
	player.combat.set_loadout([] as Array[WeaponDef])
	Clock.set_hour(10.0)
	VillageFixture.clear_arena(arena)              # open ground: none of the arena's walls and crates in the way
	for n: Node in arena.find_children("*", "NavigationRegion3D", true, false):
		(n as NavigationRegion3D).enabled = false
	var ground: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(600.0, 1.0, 600.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	arena.add_child(ground)
	watch = VillageWatch.make(arena)
	for i: int in range(4):
		victims.append(_person(StringName("amb_%02d" % (i + 1)), Vector3(-3.0 + 2.0 * i, 0.0, -4.0), Vector3.ZERO, false))
	for i: int in range(WATCHMEN):
		watchmen.append(_person(StringName("amb_%02d" % (i + 15)), Vector3(-10.5 + 3.0 * i, 0.0, -13.0 - float(i % 2) * 2.0), Vector3.ZERO, true))
	await frames(30)


func _person(id: StringName, at: Vector3, face: Vector3, watchman: bool) -> CombatActor:
	var profile: ActorDef = Content.actor(&"en_watchman" if watchman else &"en_villager")
	var a: CombatActor = profile.scene.instantiate() as CombatActor
	a.fixed_id = id
	a.civil = true
	a.brain_maker = func() -> Brain: return StillBrain.new()
	arena.add_child(a)
	a.global_position = at
	var d: Vector3 = face - at
	a.rotation.y = atan2(-d.x, -d.z)
	return a


func _kill(a: CombatActor) -> void:
	var info: HitInfo = hit_info(500.0, 0.0, Enums.BodyPart.TORSO)
	var result: HitResult = HitResult.new()
	result.damage_dealt = 500.0
	a.apply_hit(info, result)
	if a.is_alive():
		a.die(info)


## Runs `n` ticks with the player kept on their feet; the most watchmen that fought at once.
func _run(n: int) -> int:
	var most: int = 0
	for i: int in range(n):
		await tree.physics_frame
		Game.state.player.wound_points = 0
		most = maxi(most, watch.muster.fighters().size())
	return most


func _count(reaction: VillageRules.Reaction) -> int:
	var n: int = 0
	for a: CombatActor in watchmen:
		var m: VillageMood = watch.mood_of(a.actor_id)
		n += 1 if m != null and m.reaction == reaction else 0
	return n


## The widest way out of the player that those who wait leave, in degrees.
func _widest_gap() -> float:
	var bearings: Array[float] = []
	for a: CombatActor in watchmen:
		var m: VillageMood = watch.mood_of(a.actor_id)
		if m != null and m.reaction == R.MUSTER:
			var d: Vector3 = a.global_position - player.global_position
			bearings.append(atan2(d.x, d.z))
	bearings.sort()
	if bearings.size() < 2:
		return 360.0
	var widest: float = bearings[0] + TAU - bearings[bearings.size() - 1]
	for i: int in range(1, bearings.size()):
		widest = maxf(widest, bearings[i] - bearings[i - 1])
	return rad_to_deg(widest)


func _massacre_at_level(level: int) -> void:
	await _village(level)
	var cap: int = Difficulty.now().muster_at_once
	for i: int in range(3):
		_kill(victims[i])
		await frames(10)
	assert_true(watch.muster.active, "three seen murders call them out")
	assert_eq(watch.muster.members.size(), WATCHMEN, "all of the watch")
	var most: int = await _run(60 * 20)
	assert_eq(most, cap, "level %d: %d fought at once at most" % [level, most])
	assert_eq(watch.muster.fighters().size(), cap, "every place in the fight is taken")
	assert_eq(_count(R.MUSTER), WATCHMEN - cap, "the others wait")
	var keep: float = watch.tuning.muster_wait_m
	for a: CombatActor in watchmen:
		var d: float = a.global_position.distance_to(player.global_position)
		assert_true(d <= keep + 3.0, "%s is here: %.1f m" % [a.actor_id, d])
		if watch.mood_of(a.actor_id).reaction == R.MUSTER:
			assert_true(d >= watch.tuning.muster_keep_m - 0.5, "%s waits out of the fight: %.1f m" % [a.actor_id, d])
			assert_false(a.is_in_group(GroupNames.HOSTILE), "%s strikes no blow" % a.actor_id)
	assert_true(_widest_gap() >= 120.0, "a way out stays open: %.0f degrees" % _widest_gap())
	# one of the fight falls: another steps in
	var fallen: CombatActor = watch.muster.fighters()[0].actor
	_kill(fallen)
	most = await _run(60 * 4)
	assert_eq(watch.muster.fighters().size(), cap, "one has stepped into the free place")
	assert_true(most <= cap, "never more")
	# one who waits is struck: he fights back and another gives way
	for a: CombatActor in watchmen:
		var m: VillageMood = watch.mood_of(a.actor_id)
		if m != null and m.reaction == R.MUSTER:
			var result: HitResult = HitResult.new()
			result.damage_dealt = 1.0
			a.apply_hit(hit_info(1.0, 0.0, Enums.BodyPart.TORSO), result)
			assert_true(m.is_fighting(), "struck, he fights")
			break
	assert_eq(watch.muster.fighters().size(), cap, "and no more than before")


func test_on_easy_two_of_the_watch_fight_at_once() -> void:
	await _massacre_at_level(Difficulty.Level.EASY)


func test_on_medium_three() -> void:
	await _massacre_at_level(Difficulty.Level.MEDIUM)


func test_on_hard_five() -> void:
	await _massacre_at_level(Difficulty.Level.HARD)


func test_who_gets_away_is_searched_for_and_then_left() -> void:
	await _village()
	for i: int in range(3):
		_kill(victims[i])
		await frames(10)
	await _run(60 * 8)
	var seen_at: Vector3 = watch.muster.known_at
	player.global_position = Vector3(0.0, 0.05, 80.0)
	await _run(60 * 5)
	assert_true(watch.muster.active, "they still search")
	assert_true(watch.muster.known_at.distance_to(seen_at) < 3.0, "they know only where the player was")
	var over: int = await wait_for(func() -> bool: return not watch.muster.active, 60 * 150)
	assert_true(over >= 0, "it ends")
	await frames(120)
	assert_eq(_count(R.MUSTER), 0, "nobody is left mustered")
	assert_eq(watch.muster.fighters().size(), 0, "nor fighting")
	# the same dead raise no second muster, a further one does
	watch.muster.check()
	assert_false(watch.muster.active, "the same dead")
	player.global_position = Vector3(0.0, 0.05, 0.0)
	await frames(10)
	var near: Vector3 = watchmen[0].global_position + watchmen[0].forward() * 2.0
	_kill(_person(&"amb_09", near, watchmen[0].global_position, false))
	await frames(10)
	assert_true(watch.muster.active, "a further one")
	assert_eq(watch.muster.musters, 2)


## Killings nobody saw, whose bodies the watch knows of: they come and search, but do not know whom to go for.
func test_bodies_nobody_saw_done_are_searched_and_nobody_is_set_upon() -> void:
	await _village()
	for i: int in range(3):
		var id: StringName = victims[i].actor_id
		Game.npc(watchmen[0].actor_id).knows.append(StringName(VillageRules.FACT_BODY + String(id)))
		watch.muster.died(id, victims[i].global_position, false)
	assert_true(watch.muster.active, "the watch knows of three dead")
	assert_false(watch.muster.knows_culprit)
	var most: int = await _run(60 * 12)
	assert_eq(most, 0, "nobody is set upon")
	assert_eq(_count(R.MUSTER), WATCHMEN, "all search")


func test_two_murders_bring_what_comes_today() -> void:
	await _village()
	_kill(victims[0])
	await frames(10)
	_kill(victims[1])
	await _run(60 * 5)
	assert_false(watch.muster.active)
	assert_eq(watch.muster.musters, 0)
	assert_eq(watch.muster.bell_left, 0, "no alarm")
	assert_eq(_count(R.MUSTER), 0)


func test_switched_off_the_dead_call_nobody() -> void:
	var t: VillageTuning = load(VillageTuning.PATH) as VillageTuning
	_deaths_was = t.muster_deaths
	t.muster_deaths = 0
	await _village()
	for i: int in range(3):
		_kill(victims[i])
		await frames(10)
	var most: int = await _run(60 * 5)
	assert_false(watch.muster.active)
	assert_eq(watch.muster.musters, 0)
	assert_eq(_count(R.MUSTER), 0)
	assert_eq(most, WATCHMEN, "who saw it fights, as before, however many")


func _strike(a: CombatActor) -> void:
	var result: HitResult = HitResult.new()
	result.damage_dealt = 1.0
	a.apply_hit(hit_info(1.0, 0.0, Enums.BodyPart.TORSO), result)


func test_who_comes_back_just_after_the_end_meets_no_more_than_the_level_allows() -> void:
	await _village(Difficulty.Level.EASY)
	var cap: int = Difficulty.now().muster_at_once
	for i: int in range(3):
		_kill(victims[i])
		await frames(10)
	await _run(60 * 10)
	player.global_position = Vector3(0.0, 0.05, 80.0)
	assert_true(await wait_for(func() -> bool: return not watch.muster.active, 60 * 150) >= 0, "it ends")
	await _run(60 * 3)
	var middle: Vector3 = Vector3.ZERO
	for a: CombatActor in watchmen:
		middle += a.global_position / float(watchmen.size())
	player.global_position = Vector3(middle.x, 0.05, middle.z + 6.0)
	var most: int = await _run(60 * 25)
	assert_eq(most, cap, "fought at once after the end: %d" % most)
	assert_false(watch.muster.active)
	var waiting: int = 0
	for a: CombatActor in watchmen:
		if watch.mood_of(a.actor_id).reaction == R.MUSTER:
			waiting += 1
			var d: float = a.global_position.distance_to(player.global_position)
			assert_true(d >= watch.tuning.muster_keep_m - 0.5 and d <= watch.tuning.muster_wait_m + 2.0, "%s stands off: %.1f m" % [a.actor_id, d])
	assert_true(waiting >= 2, "refused a place, they stand and wait: %d" % waiting)
	for a: CombatActor in watchmen:
		if watch.mood_of(a.actor_id).reaction == R.MUSTER:
			_strike(a)
			assert_true(watch.mood_of(a.actor_id).is_fighting(), "struck, he fights")
			break
	most = await _run(60 * 5)
	assert_true(most <= cap, "struck after the end: %d fought at once" % most)
	player.global_position = Vector3(0.0, 0.05, 80.0)
	await _run(60 * 3)
	assert_eq(_count(R.MUSTER), 0, "the player gone, nobody is left holding back")
	assert_eq(watch.muster.fighters().size(), 0, "nor fighting")


## Three bodies the watch knows of, nobody saw it done.
func _unknown_culprit() -> void:
	for i: int in range(3):
		var id: StringName = victims[i].actor_id
		Game.npc(watchmen[0].actor_id).knows.append(StringName(VillageRules.FACT_BODY + String(id)))
		watch.muster.died(id, victims[i].global_position, false)


func test_a_struck_watchman_keeps_the_fight_on_past_the_search() -> void:
	await _village()
	_unknown_culprit()
	await _run(60 * 25)
	assert_false(watch.muster.knows_culprit)
	var w: CombatActor = watchmen[0]
	var away: Vector3 = w.global_position * 2.0 - player.global_position
	w.look_at(Vector3(away.x, w.global_position.y, away.z), Vector3.UP)      # his back to the player: shot from out of sight
	_strike(w)
	assert_true(watch.muster.knows_culprit, "the watch knows who it is")
	assert_true(watch.muster.known_at.distance_to(player.global_position) < 0.5, "and where")
	var most: int = await _run(int(watch.tuning.muster_search_s * 60.0) + 60 * 10)
	assert_true(most >= 1, "he fights")
	assert_true(watch.muster.active, "the search timer does not break the fight off")
	assert_true(watch.muster.fighters().size() >= 1, "still fighting")


func test_told_later_who_did_it_with_nobody_new_dead() -> void:
	await _village()
	_unknown_culprit()
	assert_false(watch.muster.knows_culprit)
	Game.npc(watchmen[1].actor_id).knows.append(StringName(VillageRules.FACT_MURDER + String(victims[0].actor_id)))
	watch.muster.check()
	assert_true(watch.muster.knows_culprit)
	assert_eq(watch.muster.musters, 1)
