class_name TestRegolaVillage
extends TestCase
## The Regola in the real village (studio/talk/plan.md step 7): at the bell of the fourth day the people come to the well on
## their own ways, stand clear of one another, say their say, raise their hands and go back to their day.

const AWAY: Vector3 = Vector3(600.0, 0.0, 9.0)
const BELL_HOUR: float = 11.97
const BELL_TICKS: int = 600
const GATHER_TICKS: int = 4200           # wait_s and a little over
const TALK_TICKS: int = 7200
const BACK_TICKS: int = 900
const APART_M: float = 0.55
const WELL_M: float = 14.0

var _tree: SceneTree
var _slice: VillageSlice
var _talks: TalkService
var _regola: Regola
var _nodes: Array[Node] = []


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)


func after_each() -> void:
	Engine.time_scale = 1.0
	for n: Node in _nodes:
		n.queue_free()
	_nodes.clear()
	if _slice != null:
		_slice.queue_free()
		_slice = null
	await _ticks(5)
	Game.new_game(1)


func _ticks(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _add(n: Node) -> void:
	_tree.root.add_child(n)
	_nodes.append(n)


func _village() -> Vector3:
	var well: Vector3 = (Content.get_def(Regola.tuning().hub_place) as PlaceDef).position
	Game.state.time.day = Regola.tuning().day
	_slice = VillageSlice.build(_tree.root, 11.6, Vector2(well.x + 1.0, well.z + 8.0))
	await _slice.settle()
	_talks = TalkService.new()
	_add(_talks)
	_add(SmallTalk.new())
	_regola = Regola.new()
	_add(_regola)
	await _ticks(120)
	return well


func _until(done: Callable, limit: int) -> int:
	for i: int in range(limit):
		if done.call():
			return i
		await _tree.physics_frame
	return -1


func test_they_come_vote_and_go_back() -> void:
	var well: Vector3 = await _village()
	var director: VillageDirector = _slice.director
	Game.state.run.sins[Enums.Sin.PRIDE] = 0
	Clock.set_hour(BELL_HOUR)
	Engine.time_scale = 2.0
	assert_true(await _until(func() -> bool: return _regola.phase != Regola.Phase.OFF, BELL_TICKS) >= 0, "the bell calls them")
	var called: Array[StringName] = _regola.attendees.duplicate()
	var here: Vector3 = _regola.centre
	print("called %d caller %s speakers %s" % [called.size(), _regola.caller, str(_regola.speakers)])
	assert_true(called.size() >= 30, "most of the village is called: %d" % called.size())
	var with_infant: int = 0
	for id: StringName in director.people():
		with_infant += 1 if director.carries(id) else 0
	print("carrying an infant at the bell: %d" % with_infant)
	for id: StringName in called:
		assert_false(director.carries(id), "called with an infant in her arms: %s" % id)
	var came: int = await _until(func() -> bool: return _regola.phase != Regola.Phase.GATHER, GATHER_TICKS)
	assert_true(came >= 0, "it begins")
	var arrived: int = 0
	for id: StringName in called:
		arrived += 1 if director.has_come(id) else 0
		assert_false(director.carries(id), "took an infant up on the way: %s" % id)
	print("began after %d ticks, %d of %d there, centre %s well %s" % [came, arrived, called.size(), here, well])
	assert_true(arrived >= Regola.tuning().needed, "enough stand there: %d" % arrived)
	var hands: Array[int] = [0]
	var over: Dictionary[StringName, bool] = {}      # seen with the hand above the head, as the modifier left it
	var watched: Dictionary[StringName, bool] = {}
	var last: int = await _until(func() -> bool:
		hands[0] = maxi(hands[0], _regola.raised.size())
		for id: StringName in _regola.raised:
			var body: CombatActor = director.body_of(id)
			var arm: RaisedArm = body.skeleton.get_node_or_null("RaisedArm") as RaisedArm if body != null else null
			if arm != null and not watched.has(id):
				watched[id] = true
				arm.modification_processed.connect(func() -> void:
					if arm.weight >= 0.99 and _hand_over_head(body):
						over[id] = true)
		return _regola.phase == Regola.Phase.LEAVE or _regola.phase == Regola.Phase.OFF, TALK_TICKS)
	assert_true(last >= 0, "it ends")
	var late: int = 0
	var close: Array[String] = []
	var away: Array[String] = []
	var there: Array[StringName] = []
	for id: StringName in called:
		if director.has_come(id):
			there.append(id)
		else:
			late += 1
	for i: int in range(there.size()):
		var a: Vector3 = director.position_of(there[i])
		if a.distance_to(well) > WELL_M:
			away.append("%s %.1f" % [there[i], a.distance_to(well)])
		for k: int in range(i + 1, there.size()):
			var b: Vector3 = director.position_of(there[k])
			if Vector2(a.x - b.x, a.z - b.z).length() < APART_M:
				close.append("%s %s %.2f (off spot %.1f %.1f)" % [there[i], there[k], Vector2(a.x - b.x, a.z - b.z).length(),
						a.distance_to(director.place_def(director.slot_of(there[i]).to_place).position),
						b.distance_to(director.place_def(director.slot_of(there[k]).to_place).position)])
	print("at the end %d there, %d not; hands %d with arms %d, seen up %d; tick max %d us" % [there.size(), late, hands[0], watched.size(), over.size(), _regola.max_usec])
	assert_true(close.is_empty(), "clear of each other: %s" % str(close))
	assert_true(away.is_empty(), "at the well: %s" % str(away))
	assert_true(hands[0] > 0 and over.size() > watched.size() / 2, "hands over heads: %d of %d" % [over.size(), watched.size()])
	assert_eq(Game.state.run.regola.get("state", ""), "done")
	assert_true(Game.flag(Regola.FLAG_GUEST) != Game.flag(Regola.FLAG_STRANGER), "one verdict")
	assert_true(await _until(func() -> bool: return _regola.phase == Regola.Phase.OFF, BACK_TICKS) >= 0, "all let go")
	var held: int = 0
	for id: StringName in called:
		held += 1 if director.is_summoned(id) else 0
	assert_eq(held, 0, "nobody keeps the errand")
	var before: Dictionary[StringName, Vector3] = {}
	for id: StringName in there:
		before[id] = director.position_of(id)
	await _ticks(BACK_TICKS)
	var gone: int = 0
	for id: StringName in there:
		gone += 1 if director.position_of(id).distance_to(before[id]) > 2.0 else 0
	print("gone on: %d of %d" % [gone, there.size()])
	assert_true(gone >= there.size() / 2, "they go back to their day: %d of %d" % [gone, there.size()])


static func _hand_over_head(body: CombatActor) -> bool:
	var sk: Skeleton3D = body.skeleton
	var hand: int = sk.find_bone("hand_r")
	var head: int = sk.find_bone("Head")
	return hand >= 0 and head >= 0 and sk.get_bone_global_pose(hand).origin.y > sk.get_bone_global_pose(head).origin.y
