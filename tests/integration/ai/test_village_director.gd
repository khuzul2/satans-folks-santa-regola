class_name TestVillageDirector
extends TestCase
## M3-06, M3-09: bodies live the schedules on flat ground with the stand-in places and doors of VillageFixture. A body with nothing but
## a position stands in for the player, without a camera: everything near is then in view, so nothing may jump.

const NEAR_M: float = 2.0
const AT_DOOR_M: float = 4.5                 # going in or out, seen from in front of the door
const ON_DOORSTEP_M: float = 0.7
const STUCK_M: float = 4.0
const STUCK_S: float = 20.0
const FAST: float = 4.0                      # game seconds a tick: FAST/60

var _tree: SceneTree
var _port: SubViewport
var _stage: Node3D
var _eye: Node3D
var _director: VillageDirector
var _places: Dictionary[StringName, PlaceDef]
var _doors: Dictionary[StringName, Door]


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_places = VillageFixture.places()


func after_each() -> void:
	Engine.time_scale = 1.0
	_free_village()
	Game.new_game(1)
	await _frames(3)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _make_village(hour: float, eye: Vector3 = Vector3(0.0, 1.6, 0.0)) -> void:
	Clock.set_hour(hour)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_stage = Node3D.new()
	_port.add_child(_stage)
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(600.0, 2.0, 600.0)
	shape.shape = box
	shape.position.y = -1.0
	floor_body.add_child(shape)
	_stage.add_child(floor_body)
	_doors = VillageFixture.doors(_stage, _places)
	_eye = Node3D.new()
	_stage.add_child(_eye)
	_eye.global_position = eye
	_director = VillageDirector.new()
	_director.places_override = _places
	_director.player = _eye
	_stage.add_child(_director)


func _free_village() -> void:
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_director = null


## Every body is made and everybody is where the hour puts them.
func _settle() -> void:
	await _frames(24 * 7)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _gap(id: StringName) -> float:
	var body: CombatActor = _director.body_of(id)
	var rule: Vector3 = _director.rule_position(id)
	var gap: float = _flat(body.global_position, rule)
	var slot: PlaceSlot = _director.slot_of(id)
	for place_id: StringName in [slot.from_place, slot.to_place]:
		var p: PlaceDef = _places[place_id]
		if p.indoors and _flat(body.global_position, p.outside) <= AT_DOOR_M and _director.at_door(id):
			gap = 0.0
		if p.indoors and slot.from_place == slot.to_place and _flat(body.global_position, p.outside) <= ON_DOORSTEP_M:
			gap = 0.0                                  # there this very moment: the door is opened next
	return gap


## Those out of doors by the rule who have no body, or are not where it says.
func _wrong() -> Array[String]:
	var out: Array[String] = []
	for id: StringName in _director.people():
		var slot: PlaceSlot = _director.slot_of(id)
		var indoors: bool = slot.from_place == slot.to_place and _places[slot.to_place].indoors
		if _director.body_of(id) == null:
			if not indoors and _flat(_director.rule_position(id), _eye.global_position) < VillageDirector.BODY_M:      # beyond: none
				out.append("%s no body %s>%s %.2f" % [id, slot.from_place, slot.to_place, slot.progress])
		elif _gap(id) > NEAR_M:
			out.append("%s %.1f m off, %s>%s %.2f door %s" % [id, _gap(id), slot.from_place, slot.to_place, slot.progress, _director.at_door(id)])
	return out


func test_a_whole_day_everybody_where_the_rule_says() -> void:
	_make_village(5.0)
	var far: Camera3D = Camera3D.new()                 # looks on from far off: with 66, some would else wait unseen for their body
	_eye.add_child(far)
	far.position = Vector3(0.0, 0.0, 400.0)
	far.make_current()
	await _settle()
	Engine.time_scale = FAST
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var samples: Array[float] = []                 # 20 moments, in seconds after 05:00
	for i: int in range(20):
		samples.append(rng.randf_range(20.0, 1180.0))
	samples.sort()
	var tick_s: float = FAST / 60.0
	var off_s: Dictionary[StringName, float] = {}
	var stuck: Array[String] = []
	var checked: int = 0
	var bodies_checked: int = 0
	var most_bodies: int = 0
	var most_full: int = 0
	var usec: int = 0
	var ticks: int = 0
	var elapsed: float = 0.0
	var next: int = 0
	_director.max_usec = 0
	while elapsed < 1195.0:
		await _tree.physics_frame
		elapsed = fposmod(ClockRules.seconds_of_hour(Clock.now_hours(), Clock.tuning), Clock.tuning.cycle_real_s) if ticks > 10 else elapsed + tick_s
		ticks += 1
		usec += _director.last_usec
		var bodies: int = 0
		var full: int = 0
		for id: StringName in _director.people():
			full += 1 if _director.body_of(id) != null and not _director.is_light(id) and ticks > 60 else 0     # (new ones are full a second)
			if _director.body_of(id) == null:
				off_s[id] = 0.0
				continue
			bodies += 1
			off_s[id] = off_s.get(id, 0.0) + tick_s if _gap(id) > STUCK_M else 0.0
			if off_s[id] > STUCK_S and stuck.size() < 12:
				stuck.append("%s at %.2f h: %.1f m off" % [id, Clock.now_hours(), _gap(id)])
				off_s[id] = 0.0
		most_bodies = maxi(most_bodies, bodies)
		most_full = maxi(most_full, full)
		if next < samples.size() and elapsed >= samples[next]:
			next += 1
			checked += 1
			bodies_checked += bodies
			var wrong: Array[String] = _wrong()
			assert_true(wrong.is_empty(), "at %.2f h: %s" % [Clock.now_hours(), str(wrong)])
	Engine.time_scale = 1.0
	print("[VILLAGE] day: samples=%d bodies_checked=%d most_bodies=%d most_full=%d director_usec avg=%d max=%d" % [checked, bodies_checked, most_bodies, most_full,
			usec / maxi(ticks, 1), _director.max_usec])
	assert_eq(checked, 20)
	assert_true(stuck.is_empty(), "stuck: %s" % str(stuck))
	assert_true(most_bodies <= VillageDirector.ALL_BODIES, "%d bodies" % most_bodies)
	assert_true(most_full <= VillageDirector.BODY_LIMIT, "%d full" % most_full)


## The doors of the places this person is going from and to: the straight stand-in ways may cross other houses, baked routes do not.
func _own_doors(id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	var slot: PlaceSlot = _director.slot_of(id)
	for place_id: StringName in [slot.from_place, slot.to_place]:
		if _places[place_id].indoors and _places[place_id].door_id != &"":
			out.append(_places[place_id].door_id)
	return out


## Nobody passes a door that is not open, and nobody is taken away behind one that is not shut.
func _watch_doors(seconds: float) -> Dictionary:
	var last: Dictionary[StringName, Vector3] = {}
	var had: Dictionary[StringName, bool] = {}
	var through: int = 0
	var bad: Array[String] = []
	var gone_behind: int = 0
	for t: int in range(int(seconds * 60.0 / FAST)):
		await _tree.physics_frame
		for id: StringName in _director.people():
			var body: CombatActor = _director.body_of(id)
			if body == null:
				if had.get(id, false):
					var slot: PlaceSlot = _director.slot_of(id)
					var place: PlaceDef = _places[slot.to_place]
					if place.door_id != &"" and place.indoors:    # (out of the village there is no door)
						var door: Door = _doors[place.door_id]
						gone_behind += 1
						var others: bool = false
						for o: StringName in _director.people():
							var os: PlaceSlot = _director.slot_of(o)          # a household shares its door: in or out
							others = others or (o != id and _director.at_door(o) and (os.to_place == place.id or os.from_place == place.id))
						if not others and (door.is_open() or not door.is_settled()):
							bad.append("%s gone with %s open at %.2f" % [id, place.door_id, Clock.now_hours()])
				had[id] = false
				continue
			if had.get(id, false):
				for door_id: StringName in _own_doors(id):
					var door: Door = _doors[door_id]
					var shut: Transform3D = Transform3D(Basis(Vector3.UP, door._base_yaw), door.global_position)
					var tip: Vector3 = shut * Vector3(1.02, 0.0, 0.0)
					if Geometry2D.segment_intersects_segment(Vector2(last[id].x, last[id].z), Vector2(body.global_position.x, body.global_position.z),
							Vector2(door.global_position.x, door.global_position.z), Vector2(tip.x, tip.z)) != null:
						through += 1
						if not door.is_open():
							bad.append("%s through shut %s at %.2f" % [id, door_id, Clock.now_hours()])
			had[id] = true
			last[id] = body.global_position
	return {"through": through, "bad": bad, "behind": gone_behind}


func test_at_vespers_they_go_in_and_in_the_morning_out_by_their_doors() -> void:
	_make_village(17.8)
	await _settle()
	Engine.time_scale = FAST
	var evening: Dictionary = await _watch_doors(220.0)
	var bad: Array = evening["bad"]
	assert_true(bad.is_empty(), str(bad.slice(0, 8)))
	var through: int = evening["through"]
	var behind: int = evening["behind"]
	print("[VILLAGE] vespers: crossings=%d taken_in=%d" % [through, behind])
	assert_true(behind >= 10, "went in: %d" % behind)
	for id: StringName in _director.people():
		var slot: PlaceSlot = _director.slot_of(id)
		if slot.from_place == slot.to_place and _places[slot.to_place].indoors and _places[slot.to_place].door_id != &"" \
				and not _director.at_door(id):
			assert_true(_director.is_indoors(id), "%s is in (%s)" % [id, slot.to_place])
			var others: bool = false
			for o: StringName in _director.people():
				others = others or (_director.at_door(o) and _director.slot_of(o).to_place == slot.to_place)
			if not others:
				assert_eq(_doors[_places[slot.to_place].door_id].state(), Enums.DoorState.LOCKED, "%s's door is locked again" % id)
	Engine.time_scale = 1.0
	Clock.set_hour(4.4)
	await _frames(60)
	Engine.time_scale = FAST
	var morning: Dictionary = await _watch_doors(120.0)
	var bad_morning: Array = morning["bad"]
	assert_true(bad_morning.is_empty(), str(bad_morning.slice(0, 8)))
	var out_through: int = morning["through"]
	print("[VILLAGE] morning: crossings=%d" % out_through)
	assert_true(out_through >= 8, "came out: %d" % out_through)


func test_the_dead_never_come_back_and_their_work_stays_undone() -> void:
	Game.kill_npc(&"amb_01", &"player", 0)
	_make_village(10.0)
	await _settle()
	assert_false(_director.people().has(&"amb_01"))
	assert_null(_director.body_of(&"amb_01"))
	assert_null(_director.slot_of(&"amb_01"))
	var victim: CombatActor = _director.body_of(&"npc_blacksmith")
	assert_not_null(victim)
	assert_eq(victim.actor_id, &"npc_blacksmith")
	victim.die(null)
	await _frames(5)
	assert_false(_director.people().has(&"npc_blacksmith"))
	assert_false(Game.npc(&"npc_blacksmith").alive)
	for h: float in [13.0, 20.0, 6.0, 9.0]:
		Clock.set_hour(h)
		await _frames(30)
		assert_eq(_director.body_of(&"npc_blacksmith"), victim, "the body lies where it fell")
		assert_true(victim.is_dead())
		assert_null(_director.body_of(&"amb_01"))
	_free_village()
	await _frames(3)
	_make_village(10.0)
	await _settle()
	assert_null(_director.body_of(&"npc_blacksmith"), "a rebuilt valley does not bring them back")
	assert_null(_director.body_of(&"amb_01"))
	for n: Node in _tree.get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		assert_false(a.actor_id == &"amb_01" or a.actor_id == &"npc_blacksmith")
		assert_false(a.is_in_group(GroupNames.HOSTILE))
		if a.actor_def.combat_profile == &"en_villager":
			assert_null(a.weapon_node, "%s bears no pitchfork" % a.actor_id)


func test_the_valley_frees_and_rebuilds_without_leaks() -> void:
	_make_village(10.0)
	await _settle()
	_free_village()
	await _frames(5)
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var heard: int = Bus.noise_made.get_connections().size()
	var deaths: int = Bus.actor_died.get_connections().size()
	for i: int in range(2):
		_make_village(10.0)
		await _settle()
		assert_eq(_tree.get_nodes_in_group(&"combat_actor").size(), _bodies())
		assert_true(_bodies() > 10, "%d" % _bodies())
		_free_village()
		await _frames(5)
		assert_null(VillageDirector.current())
	assert_eq(_tree.get_nodes_in_group(&"combat_actor").size(), 0)
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans)
	assert_eq(Bus.noise_made.get_connections().size(), heard)
	assert_eq(Bus.actor_died.get_connections().size(), deaths)


func _bodies() -> int:
	var n: int = 0
	for id: StringName in _director.people():
		n += 1 if _director.body_of(id) != null else 0
	return n


func test_a_set_clock_moves_nobody_in_view() -> void:
	_make_village(10.0)
	await _settle()
	var before: Dictionary[StringName, Vector3] = {}
	for id: StringName in _director.people():
		if _director.body_of(id) != null:
			before[id] = _director.body_of(id).global_position
	Clock.set_hour(15.0)
	await _frames(20)
	for id: StringName in before:
		var body: CombatActor = _director.body_of(id)
		var off_m: float = _flat(before[id], _eye.global_position)
		if body != null and off_m > VillageDirector.NEVER_UNSEEN_M and off_m < VillageDirector.FOG_M:
			assert_true(_flat(body.global_position, before[id]) < 1.5, "%s walks, it does not jump" % id)
	var camera: Camera3D = Camera3D.new()                 # looking at the sky: now nothing is seen
	_eye.add_child(camera)
	camera.position = Vector3(0.0, 0.0, 400.0)           # ...from far off: those next to the eye would have to walk
	camera.rotation.x = PI * 0.5
	camera.make_current()
	Clock.set_hour(19.0)
	await _settle()
	var wrong: Array[String] = _wrong()
	assert_true(wrong.is_empty(), str(wrong))


## Where one looks counts for nothing with a wall in between: who stood in the inn at noon was left in there at night.
func test_a_set_clock_moves_who_stands_behind_a_wall() -> void:
	_make_village(10.0)
	var camera: Camera3D = Camera3D.new()
	_eye.add_child(camera)
	camera.position = Vector3(0.0, 0.0, 30.0)            # looks north, over the village
	camera.make_current()
	await _settle()
	var wall: StaticBody3D = StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(60.0, 20.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	_stage.add_child(wall)
	wall.global_position = camera.global_position + Vector3(0.0, 0.0, -1.0)
	await _frames(3)
	var looked_at: int = 0
	for id: StringName in _director.people():
		var body: CombatActor = _director.body_of(id)
		looked_at += 1 if body != null and not _director.unseen(body.global_position) and body.global_position.z < wall.global_position.z else 0
	assert_true(looked_at > 5, "%d where the camera looks" % looked_at)
	Clock.set_hour(15.0)
	await _frames(20)
	var left: Array[String] = []
	for id: StringName in _director.people():
		var body: CombatActor = _director.body_of(id)
		if body != null and body.global_position.z < wall.global_position.z - VillageDirector.NEVER_UNSEEN_M \
				and _director.rule_position(id).z < wall.global_position.z - VillageDirector.NEVER_UNSEEN_M and _gap(id) > NEAR_M:
			left.append("%s %.1f m off" % [id, _gap(id)])
	assert_true(left.is_empty(), str(left))


## Who had to stay because somebody looked is put where they belong as soon as nobody does.
func test_after_a_set_clock_they_go_once_nobody_looks() -> void:
	_make_village(10.0)
	var camera: Camera3D = Camera3D.new()
	_eye.add_child(camera)
	camera.position = Vector3(0.0, 0.0, 30.0)
	camera.make_current()
	await _settle()
	Clock.set_hour(15.0)
	await _frames(5)
	assert_true(_far_off(camera).size() > 3, "in view they walk: %d" % _far_off(camera).size())
	camera.rotation.y = PI
	await _frames(VillageDirector.LATE_EVERY + 5)
	assert_true(_far_off(camera).is_empty(), str(_far_off(camera)))


## In front of the camera (it looked north), and not where the hour puts them.
func _far_off(camera: Camera3D) -> Array[String]:
	var out: Array[String] = []
	var edge_z: float = camera.global_position.z - VillageDirector.NEVER_UNSEEN_M
	for id: StringName in _director.people():
		var body: CombatActor = _director.body_of(id)
		if body != null and body.global_position.z < edge_z and _director.rule_position(id).z < edge_z and _gap(id) > NEAR_M:
			out.append("%s %.1f m off" % [id, _gap(id)])
	return out


func test_the_mourners_of_a_burial_are_not_also_about_the_village() -> void:
	Game.kill_npc(&"en_villager#700", &"player", 0)     # BurialRules books only these ids so far
	Game.state.time.day += 1
	_make_village(8.0)
	var church: Node3D = Node3D.new()
	_stage.add_child(church)
	church.position = Vector3(0.0, 0.0, -38.0)
	var burial: BurialDirector = BurialDirector.new()
	burial.ground_from_field = false
	church.add_child(burial)
	burial.refresh(false)
	await _settle()
	assert_true(burial.active)
	var about: int = 0
	var away: int = 0
	for id: StringName in _director.people():
		var villager: bool = String(id).begins_with("amb_") and Content.actor(id).combat_profile == &"en_villager" \
				and not ChildRules.is_child(Content.actor(id))              # children are no mourners
		if villager:
			about += 1 if _director.body_of(id) != null else 0
			away += 1 if _director.is_indoors(id) else 0
	assert_true(about <= 47 - burial.mourners.size(), "%d about, %d mourn" % [about, burial.mourners.size()])
	assert_true(away >= burial.mourners.size(), "%d away" % away)
	BurialRules.forced = -1


func test_a_shut_door_on_the_way_is_opened_and_shut_behind() -> void:
	_make_village(10.6)                              # half the village is walking
	await _settle()
	var walker: StringName = &""
	for id: StringName in _director.people():
		var slot: PlaceSlot = _director.slot_of(id)
		if slot.from_place != slot.to_place and _director.body_of(id) != null and slot.progress < 0.4 and _director.body_of(id).velocity.length() > 0.8 \
				and _flat(_director.body_of(id).global_position, _places[slot.to_place].outside) > 12.0:   # (the door goes 3 m ahead)
			walker = id
			break
	assert_ne(walker, &"")
	var body: CombatActor = _director.body_of(walker)
	var dir: Vector3 = Vector3(body.velocity.x, 0.0, body.velocity.z).normalized()
	var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
	var door: Door = (load(VillageFixture.DOOR_SCENE) as PackedScene).instantiate() as Door
	door.door_id = &"door_test_way"
	door.position = body.global_position + dir * 3.0 - side * 0.51
	door.rotation.y = atan2(-side.z, side.x)
	_stage.add_child(door)
	_director._doors_sought = false
	var opened: bool = false
	var crossed_shut: bool = false
	var last: Vector3 = body.global_position
	var tip: Vector3 = door.global_position + side * 1.02
	for i: int in range(360):
		await _tree.physics_frame
		opened = opened or door.is_open()
		if Geometry2D.segment_intersects_segment(Vector2(last.x, last.z), Vector2(body.global_position.x, body.global_position.z),
				Vector2(tip.x, tip.z), Vector2(door.position.x, door.position.z)) != null:
			crossed_shut = crossed_shut or not door.is_open()
		last = body.global_position
	assert_true(opened, "%s opened it" % walker)
	assert_false(crossed_shut, "never through the shut leaf")
	assert_true((body.global_position - door.position).dot(dir) > 0.5, "%s went on" % walker)
	assert_false(door.is_open(), "shut behind")


func test_a_villager_struck_runs_and_the_seam_holds_the_body() -> void:
	_make_village(10.0)
	await _settle()
	var body: CombatActor = _director.body_of(&"amb_02")
	var brain: VillagerBrain = body.brain as VillagerBrain
	assert_not_null(brain)
	brain.routine_paused = true
	var at: Vector3 = body.global_position
	await _frames(120)
	assert_true(_flat(body.global_position, at) < 0.6, "stands while paused")
	brain.resume_routine()
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	var result: HitResult = HitResult.new()
	result.damage_dealt = 3.0
	body.apply_hit(info, result)
	await _frames(5)
	assert_true(brain.provoked)
	assert_true(brain.state == Brain.S.FLEE or brain.state == Brain.S.COWER or brain.state == Brain.S.DISABLED, brain.state_name())


## plc_66: whatever the valley's seed, everybody sleeps under their own roof (the household lines of people.json, tied to the schedules by
## test_village_days) and the days of the youngest grown of a house stay among them.
func test_families_live_together_in_every_seed() -> void:
	var defs: Array[ActorDef] = []
	for res: Resource in Content.all_of(ActorDef):
		var def: ActorDef = res as ActorDef
		if (String(def.id).begins_with("amb_") or String(def.id).begins_with("npc_")) and def.schedule_id != &"" \
				and def.age_group == Enums.AgeGroup.ADULT:
			defs.append(def)
	var director: VillageDirector = VillageDirector.new()
	var shuffled: int = 0
	var younger: int = 0
	for world_seed: int in range(1, 41):
		var days: Dictionary[StringName, StringName] = director._days_of(defs, world_seed)
		var taken: Dictionary[StringName, bool] = {}
		for def: ActorDef in defs:
			var own: ScheduleDef = Content.schedule(def.schedule_id)
			var got: ScheduleDef = Content.schedule(days[def.id])
			assert_false(taken.has(days[def.id]), "%s: a day given twice" % days[def.id])
			taken[days[def.id]] = true
			assert_eq(ScheduleRules.home_place(got), ScheduleRules.home_place(own), "%s in seed %d" % [def.id, world_seed])
			assert_eq(director._younger_day(got), director._younger_day(own), "%s in seed %d" % [def.id, world_seed])
			shuffled += 1 if days[def.id] != def.schedule_id else 0
			younger += 1 if world_seed == 1 and director._younger_day(got) else 0
	assert_true(shuffled > 100, "days are still shared out anew: %d" % shuffled)
	assert_eq(younger, 8)
	director.free()


## A valley saved when there were 24 people: their dead stay dead, the others of the 66 are simply there.
func test_a_save_from_the_village_of_24() -> void:
	for id: StringName in [&"amb_01", &"amb_16", &"npc_blacksmith"]:
		Game.kill_npc(id, &"player", 0)
	var saved: String = Game.state.to_json()
	Game.new_game(5)
	Game.state = GameState.from_json(saved)
	_make_village(10.0)
	await _settle()
	var alive: Array[StringName] = _director.people()
	assert_eq(alive.size(), 63 + 15, "the grown, and the children who walk")
	for id: StringName in [&"amb_01", &"amb_16", &"npc_blacksmith"]:
		assert_false(alive.has(id), String(id))
		assert_null(_director.body_of(id), String(id))
	for id: StringName in [&"amb_55", &"npc_sacristan", &"npc_madman"]:
		assert_true(alive.has(id), String(id))


## A camera far off that looks at the sky: nothing is seen.
func _look_away() -> Camera3D:
	var camera: Camera3D = Camera3D.new()
	_eye.add_child(camera)
	camera.position = Vector3(0.0, 0.0, 400.0)
	camera.rotation.x = PI * 0.5
	camera.make_current()
	return camera


## A door opened in passing, and the clock set so that the body is taken away: it does not stay open.
func test_a_door_opened_in_passing_is_shut_when_the_body_goes() -> void:
	_make_village(10.6)
	await _settle()
	var walker: StringName = &""
	for id: StringName in _director.people():
		var slot: PlaceSlot = _director.slot_of(id)
		if slot.from_place != slot.to_place and _director.body_of(id) != null and slot.progress < 0.4 and _director.body_of(id).velocity.length() > 0.8 \
				and _flat(_director.body_of(id).global_position, _places[slot.to_place].outside) > 12.0:
			walker = id
			break
	assert_ne(walker, &"")
	var body: CombatActor = _director.body_of(walker)
	var dir: Vector3 = Vector3(body.velocity.x, 0.0, body.velocity.z).normalized()
	var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
	var door: Door = (load(VillageFixture.DOOR_SCENE) as PackedScene).instantiate() as Door
	door.door_id = &"door_test_way"
	door.position = body.global_position + dir * 3.0 - side * 0.51
	door.rotation.y = atan2(-side.z, side.x)
	_stage.add_child(door)
	_director._doors_sought = false
	for i: int in range(360):
		await _tree.physics_frame
		if door.is_open() and _director._by_id[walker].gate == door.door_id:
			break
	assert_true(door.is_open(), "opened in passing")
	_look_away()
	Clock.set_hour(2.0)
	await _frames(30)
	assert_null(_director.body_of(walker), "%s went in" % walker)
	assert_false(door.is_open(), "the door is shut")


## The edge of the village (`away`: indoors with no door): nobody appears or vanishes there while it can be seen.
func test_nobody_comes_or_goes_in_view_at_the_edge() -> void:
	_make_village(10.6)
	await _settle()
	var walker: StringName = &""
	for t: int in range(3600):                       # somebody on the way into a house, nearly there
		for id: StringName in _director.people():
			var slot: PlaceSlot = _director.slot_of(id)
			if slot.from_place != slot.to_place and _director.body_of(id) != null and _places[slot.to_place].indoors and slot.progress > 0.5 \
					and slot.progress < 0.8:
				walker = id
				break
		if walker != &"":
			break
		await _tree.physics_frame
	assert_ne(walker, &"")
	var p: VillageDirector.Person = _director._by_id[walker]
	var edge: PlaceDef = _director._places[p.slot.to_place].duplicate() as PlaceDef
	edge.door_id = &""
	_director._places[edge.id] = edge
	for i: int in range(3600):
		await _tree.physics_frame
		assert_not_null(_director.body_of(walker), "%s does not vanish in view" % walker)
		if _director.body_of(walker) == null or p.slot.from_place == p.slot.to_place \
				and _flat(_director.body_of(walker).global_position, edge.outside) < 1.0:
			break
	await _frames(60)
	assert_not_null(_director.body_of(walker), "stands at the edge")
	var camera: Camera3D = _look_away()
	await _frames(30)
	assert_null(_director.body_of(walker), "gone once nobody looks")
	camera.queue_free()
	await _frames(2)
	var slot: PlaceSlot = PlaceSlot.new()                 # ...and setting out from there
	slot.from_place = edge.id
	slot.to_place = p.home if p.home != edge.id else &"plc_well"
	slot.progress = 0.0
	p.slot = slot
	p.way = _director._way(slot.from_place, slot.to_place)
	p.way_m = _director._length(p.way)
	_director._trim(p)
	_director._making = null
	_director._maybe_make(p)
	assert_null(p.body, "not made in view")
	_look_away()
	_director._maybe_make(p)
	assert_not_null(p.body, "made unseen")


## Called out on the road (P3-140) they run elsewhere; let go, they go on from where they are and do not walk back to where
## they were called from.
func test_let_go_far_along_their_way_nobody_walks_back() -> void:
	_make_village(5.0)
	var far: Camera3D = Camera3D.new()                 # looks on from far off: bodies are made unseen
	_eye.add_child(far)
	far.position = Vector3(0.0, 0.0, 400.0)
	far.make_current()
	await _settle()
	var watch_ids: Array[StringName] = []
	for id: StringName in _director.people():
		if String(Content.actor(id).combat_profile) == "en_watchman":
			watch_ids.append(id)
	var captain: StringName = &""
	for id: StringName in watch_ids:
		if String(id).begins_with("npc_"):
			captain = id
	assert_true(captain != &"", "the captain: %s" % str(watch_ids))
	# the captain, and another of the people, each on a long walk of their day
	for wanted: bool in [true, false]:
		var found: StringName = &""
		var hour: float = 0.0
		while hour < 24.0 and found == &"":
			Clock.set_hour(hour)
			await _frames(8)
			for id: StringName in _director.people():
				var p: VillageDirector.Person = _director._person(id)
				if found == &"" and (id == captain) == wanted and p.slot.from_place != p.slot.to_place and p.slot.progress < 0.1 \
						and p.in_m - p.out_m > 45.0:
					found = id
			hour += 0.05
		assert_true(found != &"", "somebody on the road (captain %s)" % wanted)
		if found != &"":
			await _called_and_let_go(found)


func _called_and_let_go(id: StringName) -> void:
	var p: VillageDirector.Person = _director._person(id)
	_director.turn_out(id)
	await _settle()
	assert_not_null(_director.body_of(id), "%s has a body" % id)
	p.brain.routine_paused = true                  # as the muster's mood does: the body is its own, not the way's
	await _frames(10)
	var stale: float = p.walked_m
	Engine.time_scale = FAST
	for t: int in range(60 * 60):
		await _tree.physics_frame
		if p.slot.from_place != p.slot.to_place and p.slot.progress * p.way_m > stale + 40.0:
			break
	Engine.time_scale = 1.0
	var there: float = stale + 30.0
	p.body.global_position = ScheduleRules.point_along(p.way, there) + Vector3.UP * 0.05      # where the alarm took them
	_director.let_go(id)
	p.brain.resume_routine()
	assert_true(p.walked_m > there - 1.5, "%s goes on from %.0f m, not %.0f" % [id, there, p.walked_m])
	var least: float = INF
	for t: int in range(60 * 8):
		await _tree.physics_frame
		if _director.body_of(id) == null:
			break                                  # arrived and gone in by their door
		least = minf(least, _flat(p.body.global_position, ScheduleRules.point_along(p.way, stale)))
	assert_true(least > 20.0, "%s walks back to within %.1f m of where they were called" % [id, least])
