class_name TestVillageInfants
extends TestCase
## The infants (studio/village/plan-children.md): the mother, the arms and the cradle, the doorstep, and that nothing touches them.
## The animator's scenes are stood in for by small ones made here.

const SPOT: Vector2 = Vector2(5.0, 9.0)
const AWAY: Vector3 = Vector3(600.0, 0.0, 9.0)
const INFANTS: Array[StringName] = [&"amb_60", &"amb_62", &"amb_71"]
const HOUSES: Array[String] = ["house_3", "house_5", "square_row_3"]

var _tree: SceneTree
var _slice: VillageSlice
var _cam: Camera3D
var _tuning: VillageTuning = load(VillageTuning.PATH) as VillageTuning


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	VillageInfants.arms_override = _stand_in("ArmsStandIn", false)
	VillageInfants.cradle_override = _stand_in("CradleStandIn", true)
	Game.new_game(1)


func after_each() -> void:
	Engine.time_scale = 1.0
	if _slice != null:
		_slice.queue_free()
		_slice = null
	await _ticks(5)
	VillageInfants.arms_override = null
	VillageInfants.cradle_override = null
	Settings.children_can_be_harmed = false
	Game.new_game(1)


func _stand_in(title: String, marked: bool) -> PackedScene:
	var root: Node3D = Node3D.new()
	root.name = title
	if marked:
		var lying: MeshInstance3D = MeshInstance3D.new()
		lying.name = VillageInfants.CRADLE_INFANT
		lying.mesh = BoxMesh.new()
		root.add_child(lying)
		lying.owner = root
	var solid: StaticBody3D = StaticBody3D.new()
	root.add_child(solid)
	solid.owner = root
	var scene: PackedScene = PackedScene.new()
	scene.pack(root)
	root.free()
	return scene


func _ticks(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _director() -> VillageDirector:
	var d: VillageDirector = VillageDirector.new()
	_tree.root.add_child(d)
	return d


func _village(hour: float) -> VillageDirector:
	_slice = VillageSlice.build(_tree.root, hour, SPOT)
	await _slice.settle()
	_cam = Camera3D.new()
	_slice.add_child(_cam)
	_cam.global_position = AWAY
	_cam.make_current()
	await _ticks(200)
	return _slice.director


## The hour at which this mother first sets out for her door.
func _spell_hour(d: VillageDirector, mother: VillageInfants.Mother, after: float) -> float:
	var best: float = INF
	for leg: ScheduleRules.Leg in mother.day:
		if leg.to_place == mother.door:
			var hour: float = fposmod(leg.depart_s / Clock.tuning.cycle_real_s * 24.0 + 5.0, 24.0)
			if hour > after and hour < best:
				best = hour
	assert_true(best < INF, "%s has a spell after %.1f" % [mother.id, after])
	return best


func test_the_mother_is_a_grown_woman_of_the_house_in_every_valley() -> void:
	for world_seed: int in range(1, 9):
		Game.new_game(world_seed)
		var d: VillageDirector = _director()
		var seen: PackedStringArray = []
		for i: int in range(INFANTS.size()):
			var id: StringName = d.nursing.mother_of(INFANTS[i])
			var p: VillageDirector.Person = d._person(id)
			assert_not_null(p, "seed %d %s has a mother" % [world_seed, INFANTS[i]])
			if p == null:
				continue
			assert_eq(d.parent_of(INFANTS[i]), id)
			assert_eq(VillageChildren.house_of(p.home), HOUSES[i])
			assert_eq(d.looks.sex_of(id), "f")
			assert_false(p.child or p.watch or p.old, String(id))
			assert_false(CedeRules.lust_target_allowed(Content.actor(id)), "%s is nobody's Lust" % id)
			var spells: int = 0
			for leg: ScheduleRules.Leg in d.nursing.mothers[id].day:
				spells += 1 if leg.to_place == d.nursing.mothers[id].door else 0
			assert_true(spells >= 1, "seed %d %s: %d times at her door" % [world_seed, id, spells])
			seen.append("%s %s spells %d" % [HOUSES[i], id, spells])
		if world_seed <= 3:
			print("[INFANTS] seed %d: %s" % [world_seed, ", ".join(seen)])
		d.free()


func test_a_mother_who_dies_leaves_it_in_the_cradle_in_the_next_ones_care() -> void:
	var d: VillageDirector = _director()
	for infant: StringName in INFANTS:
		var mother: StringName = d.nursing.mother_of(infant)
		Game.kill_npc(mother, &"", 0)
		d._on_actor_died(mother, &"", 0)
		var now: StringName = d.parent_of(infant)
		assert_ne(now, mother)
		assert_ne(now, &"", "%s is taken in" % infant)
		assert_false(d._person(now).child)
		assert_false(d.carries(now), "from then on in the cradle")
		assert_false(d.nursing.mothers.has(now))
		assert_false(d.nursing.is_held(infant))
	assert_eq(d.infants().size(), 3, "no infant dies")
	# after a load the same mother is named, dead as she is, and nothing was written for the infants
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Game.state.to_dict()))
	assert_false(JSON.stringify(saved).contains("infant"))
	var mothers: Array[StringName] = []
	for infant: StringName in INFANTS:
		mothers.append(d.nursing.mother_of(infant))
	d.free()
	Game.new_game(5)
	Game.state = GameState.from_dict(saved)
	d = _director()
	for i: int in range(INFANTS.size()):
		assert_eq(d.nursing.mother_of(INFANTS[i]), mothers[i])
		assert_ne(d.parent_of(INFANTS[i]), mothers[i])
	d.free()


func test_an_old_save_loads() -> void:
	var golden: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/golden/saves/village_24_people.json"))
	Game.state = GameState.from_dict(golden)
	var d: VillageDirector = _director()
	assert_eq(d.infants().size(), 3)
	for infant: StringName in INFANTS:
		assert_eq(d.parent_of(infant), d.nursing.mother_of(infant))
		assert_false(d.nursing.is_held(infant))
	d.free()


func test_a_carrying_parent_starts_no_fight_and_comes_no_closer() -> void:
	const R = VillageRules.Reaction
	for r: int in R.values():
		var out: int = VillageRules.for_carrying(r)
		assert_false(out in [R.FIGHT, R.MUSTER, R.CALL_WATCH, R.ORDER, R.STARE, R.FOLLOW], "%d gives %d" % [r, out])


func test_the_cradles_stand_in_the_three_homes_off_the_ways_and_beds() -> void:
	var d: VillageDirector = await _village(10.0)
	var space: PhysicsDirectSpaceState3D = d.get_world_3d().direct_space_state
	for infant: StringName in INFANTS:
		var cradle: Node3D = d.nursing.cradle_of(infant)
		assert_not_null(cradle, "%s has a cradle" % infant)
		if cradle == null:
			continue
		var home: PlaceDef = d.infant_home(infant)
		var door: Door = d.door_of(home.door_id)
		var house: Node3D = door.get_parent() as Node3D
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(0.5, 0.45, 0.8)
		var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		query.shape = box
		query.collision_mask = Layers.WORLD | Layers.DOOR
		query.transform = Transform3D(cradle.global_basis, cradle.global_position + Vector3.UP * 0.3)
		var hits: Array[Dictionary] = space.intersect_shape(query, 4)
		var in_what: Array[String] = []
		for h: Dictionary in hits:
			var node: Node = h["collider"]
			in_what.append(str(node.get_path()))
		assert_true(in_what.is_empty(), "%s: in %s" % [infant, str(in_what)])
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(cradle.global_position + Vector3.UP * 0.5,
				cradle.global_position + Vector3.DOWN * 0.5, Layers.WORLD)
		var floor_hit: Dictionary = space.intersect_ray(ray)
		assert_false(floor_hit.is_empty(), "%s: a floor under it" % infant)
		if not floor_hit.is_empty():
			var under: Vector3 = floor_hit["position"]
			assert_almost(under.y, cradle.global_position.y, 0.08)
		var volume: InsideVolume = house.find_children("InsideVolume*", "", false, false)[0] as InsideVolume
		assert_true(volume.depth(cradle.global_position + Vector3.UP * 0.3) > 0.35, "%s: inside the walls" % infant)
		var in_house: Vector3 = house.to_local(cradle.global_position)
		var door_at: Vector3 = house.to_local(door.global_position)
		assert_true(Vector2(in_house.x - door_at.x, in_house.z - door_at.z).length() > 2.5, "%s: off the way in" % infant)
		for n: Node in cradle.find_children("*", "CollisionObject3D", true, false):
			assert_eq((n as CollisionObject3D).collision_layer, 0, "nothing finds it")


## One thing tick by tick: the infant is in the cradle or in the arms, and only one of the two is ever drawn.
func _check_one_place(d: VillageDirector, bad: Array[String]) -> void:
	for infant: StringName in INFANTS:
		var mother: VillageInfants.Mother = d.nursing.mothers[d.nursing.mother_of(infant)]
		var cradle: Node3D = d.nursing.cradle_of(infant)
		var lying: bool = (cradle.find_child(VillageInfants.CRADLE_INFANT, true, false) as Node3D).visible
		if lying == mother.held:
			bad.append("%s held %s, in the cradle %s" % [infant, mother.held, lying])
		if is_instance_valid(mother.arms) and (not mother.held or mother.arms.get_parent() != d.body_of(mother.id)):
			bad.append("%s: arms where they should not be" % infant)
	if _slice.find_children("ArmsStandIn*", "", true, false).size() > 3:
		bad.append("more arms than infants")


func test_she_takes_it_to_her_door_and_back_and_it_is_never_in_two_places() -> void:
	var d: VillageDirector = await _village(10.0)
	var mother: VillageInfants.Mother = d.nursing.mothers[d.nursing.mother_of(&"amb_60")]
	Clock.set_hour(_spell_hour(d, mother, 11.0) - 0.4)
	await _ticks(30)
	assert_false(mother.held, "not yet")
	Engine.time_scale = 3.0
	var was: bool = false
	var bad: Array[String] = []
	var out_with_it: int = 0
	var at_door: bool = false
	var home: PlaceDef = d.home_of(mother.id)
	var taken: bool = false
	var laid: bool = false
	for i: int in range(2400):
		await _tree.physics_frame
		_check_one_place(d, bad)
		var body: CombatActor = d.body_of(mother.id)
		if mother.held != was:
			taken = taken or mother.held
			laid = laid or not mother.held
			if body != null and d._flat(body.global_position, home.outside) > 3.0:
				bad.append("switched %.1f m from home" % d._flat(body.global_position, home.outside))
			was = mother.held
		if mother.held and body != null and d.is_out(mother.id):
			out_with_it += 1
			assert_true(body.infant_held and is_instance_valid(mother.arms), "it is in her arms")
			var slot: PlaceSlot = d.slot_of(mother.id)
			at_door = at_door or (slot.from_place == mother.door and slot.to_place == mother.door \
					and d._flat(body.global_position, d._places[mother.door].position) < 2.0)
		if laid:
			break
	Engine.time_scale = 1.0
	assert_true(bad.is_empty(), str(bad.slice(0, 8)))
	assert_true(taken and laid and out_with_it > 100 and at_door, "taken %s, laid %s, %d ticks out, at the door %s" % [taken, laid, out_with_it, at_door])


## Out with it at her door, in the hands of `_at_the_door`.
func _at_the_door(d: VillageDirector) -> VillageInfants.Mother:
	var mother: VillageInfants.Mother = d.nursing.mothers[d.nursing.mother_of(&"amb_60")]
	Clock.set_hour(_spell_hour(d, mother, 11.0) - 0.4)
	Engine.time_scale = 3.0
	for i: int in range(900):
		await _tree.physics_frame
		if mother.held and d.is_out(mother.id) and d.slot_of(mother.id).from_place == mother.door:
			break
	Engine.time_scale = 1.0
	assert_true(mother.held and d.is_out(mother.id), "%s is at her door with it" % mother.id)
	return mother


func test_nothing_hurts_it_or_who_holds_it() -> void:
	var d: VillageDirector = await _village(10.0)
	var mother: VillageInfants.Mother = await _at_the_door(d)
	var body: CombatActor = d.body_of(mother.id)
	if body == null:
		return
	for setting: bool in [false, true]:
		Settings.children_can_be_harmed = setting
		assert_true(body.is_protected())
		assert_false(body.zones.is_empty())
		for zone: HitZone in body.zones:
			assert_null(zone.receiver(), "a blade passes")
		var health: float = body.health
		var info: HitInfo = HitInfo.new()
		info.attacker_id = &"player"
		body.apply_hit(info, HitResult.new())
		body.die(info)
		assert_eq(body.health, health)
		assert_true(body.is_alive())
		assert_false(d.body_of(mother.id) == null)
		# the infant itself is nobody: no actor, and protected by its own record in either position
		assert_null(d.body_of(&"amb_60"))
		Game.kill_npc(&"amb_60", &"player", 0)
		assert_true(Game.npc(&"amb_60").alive)
	for n: Node in mother.arms.find_children("*", "CollisionObject3D", true, false):
		assert_eq((n as CollisionObject3D).collision_layer, 0)


func test_a_drawn_weapon_or_a_fright_sends_it_home_in_her_arms() -> void:
	var d: VillageDirector = await _village(10.0)
	var mother: VillageInfants.Mother = await _at_the_door(d)
	var home: PlaceDef = d.home_of(mother.id)
	_slice.put_player(Vector2(home.outside.x + 6.0, home.outside.z), 0.0)
	_slice.player.combat.set_loadout([Content.get_def(&"wpn_sword") as WeaponDef] as Array[WeaponDef])
	var bad: Array[String] = []
	var held_on_the_way: bool = false
	Engine.time_scale = 3.0
	for i: int in range(900):
		await _tree.physics_frame
		_check_one_place(d, bad)
		held_on_the_way = held_on_the_way or (mother.held and d.body_of(mother.id) != null and d.slot_of(mother.id).to_place == d._person(mother.id).home)
		if not mother.held:
			break
	assert_true(held_on_the_way, "she goes with it")
	assert_false(mother.held, "and lays it down at home")
	assert_true(bad.is_empty(), str(bad.slice(0, 8)))
	# armed and near, she takes it up no more
	for i: int in range(600):
		await _tree.physics_frame
		assert_false(mother.held, "not while the weapon is out")
		if mother.held:
			break
	Engine.time_scale = 1.0
	_slice.player.combat.set_loadout([] as Array[WeaponDef])


## How many things of the arms hang on her: the pose over the legs and the mount with the bundle (the folk women's sleeves besides).
func _hung(sk: Skeleton3D) -> Array[String]:
	var out: Array[String] = []
	for child: Node in sk.get_children():
		if child is InfantArmsPose or child.name.begins_with("Mount") or child.name.begins_with("Sleeves"):
			out.append(String(child.name))
	return out


func _poses(sk: Skeleton3D) -> int:
	return sk.find_children("*", "InfantArmsPose", false, false).size()


## The animator's own scene on her through what a day does to a body: light and full again, sitting, a fright, home and put down.
func test_the_real_arms_stay_one_layer_and_leave_nothing_behind() -> void:
	VillageInfants.arms_override = null
	VillageInfants.cradle_override = null
	var d: VillageDirector = await _village(10.0)
	var mother: VillageInfants.Mother = await _at_the_door(d)
	var body: CombatActor = d.body_of(mother.id)
	await _ticks(20)
	var sk: Skeleton3D = body.skeleton
	assert_true(mother.arms is InfantInArms)
	assert_eq(_poses(sk), 1, str(_hung(sk)))
	assert_true(_hung(sk).size() >= 2, str(_hung(sk)))
	assert_false((d.nursing.cradle_of(mother.infant).get_node("Infant") as Node3D).visible, "the cradle is empty")
	for clip: StringName in [&"act_sit", &"act_talk", &"walk"]:
		body.play(clip)
		await _ticks(30)
	var full_limit: int = d.full_limit
	d.full_limit = 0
	_slice.put_player(Vector2(body.global_position.x + 70.0, body.global_position.z), 0.0)
	var light: bool = false
	for i: int in range(600):
		await _tree.physics_frame
		light = d.is_light(mother.id)
		if light:
			break
	assert_true(light, "she goes light")
	await _ticks(60)
	assert_eq(_poses(sk), 1, "light: %s" % [_hung(sk)])
	d.full_limit = full_limit
	_slice.put_player(Vector2(body.global_position.x + 3.0, body.global_position.z), 0.0)
	await _ticks(60)
	assert_false(d.is_light(mother.id), "full again")
	assert_eq(_poses(sk), 1, str(_hung(sk)))
	d.nursing._put_down(mother, d._person(mother.id))
	await _ticks(3)
	assert_true(_hung(sk).is_empty(), "nothing left on her: %s" % [_hung(sk)])
	assert_true(body.find_children("*", "InfantInArms", false, false).is_empty())
	assert_false(body.is_protected())
	assert_true((d.nursing.cradle_of(mother.infant).get_node("Infant") as Node3D).visible, "it lies in the cradle")


## A blade cannot touch her, so a swing beside her is answered as beside a child: she cries out and takes it home.
func test_a_swing_beside_her_sends_her_crying_home() -> void:
	var d: VillageDirector = await _village(10.0)
	var mother: VillageInfants.Mother = await _at_the_door(d)
	var body: CombatActor = d.body_of(mother.id)
	var mood: VillageMood = (body.brain as VillagerBrain).mood as VillageMood
	var watch: VillageWatch = WitnessService.current().watch
	var ahead: Vector3 = body.global_position - body.global_basis.z * 1.8
	_slice.put_player(Vector2(ahead.x, ahead.z), atan2(ahead.x - body.global_position.x, ahead.z - body.global_position.z))
	await _ticks(10)
	var cries: int = watch.cries_made
	_slice.player.combat.begin_shove()
	for i: int in range(30):
		_slice.player.combat.step_shove(1.0 / 60.0)
		await _tree.physics_frame
	assert_true(mood.history.has(int(VillageRules.Reaction.FLEE)), str(mood.history))
	assert_true(watch.cries_made > cries, "she cries out")
	assert_eq(body.hits_taken, 0)
	assert_false(mother.calm and mother.held, "and goes home with it")


## Who has it keeps from whom others would stare at; when the suspicion has gone she goes on with her day, player still there.
func test_a_noise_does_not_hold_her_in_the_street_while_she_sees_the_player() -> void:
	var d: VillageDirector = await _village(10.0)
	var mother: VillageInfants.Mother = await _at_the_door(d)
	var body: CombatActor = d.body_of(mother.id)
	var mood: VillageMood = (body.brain as VillagerBrain).mood as VillageMood
	# farther than fear_keep_m she stands and watches, so she does not lose sight: the first way with a clear line that long
	var from: Vector3 = body.global_position
	var at: Vector3 = Vector3.INF
	for k: int in range(16):
		var there: Vector3 = from + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 16.0) * 13.0
		if WitnessService.current().clear_line(from + Vector3.UP * 1.5, there + Vector3.UP * 1.2):
			at = there
			break
	assert_true(at != Vector3.INF, "a clear way of 13 m from %s" % from)
	_slice.put_player(Vector2(at.x, at.z), atan2(at.x - from.x, at.z - from.z))
	await _ticks(10)
	body.rotation.y = atan2(from.x - at.x, from.z - at.z)     # turned their way, or she only listens and never sees them
	await _ticks(2)
	Bus.noise_made.emit(_slice.player.global_position, 30.0, &"player")
	await _ticks(20)
	assert_eq(mood.reaction, VillageRules.Reaction.AVOID, "she keeps from the noise: %s" % [mood.history])
	assert_true(body.perception.sees_target, "and sees the player, or losing them would end it anyway")
	# the suspicion is gone in some 4 s (60 ticks here): she goes on though the player is still there to be seen
	Engine.time_scale = 3.0
	for k: int in range(120):
		await _tree.physics_frame
		if mood.reaction == VillageRules.Reaction.NONE:
			break
	assert_eq(mood.reaction, VillageRules.Reaction.NONE, "and goes on, suspicion %.1f" % body.perception.suspicion)
	assert_true(body.perception.sees_target, "while she still sees the player")
	var begun: int = mood.history.size()
	var home: PlaceDef = d.home_of(mother.id)
	var near_ticks: int = 0
	for i: int in range(2400):
		await _tree.physics_frame
		near_ticks += 1 if d.body_of(mother.id) != null and body.global_position.distance_to(_slice.player.global_position) < 20.0 else 0
		if not mother.held:
			break
	Engine.time_scale = 1.0
	assert_true(near_ticks > 100, "the player stayed near: %d ticks" % near_ticks)
	assert_eq(mood.history.size(), begun, "no flicker: %s" % [mood.history])
	assert_false(mother.held, "she is home at %s and has laid it down" % home.id)


## The player's eye on the threshold of an open door, 6.2 m from the cradle and looking at it.
func _at_the_threshold(d: VillageDirector, infant: StringName) -> Door:
	var door: Door = d.door_of(d.infant_home(infant).door_id)
	var cradle: Node3D = d.nursing.cradle_of(infant)
	var way: Vector3 = door.global_position + door.global_basis.x * 0.56 - cradle.global_position
	way.y = 0.0
	var at: Vector3 = cradle.global_position + way.normalized() * 6.2
	door.set_state(Enums.DoorState.OPEN)
	await _ticks(90)
	# the eye only: a player standing there would bar her way in, and `player_in_house` is false wherever else they stand
	_cam.global_position = Vector3(at.x, cradle.global_position.y + 1.6, at.z)
	_cam.look_at(cradle.global_position + Vector3.UP * 0.4)
	assert_false(d.player_in_house(d.infant_home(infant).door_id), "%s: outside" % infant)
	assert_false(d.unseen(cradle.global_position), "%s: the cradle is on the screen" % infant)
	return door


func _lying(d: VillageDirector, infant: StringName) -> bool:
	return (d.nursing.cradle_of(infant).find_child(VillageInfants.CRADLE_INFANT, true, false) as Node3D).visible


func test_nothing_appears_in_a_cradle_seen_through_an_open_door() -> void:
	var d: VillageDirector = await _village(10.0)
	for infant: StringName in [&"amb_60", &"amb_62"]:
		var mother: VillageInfants.Mother = d.nursing.mothers[d.nursing.mother_of(infant)]
		var p: VillageDirector.Person = d._person(mother.id)
		Clock.set_hour(2.0)
		await _ticks(60)
		assert_true(d.nursing._at_home(p), "%s: %s is at home" % [infant, mother.id])
		var door: Door = await _at_the_threshold(d, infant)
		d.nursing._set_held(mother, p, true)
		await _ticks(60)
		assert_true(mother.held and not _lying(d, infant), "%s: it stays in her arms while the cradle is seen" % infant)
		door.set_state(Enums.DoorState.CLOSED)
		await _ticks(120)
		assert_true(not mother.held and _lying(d, infant), "%s: laid down behind the shut door" % infant)
		_cam.global_position = AWAY


## As she is about to set out: watched, she goes without it; with the eye turned away she takes it.
func test_nothing_vanishes_from_a_cradle_seen_through_an_open_door() -> void:
	var d: VillageDirector = await _village(10.0)
	for infant: StringName in [&"amb_60", &"amb_62"]:
		var mother: VillageInfants.Mother = d.nursing.mothers[d.nursing.mother_of(infant)]
		var p: VillageDirector.Person = d._person(mother.id)
		var sets_out_s: float = INF
		for leg: ScheduleRules.Leg in mother.day:
			if leg.to_place == mother.door and leg.depart_s > ClockRules.seconds_of_hour(11.0, Clock.tuning):
				sets_out_s = minf(sets_out_s, leg.depart_s)
		for watched: bool in [true, false]:
			_cam.global_position = AWAY
			Clock.set_hour(2.0)
			await _ticks(60)
			assert_false(mother.held, "%s: asleep, it is in the cradle" % infant)
			await _at_the_threshold(d, infant)
			if not watched:
				_cam.global_position = AWAY
			Clock.set_hour(ClockRules.hour_of_seconds(sets_out_s - 2.0, Clock.tuning))   # she is in, and about to set out
			var taken: bool = false
			var was_home: bool = false
			for i: int in range(180):
				await _tree.physics_frame
				was_home = was_home or d.nursing._at_home(p)
				taken = taken or mother.held
			assert_true(was_home, "%s: %s was in" % [infant, mother.id])
			assert_eq(taken, not watched, "%s, watched %s: taken up %s" % [infant, watched, taken])
			if watched:
				assert_true(_lying(d, infant), "%s still lies there" % infant)


func test_a_carrying_mother_runs_home_from_a_death_that_was_not_the_players() -> void:
	var d: VillageDirector = await _village(10.0)
	var mother: VillageInfants.Mother = await _at_the_door(d)
	var body: CombatActor = d.body_of(mother.id)
	var brain: VillagerBrain = body.brain as VillagerBrain
	var other: CombatActor = null
	for n: Node in _tree.get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a != body and a.civil:
			other = a
			break
	other.global_position = body.global_position + Vector3(1.5, 0.0, 0.0)
	brain.on_ally_died(other)
	assert_true((brain.mood as VillageMood).history.has(int(VillageRules.Reaction.FLEE)), str((brain.mood as VillageMood).history))
	assert_false(brain.provoked, "not HumanoidBrain's flight")
	assert_true(brain.state != HumanoidBrain.S.FLEE)


func test_a_mother_gone_to_a_burial_without_a_body_leaves_it_in_the_cradle() -> void:
	var d: VillageDirector = await _village(10.0)
	var mother: VillageInfants.Mother = await _at_the_door(d)
	var p: VillageDirector.Person = d._person(mother.id)
	p.away = true
	d._drop(p)
	d.nursing.tick(1.0 / 60.0, 1, ClockRules.seconds_of_hour(Clock.now_hours(), Clock.tuning), false)
	assert_false(mother.held)
	assert_true(_lying(d, mother.infant), "it lies in the cradle")


func test_without_the_animators_files_the_days_go_on() -> void:
	VillageInfants.arms_override = null
	VillageInfants.cradle_override = null
	var d: VillageDirector = await _village(10.0)
	var mother: VillageInfants.Mother = await _at_the_door(d)
	assert_not_null(d.body_of(mother.id))
	await _ticks(20)
