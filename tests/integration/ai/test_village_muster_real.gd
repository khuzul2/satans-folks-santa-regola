extends TestCase
## The watch musters (P3-140) in the real village at 10:00: two of the watch on duty, six asleep at home (the captain is away until
## noon). Three are killed in the square; everybody of the watch comes, those asleep through their doors; the player goes, and all of
## them are home or on their round again. No wall or shut door is walked through and nobody appears in view.

const SPOT: Vector2 = Vector2(5.0, 9.0)
const COME_TICKS: int = 60 * 90
const BACK_TICKS: int = 60 * 240
const REACH_M: float = 12.0
const NEVER: Array[String] = ["through_wall", "through_shut_door", "inside_solid", "under_ground", "fall_or_float", "two_in_one",
		"stall", "appeared_in_view"]

var _tree: SceneTree
var _slice: VillageSlice
var _cam: Camera3D


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)


func after_each() -> void:
	Engine.time_scale = 1.0
	if _slice != null:
		_slice.queue_free()
		_slice = null
	for i: int in range(5):
		await _tree.physics_frame
	Game.new_game(1)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _watch_ids(d: VillageDirector) -> Array[StringName]:
	var watch: VillageWatch = WitnessService.current().watch
	var out: Array[StringName] = []
	for id: StringName in d.people():
		if watch.is_watchman(id) and d.in_village(id):
			out.append(id)
	return out


## The village at ten with the player in the square, settled.
func _start() -> void:
	_slice = VillageSlice.build(_tree.root, 10.0, SPOT)
	await _slice.settle()
	_cam = Camera3D.new()
	_slice.add_child(_cam)
	_cam.global_position = _slice.player.global_position + Vector3.UP * 1.65
	_cam.make_current()
	for i: int in range(420):
		await _tree.physics_frame


## Three killed in front of the player, one after the other: the watch musters.
func _massacre(d: VillageDirector, watch: VillageWatch) -> void:
	var here: Vector3 = _slice.player.global_position
	for i: int in range(3):
		var near: CombatActor = null
		for id: StringName in d.people():
			var body: CombatActor = d.body_of(id)
			if body != null and body.is_alive() and not body.is_protected() and not watch.is_watchman(id) and (near == null \
					or body.global_position.distance_squared_to(here) < near.global_position.distance_squared_to(here)):
				near = body
		assert_not_null(near, "somebody to kill")
		var info: HitInfo = HitInfo.new()
		info.attacker_id = &"player"
		var result: HitResult = HitResult.new()
		result.damage_dealt = 500.0
		near.apply_hit(info, result)
		if near.is_alive():
			near.die(info)
		for t: int in range(30):
			await _tree.physics_frame
			Game.state.player.wound_points = 0
	assert_true(watch.muster.active, "the watch musters")


func test_after_three_murders_the_whole_watch_comes_and_goes_home_again() -> void:
	await _start()
	var d: VillageDirector = _slice.director
	var watch: VillageWatch = WitnessService.current().watch
	var called: Array[StringName] = _watch_ids(d)
	assert_eq(called.size(), 8, "the watch in the village at ten: %s" % str(called))
	var asleep: Array[StringName] = []
	for id: StringName in called:
		if d.is_asleep(id):
			asleep.append(id)
	assert_eq(asleep.size(), 6, "asleep at home")
	var probe: VillageProbe = VillageProbe.new(_slice)
	await _massacre(d, watch)
	var reached: Dictionary[StringName, float] = {}
	var cap: int = Difficulty.now().muster_at_once
	var most: int = 0
	for t: int in range(COME_TICKS):
		await _tree.physics_frame
		Game.state.player.wound_points = 0
		probe.sample(1.0 / 60.0)
		most = maxi(most, watch.muster.fighters().size())
		for id: StringName in called:
			var body: CombatActor = d.body_of(id)
			if not reached.has(id) and body != null and _flat(body.global_position, _slice.player.global_position) <= REACH_M:
				reached[id] = float(t) / 60.0
		if reached.size() == called.size():
			break
	var late: Array[String] = []
	for id: StringName in called:
		if not reached.has(id):
			var body: CombatActor = d.body_of(id)
			late.append("%s %s" % [id, "no body" if body == null else str(body.global_position)])
	assert_true(late.is_empty(), "not come: %s" % str(late))
	print("[MUSTER] arrived after (s): %s, fighting at most %d" % [str(reached), most])
	assert_true(most >= 1 and most <= cap, "%d fought at once, %d may" % [most, cap])
	# the player is gone
	_slice.player.process_mode = Node.PROCESS_MODE_DISABLED
	_slice.player.global_position += Vector3.UP * 60.0
	var over: int = -1
	var home: Array[String] = []
	Engine.time_scale = 1.0
	for t: int in range(BACK_TICKS):
		await _tree.physics_frame
		probe.sample(1.0 / 60.0)
		if over < 0 and not watch.muster.active:
			over = t
		if over >= 0 and t % 60 == 0:
			home.clear()
			for id: StringName in called:
				if not Game.npc(id).alive:
					continue
				var body: CombatActor = d.body_of(id)
				var mood: VillageMood = watch.mood_of(id)
				var on_round: bool = body != null and mood != null and mood.reaction == VillageRules.Reaction.NONE \
						and _flat(body.global_position, d.rule_position(id)) < 4.0
				if not (d.is_indoors(id) or on_round):
					home.append("%s %s>%s %s" % [id, d.slot_of(id).from_place, d.slot_of(id).to_place,
							"no body" if body == null else "%s %s" % [body.global_position, "-" if mood == null else str(mood.reaction)]])
			if home.is_empty():
				break
	assert_true(over >= 0, "the muster ends")
	assert_true(home.is_empty(), "not back: %s" % str(home))
	print("[MUSTER] over after %.0f s" % (float(over) / 60.0))
	for kind: String in NEVER:
		assert_false(probe.issues.has(kind), "%s: %s" % [kind, str(probe.log_lines.get(kind, []))])


## Something takes a watchman in his doorway (he finds a body there): when that is over he still leaves the house and comes.
func test_stopped_in_his_doorway_he_still_comes() -> void:
	await _start()
	var d: VillageDirector = _slice.director
	var watch: VillageWatch = WitnessService.current().watch
	await _massacre(d, watch)
	var who: StringName = &""
	for t: int in range(COME_TICKS):
		await _tree.physics_frame
		Game.state.player.wound_points = 0
		for id: StringName in _watch_ids(d):
			var body: CombatActor = d.body_of(id)
			if body != null and d.at_door(id) and (body.brain as VillagerBrain) != null \
					and (body.brain as VillagerBrain).coming_out and watch.mood_of(id) != null:
				who = id
				break
		if who != &"":
			break
	assert_true(who != &"", "a watchman is caught coming out")
	if who == &"":
		return
	watch.mood_of(who).found(d.body_of(who).global_position)
	await _tree.physics_frame
	await _tree.physics_frame
	assert_false(d.is_out(who), "%s was stopped before he was out" % who)
	var came: bool = false
	for t: int in range(COME_TICKS):
		await _tree.physics_frame
		Game.state.player.wound_points = 0
		var body: CombatActor = d.body_of(who)
		if body != null and d.is_out(who) and _flat(body.global_position, _slice.player.global_position) <= REACH_M:
			came = true
			break
	var at: CombatActor = d.body_of(who)
	assert_true(came, "%s never came: %s, mood %d" % [who, "no body" if at == null else str(at.global_position), watch.mood_of(who).reaction])
