extends AiTestBase
## An animal of the flock hurt or killed where villagers see it: they take it as a blow on one of their own (they run, the watch in
## sight comes) and remember it so, and never as a killing. Villagers walking through are stepped aside for.


class StillBrain:
	extends VillagerBrain

	func tick(delta: float) -> void:
		if mood != null and mood.call(&"tick", delta):
			return
		actor.play(&"idle")


var watch: VillageWatch
var _director: VillageDirector
var _flock: VillageFlock


func after_each() -> void:
	super.after_each()
	if _director != null:
		_director.free()
		_director = null


func _ready_world() -> void:
	await make_world(5)
	player.combat.set_loadout([] as Array[WeaponDef])
	Clock.set_hour(11.0)
	watch = VillageWatch.make(arena)
	_director = VillageDirector.new()
	_flock = VillageFlock.new(_director, load(VillageFlockTuning.PATH) as VillageFlockTuning)
	arena.add_child(_flock)
	_flock.set_physics_process(false)


func _person(id: StringName, at: Vector3, watchman: bool = false) -> CombatActor:
	var profile: ActorDef = Content.actor(&"en_watchman" if watchman else &"en_villager")
	var a: CombatActor = profile.scene.instantiate() as CombatActor
	a.fixed_id = id
	a.civil = true
	a.brain_maker = func() -> Brain: return StillBrain.new()
	arena.add_child(a)
	a.global_position = at
	var d: Vector3 = Vector3(0.0, 0.0, -3.0) - at
	a.rotation.y = atan2(-d.x, -d.z)
	await frames(20)
	return a


func test_a_beast_killed_in_sight_is_minded_as_a_blow() -> void:
	await _ready_world()
	var a: CombatActor = await _person(&"amb_01", Vector3(3.0, 0.0, -5.0))
	var w: CombatActor = await _person(&"amb_15", Vector3(-3.0, 0.0, -5.0), true)
	var goat: VillageFlock.Animal = _flock.animals[0]
	goat.at = Vector3(0.0, 0.0, -3.0)
	var before: int = Game.state.run.standing_hundredths
	_flock.hurt(goat, 1000.0, &"player")
	assert_true(goat.dead)
	var fact: StringName = StringName(VillageRules.FACT_VIOLENCE + String(goat.id))
	for id: StringName in [&"amb_01", &"amb_15"]:
		assert_true(Game.npc(id).knows.has(fact), "%s remembers it" % id)
		assert_false(Game.npc(id).knows.has(VillageRules.SAW_KILLING), "%s saw no killing" % id)
	assert_eq(watch.mood_of(a.actor_id).reaction, VillageRules.Reaction.FLEE, "the villager runs, as from a blow")
	assert_true(watch.mood_of(w.actor_id).history.size() > 0, "the watch in sight acts: %s" % [watch.mood_of(w.actor_id).history])
	await frames(120)
	assert_eq(Game.state.run.standing_hundredths - before, -50, "the cost as it was")
	assert_false(Game.state.run.deed_counts.has("deed_murder:%s" % goat.id))
	assert_true(watch.unfound().is_empty(), "no body to find")


func test_a_villager_walking_through_is_stepped_aside_for() -> void:
	await _ready_world()
	var goat: VillageFlock.Animal = _flock.animals[0]
	goat.at = Vector3(0.0, 0.0, -3.0)
	var walker: CombatActor = await _person(&"amb_01", Vector3(0.5, 0.0, -3.0))
	walker.set_physics_process(false)
	var p: VillageDirector.Person = VillageDirector.Person.new()
	p.id = &"amb_01"
	p.body = walker
	_director._people.append(p)
	walker.velocity = Vector3.ZERO
	_flock._find_walkers()
	assert_eq(_flock._push_off(goat).x, _others_push(goat), "one who stands is left be")
	walker.velocity = Vector3(0.0, 0.0, 1.4)
	_flock._find_walkers()
	assert_true(_flock._push_off(goat).x < _others_push(goat) - 0.2, "they make way")


## The push on `a` from everything but walkers.
func _others_push(a: VillageFlock.Animal) -> float:
	var held: Array[CombatActor] = _flock._walkers.duplicate()
	_flock._walkers.clear()
	var x: float = _flock._push_off(a).x
	_flock._walkers.assign(held)
	return x
