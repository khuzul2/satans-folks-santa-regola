extends AiTestBase
## What more eyes change (plan-66 part C): with many about, only a few cry out or run to the watch, only so many stand round
## bodies, and the village's people do not keep the churchyard from a burial.

const R = VillageRules.Reaction


## A villager's brain with the seam and no routine of its own.
class StillBrain:
	extends VillagerBrain

	func tick(delta: float) -> void:
		if mood != null and mood.call(&"tick", delta):
			return
		actor.play(&"idle")


## The day's routine and nothing else.
class RoutineBrain:
	extends VillagerBrain

	func tick(delta: float) -> void:
		_routine(delta)


var watch: VillageWatch
var people: Array[CombatActor] = []


func after_each() -> void:
	BurialRules.forced = -1
	people.clear()
	super.after_each()


func _village(hour: float) -> void:
	await make_world(5)
	player.combat.set_loadout([] as Array[WeaponDef])
	Clock.set_hour(hour)
	watch = VillageWatch.make(arena)


func _person(id: StringName, at: Vector3, face: Vector3, watchman: bool = false, routine: bool = false) -> CombatActor:
	var profile: ActorDef = Content.actor(&"en_watchman" if watchman else &"en_villager")
	var a: CombatActor = profile.scene.instantiate() as CombatActor
	a.fixed_id = id
	a.civil = true
	a.brain_maker = func() -> Brain: return RoutineBrain.new() if routine else StillBrain.new()
	arena.add_child(a)
	a.global_position = at
	var d: Vector3 = face - at
	a.rotation.y = atan2(-d.x, -d.z)
	people.append(a)
	return a


func _mood(a: CombatActor) -> VillageMood:
	return watch.mood_of(a.actor_id)


## Ten villagers in a half ring, all looking at the player.
func _ring() -> void:
	for i: int in range(10):
		var at: Vector3 = Vector3(sin(deg_to_rad(-60.0 + 13.0 * i)), 0.0, -cos(deg_to_rad(-60.0 + 13.0 * i))) * 7.0
		_person(StringName("amb_%02d" % (i + 1)), at, Vector3.ZERO)
	await frames(20)


func test_blood_in_a_crowd_sends_only_two_to_the_watch() -> void:
	await _village(11.0)
	var w: CombatActor = _person(&"amb_48", Vector3(0.0, 0.0, 30.0), Vector3(0.0, 0.0, 60.0), true)
	Game.set_blood(600.0)
	await _ring()
	var most: int = 0
	for i: int in range(60 * 10):
		await tree.physics_frame
		var callers: int = 0
		for a: CombatActor in people:
			if a != w and _mood(a).reaction == R.CALL_WATCH:
				callers += 1
		most = maxi(most, callers)
	assert_eq(most, watch.tuning.callers_max, "some run for the watch, not the whole square")
	var quiet: int = 0
	for a: CombatActor in people:
		if a != w and (_mood(a).history.has(int(R.AVOID)) or _mood(a).history.has(int(R.STARE))):
			quiet += 1
	assert_true(quiet >= 8 - watch.tuning.callers_max, "the others look or back off: %d" % quiet)


## Ten who take fright in the same moment: only so many raise their voices in any window.
func test_a_fright_of_ten_raises_only_so_many_voices() -> void:
	await _village(11.0)
	player.global_position = Vector3(0.0, 0.05, 60.0)
	await _ring()
	var made: Array[int] = []
	for a: CombatActor in people:
		_mood(a).begin(R.FLEE)
	var window: int = int(watch.tuning.cries_window_s * 60.0)
	var most: int = 0
	for i: int in range(window * 2):
		await tree.physics_frame
		made.append(watch.cries_made)
		most = maxi(most, made[i] - (made[i - window + 1] if i >= window - 1 else 0))
	assert_eq(most, watch.tuning.cries_max, "%d cries in %.0f s" % [most, watch.tuning.cries_window_s])


func test_many_bodies_do_not_draw_the_whole_village() -> void:
	await _village(11.0)
	player.global_position = Vector3(0.0, 0.05, 60.0)
	var dead: Array[CombatActor] = []
	for i: int in range(5):
		dead.append(_person(StringName("amb_%02d" % (i + 30)), Vector3(-8.0 + 4.0 * i, 0.0, -8.0), Vector3(0.0, 0.0, -20.0)))
	for i: int in range(20):
		_person(StringName("amb_%02d" % (i + 1)), Vector3(-9.5 + float(i % 10) * 2.1, 0.0, 4.0 + 3.0 * float(i / 10)), Vector3(0.0, 0.0, 40.0))
	await frames(20)
	for a: CombatActor in dead:
		a.die(null)
	var most: int = 0
	for i: int in range(60 * 6):
		await tree.physics_frame
		most = maxi(most, watch.gathered())
	assert_eq(watch.unfound().size(), 0, "all five found")
	assert_true(most >= watch.tuning.gather_min and most <= watch.tuning.gather_total_max, "%d" % most)


func test_the_people_about_do_not_put_off_a_burial() -> void:
	await _village(7.0)
	Game.kill_npc(&"en_villager#700", &"player", 0)
	Game.state.time.day += 1
	for i: int in range(30):
		_person(StringName("amb_%02d" % (i + 1)), Vector3(-12.0 + float(i % 10) * 2.5, 0.0, 20.0 + 3.0 * float(i / 10)), Vector3(0.0, 0.0, 60.0))
	await frames(10)
	var church: Node3D = Node3D.new()
	church.position = Vector3(15.3, 0.0, -11.0)
	arena.add_child(church)
	var burial: BurialDirector = BurialDirector.new()
	burial.ground_from_field = false
	church.add_child(burial)
	player.global_position = Vector3(0.0, 0.05, 60.0)
	burial.refresh(false)
	assert_true(burial.active, "a burial with thirty of the village out")


## The player on the very spot somebody walks to (the Regola, plan step 7): they stop beside the player instead of walking round and
## round, and take their spot once it is free.
func test_who_finds_the_player_on_their_spot_waits_beside_them() -> void:
	await _village(11.0)
	player.global_position = Vector3(0.0, 0.05, 0.0)
	var a: CombatActor = _person(&"amb_01", Vector3(1.2, 0.0, 3.0), Vector3.ZERO, false, true)
	await frames(5)
	var brain: VillagerBrain = a.brain as VillagerBrain
	brain.goal = Vector3(-0.15, 0.0, 0.35)
	brain.goal_speed = 1.2
	await frames(60 * 5)
	var stood: Vector3 = a.global_position
	var most: float = 0.0
	for i: int in range(60 * 3):
		await tree.physics_frame
		most = maxf(most, a.global_position.distance_to(stood))
	assert_true(most < 0.05, "stands still beside the player: %.2f m" % most)
	assert_true(a.global_position.distance_to(brain.goal) < VillagerBrain.HOLD_M, "near the spot: %.2f m" % a.global_position.distance_to(brain.goal))
	player.global_position = Vector3(0.0, 0.05, -4.0)
	await frames(60 * 3)
	assert_true(a.global_position.distance_to(brain.goal) <= VillagerBrain.ARRIVE_M + 0.05, "takes it when it is free: %.2f m" % a.global_position.distance_to(brain.goal))
