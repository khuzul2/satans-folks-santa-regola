extends AiTestBase
## M3-05 with M3-06: a person of the director's village who is struck flees to their own door, goes in, and comes out again later.

var watch: VillageWatch
var director: VillageDirector
var doors: Dictionary[StringName, Door] = {}


func _village(hour: float) -> void:
	await make_world(7)
	player.combat.set_loadout([] as Array[WeaponDef])
	Clock.set_hour(hour)
	var places: Dictionary[StringName, PlaceDef] = VillageFixture.places()
	var stage: Node3D = Node3D.new()
	VillageFixture.clear_arena(arena)
	arena.add_child(stage)
	var ground: StaticBody3D = StaticBody3D.new()                 # the fixture's village is wider than the arena floor
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(600.0, 1.0, 600.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.52
	stage.add_child(ground)
	doors = VillageFixture.doors(stage, places)
	director = VillageDirector.new()
	director.places_override = places
	director.player = player
	stage.add_child(director)
	watch = VillageWatch.make(stage)


func test_the_day_goes_on_for_an_innocent_and_a_struck_person_goes_indoors() -> void:
	await _village(11.0)
	player.global_position = Vector3(0.0, 0.05, -60.0)
	var who: StringName = &""          # whoever has the first house in this valley: the seed shares out the days
	for id: StringName in director.people():
		var home: PlaceDef = director.home_of(id)
		if home != null and home.id == &"plc_home_house_1":
			who = id
			break
	var got: int = await wait_for(func() -> bool: return director.body_of(who) != null and watch.mood_of(who) != null, 600)
	assert_true(got >= 0, "%s has a body and a mood" % who)
	var a: CombatActor = director.body_of(who)
	if a == null:
		return
	player.global_position = a.global_position + Vector3(0.0, 0.05, 1.5)
	await frames(30)
	assert_eq(a.perception.suspicion, 0.0)
	var info: HitInfo = hit_info(5.0, 0.0, Enums.BodyPart.TORSO)
	blow(a, info)
	await frames(30)
	assert_true(watch.mood_of(who).history.has(int(VillageRules.Reaction.FLEE)), "%s" % [watch.mood_of(who).history])
	player.global_position = Vector3(0.0, 0.05, -60.0)
	var flag: StringName = ScheduleRules.stay_home_flag(who)
	got = await wait_for(func() -> bool: return Game.flag(flag), 60 * 45)
	assert_true(got >= 0, "keeps to the house after the flight")
	got = await wait_for(func() -> bool: return director.is_indoors(who), 60 * 120)
	var b: CombatActor = director.body_of(who)
	assert_true(got >= 0, "went in; at %s home %s provoked %s mood %s" % [director.position_of(who), director.home_of(who).outside,
			(b.brain as VillagerBrain).provoked if b != null else false, watch.mood_of(who).history if watch.mood_of(who) != null else []])
	got = await wait_for(func() -> bool: return not Game.flag(flag), 60 * 30)
	assert_true(got >= 0, "and the fright passes")
