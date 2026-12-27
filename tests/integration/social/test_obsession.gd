extends TestCase
## The three stages of an Obsessed person (game-design.md 4; FalloutObsession) on flat ground with the stand-in village of
## VillageFixture: gossip at the bell, following by day at a few metres, standing at the player's door at night.

const WHO: StringName = &"npc_baker"
const DOOR_PLACE: StringName = &"plc_home_house_1"      # the player's door in the stand-in village

var _tree: SceneTree
var _port: SubViewport
var _stage: Node3D
var _eye: Node3D
var _director: VillageDirector
var _obsession: FalloutObsession
var _fallout: Fallout
var _said: Array[StringName] = []
var _could_lust: bool = false


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_said.clear()
	_could_lust = Content.actor(WHO).can_lust
	Content.actor(WHO).can_lust = true                  # no actor of the content is flagged yet
	Bus.line_said.connect(_on_said)


func after_each() -> void:
	Bus.line_said.disconnect(_on_said)
	Content.actor(WHO).can_lust = _could_lust
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
	Game.new_game(1)
	await _frames(3)


func _on_said(_npc: StringName, key: StringName) -> void:
	_said.append(key)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _wait_until(cond: Callable, max_frames: int) -> bool:
	for i: int in range(max_frames):
		if cond.call():
			return true
		await _tree.physics_frame
	return false


func _make(hour: float) -> void:
	Clock.set_hour(hour)
	var places: Dictionary[StringName, PlaceDef] = VillageFixture.places()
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
	VillageFixture.doors(_stage, places)
	_eye = Node3D.new()
	_eye.add_to_group(GroupNames.PLAYER)
	_stage.add_child(_eye)
	_eye.global_position = Vector3(200.0, 0.0, 200.0)
	_director = VillageDirector.new()
	_director.places_override = places
	_director.player = _eye
	_stage.add_child(_director)
	_fallout = Fallout.new()
	_stage.add_child(_fallout)
	_obsession = FalloutObsession.new()
	_obsession.tuning = _obsession.tuning.duplicate() as FalloutTuning
	_obsession.tuning.door_place = DOOR_PLACE
	_obsession.fallout = _fallout
	_stage.add_child(_obsession)
	await _frames(24 * 7)


## A day on which this one is out of doors, and the player beside them.
func _meet() -> bool:
	for hour: float in [9.0, 11.0, 13.0, 15.0, 16.0]:
		Clock.set_hour(hour)
		await _frames(30)
		_eye.global_position = _director.rule_position(WHO) + Vector3(6.0, 0.0, 0.0)
		if await _wait_until(func() -> bool: return _director.body_of(WHO) != null and _director.may_talk(WHO), 600):
			return true
	return false


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_stage_1_gossips_at_the_next_discovery_bell() -> void:
	assert_true(CedeRules.lust_target_allowed(Content.actor(WHO)))
	await _make(10.0)
	Game.npc(WHO).obsessed_stage = 1
	Bus.bell_rang.emit(Enums.Bell.MASS)
	assert_eq(Game.npc(WHO).obsessed_stage, 1, "not at Mass")
	Bus.bell_rang.emit(Enums.Bell.SEXT)
	assert_eq(Game.npc(WHO).obsessed_stage, 2)
	assert_eq(Game.state.run.standing_hundredths, -25)
	Bus.bell_rang.emit(Enums.Bell.VESPERS)
	assert_eq(Game.npc(WHO).obsessed_stage, 2, "gossip once")


func test_stage_2_follows_by_day_at_a_few_metres() -> void:
	await _make(10.0)
	assert_true(await _meet(), "out of doors somewhere")
	Game.npc(WHO).obsessed_stage = 2
	assert_true(await _wait_until(func() -> bool: return _obsession.errands.has(WHO), 120), "takes up the walk")
	assert_eq(Game.npc(WHO).obsessed_stage, 3)
	var body: CombatActor = _director.body_of(WHO)
	_eye.global_position = body.global_position + Vector3(10.0, 0.0, 0.0)
	assert_true(await _wait_until(func() -> bool: return _flat(body.global_position, _eye.global_position) < 4.5, 900), "comes after")
	await _frames(120)
	assert_true(_flat(body.global_position, _eye.global_position) > 2.0, "and keeps off")
	assert_false(body.is_in_group(GroupNames.HOSTILE))
	assert_true(await _wait_until(func() -> bool: return _said.has(&"FALLOUT_FOLLOW"), 60))
	_eye.global_position = body.global_position + Vector3(100.0, 0.0, 0.0)
	await _frames(10)
	assert_false(_obsession.errands.has(WHO), "lost, let be")
	assert_null((body.brain as VillagerBrain).errand)


func test_stage_3_stands_at_the_door_at_night() -> void:
	await _make(23.0)
	Game.npc(WHO).obsessed_stage = 3
	var door: Vector3 = _director.place_def(DOOR_PLACE).outside
	_eye.global_position = door + Vector3(5.0, 0.0, 0.0)
	assert_true(await _wait_until(func() -> bool: return _said.has(&"FALLOUT_DOOR"), 7200), "comes and speaks")
	var body: CombatActor = _director.body_of(WHO)
	assert_true(body != null and _flat(body.global_position, door) < 1.0, "at the door")
	await _frames(120)
	assert_true(_flat(body.global_position, door) < 1.0, "stands there")
	assert_false(body.is_in_group(GroupNames.HOSTILE))
	Clock.set_hour(4.0)
	await _frames(10)
	assert_false(_obsession.errands.has(WHO), "gone before morning")
	await _frames(30)
	assert_false(_director.is_called_away(WHO))


func test_no_door_by_day_and_no_following_by_night() -> void:
	await _make(12.0)
	Game.npc(WHO).obsessed_stage = 3
	_eye.global_position = _director.place_def(DOOR_PLACE).outside
	await _frames(60)
	assert_false(_obsession.errands.has(WHO))
