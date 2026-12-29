extends AiTestBase
## What the review of the living village found (M3-05, M3-06): doors left half way, finders of bodies, witnesses at a grave,
## the watch's order, the doors by day, unarmed villagers, corpses that stay, and people who are not seen to vanish.

const R = VillageRules.Reaction


## A reaction that owns the body and does nothing with it.
class HeldMood:
	extends RefCounted

	func tick(_delta: float) -> bool:
		return true


class StillBrain:
	extends VillagerBrain

	func tick(delta: float) -> void:
		if mood != null and mood.call(&"tick", delta):
			return
		actor.play(&"idle")


var watch: VillageWatch
var director: VillageDirector
var places: Dictionary[StringName, PlaceDef] = {}
var doors: Dictionary[StringName, Door] = {}


func after_each() -> void:
	BurialRules.forced = -1
	super.after_each()


## The fixture's village on a ground of its own, its director, and with `watched` the watch too.
func _village(hour: float, watched: bool = false) -> void:
	await make_world(7)
	player.combat.set_loadout([] as Array[WeaponDef])
	Clock.set_hour(hour)
	places = VillageFixture.places()
	var stage: Node3D = Node3D.new()
	arena.add_child(stage)
	var ground: StaticBody3D = StaticBody3D.new()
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
	watch = VillageWatch.make(stage) if watched else null
	player.global_position = Vector3(0.0, 0.05, -60.0)
	await frames(240)


## Somebody with a body whose home is a house of the fixture, sent to stand before its door; the director takes them in.
func _sent_home() -> StringName:
	for id: StringName in director.people():
		var home: PlaceDef = director.home_of(id)
		if home == null or home.door_id == &"" or director.body_of(id) == null or director.at_door(id):   # (some sleep out of the village)
			continue
		Game.set_flag(ScheduleRules.stay_home_flag(id))
		await frames(2)
		var a: CombatActor = director.body_of(id)
		a.global_position = home.outside + Vector3.UP * 0.05
		var got: int = await wait_for(func() -> bool: return director.at_door(id), 120)
		assert_true(got >= 0, "%s at the door" % id)
		return id
	assert_true(false, "somebody with a house")
	return &""


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_called_away_at_the_door_one_lets_it_go_and_does_not_come_back_in_a_straight_line() -> void:
	await _village(11.0)
	var who: StringName = await _sent_home()
	var a: CombatActor = director.body_of(who)
	var brain: VillagerBrain = a.brain as VillagerBrain
	var door_id: StringName = director.home_of(who).door_id
	brain.mood = HeldMood.new()
	brain.routine_paused = true
	await frames(3)
	assert_false(director.at_door(who), "the door phase is left when something else takes the body")
	assert_eq(director._door_users.get(door_id, 0), 0, "and the door released")
	a.global_position += Vector3(30.0, 0.0, 0.0)
	brain.mood = null
	brain.routine_paused = false
	await frames(5)
	assert_false(brain.direct, "back by the way, not straight at the door")


func test_carried_far_from_the_door_the_going_in_is_over() -> void:
	await _village(11.0)
	var who: StringName = await _sent_home()
	var a: CombatActor = director.body_of(who)
	a.global_position += Vector3(30.0, 0.0, 0.0)
	await frames(3)
	assert_false(director.at_door(who))
	assert_false((a.brain as VillagerBrain).direct)


func test_a_player_inside_the_door_does_not_send_the_owner_walking_away() -> void:
	await _village(11.0)
	var who: StringName = await _sent_home()
	var home: PlaceDef = director.home_of(who)
	var door: Door = doors[home.door_id]
	var inward: Vector3 = (home.position - home.outside).normalized()
	player.global_position = home.outside + inward * 1.75 + Vector3.UP * 0.05
	var far: float = 0.0
	for i: int in range(60 * 15):
		await tree.physics_frame
		var a: CombatActor = director.body_of(who)
		if a != null:
			far = maxf(far, _flat(a.global_position, door.global_position))
	assert_true(far < 3.0, "waits near the door: %.1f m" % far)


func test_nobody_vanishes_in_front_of_a_player_in_their_house() -> void:
	await _village(11.0)
	var who: StringName = await _sent_home()
	var home: PlaceDef = director.home_of(who)
	var inward: Vector3 = (home.position - home.outside).normalized()
	player.global_position = home.position + inward * 1.2 + Vector3.UP * 0.05
	await frames(60 * 20)
	assert_not_null(director.body_of(who), "still there with the player in the room")
	assert_false(director.at_door(who))
	assert_eq(director._door_users.get(home.door_id, 0), 0)
	player.global_position = Vector3(0.0, 0.05, -60.0)
	await frames(10)
	assert_null(director.body_of(who), "gone once nobody is there to see")


func test_nobody_appears_in_front_of_a_player_in_their_house() -> void:
	await _village(11.0)
	var p: VillageDirector.Person = null
	for q: VillageDirector.Person in director._people:
		if q.body == null and places.has(q.home) and places[q.home].indoors and places[q.home].door_id != &"":
			p = q
			break
	if p == null:
		p = director._people[0]
		director._drop(p)
	var home: PlaceDef = places[p.home]
	director.set_physics_process(false)
	p.slot = PlaceSlot.new()
	p.slot.from_place = p.home
	p.slot.to_place = &"plc_well"
	p.way = director._way(p.home, &"plc_well")
	p.way_m = director._length(p.way)
	director._trim(p)
	p.placed = true
	director._making = null
	player.global_position = home.position + Vector3.UP * 0.05
	director._maybe_make(p)
	assert_null(p.body, "not while the player is in the house")
	player.global_position = Vector3(0.0, 0.05, -60.0)
	director._maybe_make(p)
	assert_not_null(p.body)


func test_a_wound_is_kept_and_suspicion_fades_without_a_body() -> void:
	await _village(11.0, true)
	var who: StringName = &""
	for id: StringName in director.people():
		if director.body_of(id) != null:
			who = id
			break
	var a: CombatActor = director.body_of(who)
	a.health = 25.0
	await frames(3)
	var p: VillageDirector.Person = director._person(who)
	director._drop(p)
	p.away = true                       # stays without a body
	director.set_physics_process(false)
	Game.npc(who).suspicion = 50.0
	await frames(200)
	assert_true(Game.npc(who).suspicion < 50.0, "fades: %.1f" % Game.npc(who).suspicion)
	p.away = false
	p.placed = false
	director._resync = true
	director.set_physics_process(true)
	Clock.set_hour(12.0)
	await frames(2)
	player.global_position = director.rule_position(who) + Vector3(0.0, 0.05, -10.0)   # only the near have bodies, wherever noon takes them
	var got: int = await wait_for(func() -> bool: return director.body_of(who) != null, 600)
	assert_true(got >= 0, "%s has a body again" % who)
	if got >= 0:
		assert_eq(director.body_of(who).health, 25.0)


func test_a_door_is_not_shut_in_the_player_s_face_and_is_shut_once_they_go() -> void:
	await _village(11.0)
	var home: PlaceDef = places[&"plc_home_house_1"]
	var door: Door = doors[home.door_id]
	assert_eq(director._door_users.get(home.door_id, 0), 0, "nobody is going through it")
	var by_door: Vector3 = door.global_position + (home.outside - home.position).normalized() * 1.8 + Vector3.UP * 0.05
	door.set_state(Enums.DoorState.OPEN)
	player.global_position = by_door
	director._close_behind(home.door_id, door)
	await frames(10)
	assert_true(door.is_open(), "left open while the player stands at it")
	player.global_position = Vector3(0.0, 0.05, -60.0)
	await frames(3)
	assert_eq(door.state(), Enums.DoorState.LOCKED, "shut and locked once they are gone")


func test_a_blow_still_waiting_to_be_booked_is_in_the_save_made_on_leaving() -> void:
	await _village(11.0, true)
	var victim: CombatActor = null
	for id: StringName in director.people():
		if director.body_of(id) != null:
			victim = director.body_of(id)
			break
	var key: String = "%s:%s" % [VillageWatch.DEED_VIOLENCE, victim.actor_id]
	watch.violence(victim)
	assert_false(Game.state.run.deed_counts.has(key), "not booked before they are left alone")
	var dir: String = OS.get_cache_dir().path_join("sfsr_leaving_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var store: SaveStore = SaveStore.new(dir)
	Saves.service.begin(store, &"valley_1")
	assert_true(Saves.save_leaving())
	Saves.service.end()
	var run: Dictionary = store.read(&"valley_1").data["run"]
	var counts: Dictionary = run["deed_counts"]
	assert_true(counts.has(key), "%s" % [counts])
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func test_a_villager_with_nothing_in_hand_strikes_with_the_hand() -> void:
	await _village(11.0)
	for id: StringName in director.people():
		var a: CombatActor = director.body_of(id)
		if a == null or a.actor_def.combat_profile != &"en_villager":
			continue
		var brain: HumanoidBrain = a.brain as HumanoidBrain
		for distance: float in [0.5, 1.0, 2.0]:
			assert_eq(brain._choose_attack(distance).id, &"punch")
		return
	assert_true(false, "a villager with a body")


func test_an_unfound_body_is_laid_out_again_when_the_valley_is_rebuilt() -> void:
	await _village(11.0, true)
	director._drop(director._person(&"amb_01"))          # as a rebuilt valley has it: dead, and no body
	Game.kill_npc(&"amb_01", &"fire", 0)
	var e: Evidence = Evidence.new()
	e.kind = Enums.EvidenceKind.BODY
	e.subject_id = &"amb_01"
	e.position = Vector3(200.0, 0.0, 200.0)
	Game.add_evidence(e)
	var booked: int = Game.state.run.deed_counts.size()
	watch.lay_out_bodies()
	await frames(30)
	var body: CombatActor = director.body_of(&"amb_01")
	assert_not_null(body, "the same person lies there")
	if body == null:
		return
	assert_true(body.is_dead())
	assert_true(_flat(body.global_position, e.position) < 1.5)
	var head: Vector3 = body.skeleton.global_transform * body.skeleton.get_bone_global_pose(body.skeleton.find_bone(&"Head")).origin
	assert_true(head.y - body.global_position.y < 0.7, "lying: head at %.2f" % (head.y - body.global_position.y))
	assert_eq(Game.state.run.deed_counts.size(), booked, "nothing booked anew")


func test_nobody_gathers_where_nothing_lies() -> void:
	await _village(11.0, true)
	var seer: CombatActor = null
	for id: StringName in director.people():
		if director.body_of(id) != null:
			seer = director.body_of(id)
			break
	var e: Evidence = Evidence.new()
	e.kind = Enums.EvidenceKind.BODY
	e.subject_id = &"en_brigand#9"
	e.position = seer.global_position + seer.forward() * 2.0
	Game.add_evidence(e)
	await frames(150)
	for id: StringName in watch.moods:
		assert_false(watch.moods[id].history.has(int(R.LISTEN)) or watch.moods[id].history.has(int(R.CALL_WATCH)), "%s" % id)


# --- on the arena floor ----------------------------------------------------------------------------------------

func _arena(hour: float) -> void:
	await make_world(5)
	player.combat.set_loadout([] as Array[WeaponDef])
	Clock.set_hour(hour)
	watch = VillageWatch.make(arena)


func _person(id: StringName, at: Vector3, face: Vector3, watchman: bool = false) -> CombatActor:
	var profile: ActorDef = Content.actor(&"en_watchman" if watchman else &"en_villager")
	var a: CombatActor = profile.scene.instantiate() as CombatActor
	a.fixed_id = id
	a.civil = true
	a.brain_maker = func() -> Brain: return StillBrain.new()
	arena.add_child(a)
	a.global_position = at
	var d: Vector3 = face - at
	a.rotation.y = atan2(-d.x, -d.z)
	await frames(20)
	return a


func test_a_villager_who_finds_a_body_with_no_watch_runs_from_it() -> void:
	await _arena(11.0)
	player.global_position = Vector3(0.0, 0.05, 60.0)
	var victim: CombatActor = await _person(&"amb_01", Vector3(5.0, 0.0, -10.0), Vector3(5.0, 0.0, -22.0))
	var finder: CombatActor = await _person(&"amb_02", Vector3(5.0, 0.0, -4.0), Vector3(5.0, 0.0, -10.0))
	var corpse: Vector3 = victim.global_position
	victim.die(null)
	await frames(60 * 8)
	var mood: VillageMood = watch.mood_of(finder.actor_id)
	assert_eq(mood.reaction, R.FLEE, "%s" % [mood.history])
	assert_true(_flat(finder.global_position, corpse) > 9.0, "away from it: %.1f m" % _flat(finder.global_position, corpse))


func test_a_lone_watchman_who_finds_a_body_shouts_and_stands_by_it() -> void:
	await _arena(11.0)
	player.global_position = Vector3(0.0, 0.05, 60.0)
	var victim: CombatActor = await _person(&"amb_01", Vector3(5.0, 0.0, -10.0), Vector3(5.0, 0.0, -22.0))
	var w: CombatActor = await _person(&"amb_15", Vector3(5.0, 0.0, -4.0), Vector3(5.0, 0.0, -10.0), true)
	var corpse: Vector3 = victim.global_position
	victim.die(null)
	await frames(75)
	var mood: VillageMood = watch.mood_of(w.actor_id)
	assert_eq(mood.reaction, R.CALL_WATCH, "%s" % [mood.history])
	assert_true(mood.finding_left_s > 0.0, "shouting")
	await frames(60 * 8)
	var off: float = _flat(w.global_position, corpse)
	assert_true(off > 1.0 and off < 3.0, "stands by it, not on it: %.1f m" % off)


func test_a_murder_at_a_burial_is_seen_by_the_mourners() -> void:
	await _arena(9.6)                                  # they have walked up from Mass and stand at the grave
	Game.kill_npc(&"en_villager#700", &"player", 0)
	Game.state.time.day += 1
	var church: Node3D = Node3D.new()
	church.position = Vector3(15.3, 0.0, -11.0)
	arena.add_child(church)
	var burial: BurialDirector = BurialDirector.new()
	burial.ground_from_field = false
	church.add_child(burial)
	burial.refresh(false)
	await frames(10)
	var standing: int = Game.state.run.standing_hundredths
	var victim: CombatActor = burial.mourners[1]
	blow(victim, hit_info(500.0, 0.0, Enums.BodyPart.TORSO))
	await frames(5)
	assert_true(victim.is_dead())
	assert_true(WitnessService.current().last_seers.size() > 0, "the mourners saw it")
	assert_true(Game.state.run.standing_hundredths < standing, "Standing drops")


func test_a_following_watchman_still_minds_blood() -> void:
	await _arena(11.0)
	Game.state.run.standing_hundredths = -100
	var w: CombatActor = await _person(&"amb_15", Vector3(5.0, 0.0, -11.0), Vector3.ZERO, true)
	var mood: VillageMood = watch.mood_of(w.actor_id)
	var got: int = await wait_for(func() -> bool: return mood.reaction == R.FOLLOW, 600)
	assert_true(got >= 0, "follows: %s" % [mood.history])
	Game.set_blood(600.0)
	got = await wait_for(func() -> bool: return mood.reaction == R.ORDER, 600)
	assert_true(got >= 0, "and orders when there is blood: %s" % [mood.history])


func test_an_unfound_body_outlasts_the_corpse_limit() -> void:
	await _arena(23.0)
	player.global_position = Vector3(0.0, 0.05, 60.0)
	var victim: CombatActor = await _person(&"amb_01", Vector3(0.0, 0.0, -8.0), Vector3(0.0, 0.0, -20.0))
	victim.die(null)
	for i: int in range(CombatActor.CORPSE_LIMIT + 2):
		var e: CombatActor = spawn(&"en_brigand", Vector3(-10.0 + 2.0 * i, 0.0, 30.0))
		await frames(2)
		e.die(null)
	await frames(5)
	assert_true(is_instance_valid(victim), "still lying there")


func _door(id: StringName, at: Vector3) -> Door:
	var door: Door = (load(VillageFixture.DOOR_SCENE) as PackedScene).instantiate() as Door
	door.door_id = id
	door.locked = true
	door.position = at
	arena.add_child(door)
	return door


func test_village_homes_are_unlocked_by_day_at_standing_nought_and_locked_at_dusk_and_below() -> void:
	await _arena(11.0)
	Game.state.world.doors.clear()
	var home: Door = _door(&"door_house_1_front", Vector3(8.0, 0.0, 0.0))
	var rectory: Door = _door(&"door_rectory_front", Vector3(-8.0, 0.0, 0.0))
	watch.keep_doors()
	assert_eq(home.state(), Enums.DoorState.CLOSED, "a home, unlocked by day")
	assert_eq(rectory.state(), Enums.DoorState.LOCKED, "a special building stays locked")
	Game.state.run.standing_hundredths = -100
	watch.keep_doors()
	assert_eq(home.state(), Enums.DoorState.LOCKED, "Standing -1")
	Game.state.run.standing_hundredths = 0
	watch.keep_doors()
	assert_eq(home.state(), Enums.DoorState.CLOSED)
	# saved by day, loaded, and dusk falls
	var saved: String = JSON.stringify(Game.state.to_dict())
	Game.new_game(1)
	var data: Dictionary = JSON.parse_string(saved)
	Game.state = GameState.from_dict(data)
	assert_eq(home.state(), Enums.DoorState.CLOSED)
	Clock.set_hour(23.0)
	watch.keep_doors()
	assert_eq(home.state(), Enums.DoorState.LOCKED, "locked at night as before")
	assert_eq(rectory.state(), Enums.DoorState.LOCKED)


func test_the_day_lock_flags_survive_a_save() -> void:
	await _arena(11.0)
	Game.state.world.doors.clear()
	var home: Door = _door(&"door_house_1_front", Vector3(8.0, 0.0, 0.0))
	home.set_state(Enums.DoorState.CLOSED)              # the player has been in before
	Game.state.run.standing_hundredths = -100
	watch.keep_doors()
	assert_eq(home.state(), Enums.DoorState.LOCKED)
	var saved: String = JSON.stringify(Game.state.to_dict())
	Game.new_game(1)
	var data: Dictionary = JSON.parse_string(saved)
	Game.state = GameState.from_dict(data)
	assert_true(Game.state.run.flags.has(&"locked_by_day:door_house_1_front"))
	Clock.set_hour(23.0)
	watch.keep_doors()
	assert_eq(home.state(), Enums.DoorState.CLOSED, "as it was before the village locked it")
