extends TestCase
## The graves dug by day (studio/village/plan-graves.md): what an independent review found wrong, each on its own.

const CHURCH: Vector3 = Vector3(0.0, 0.0, -38.0)

var _tree: SceneTree
var _port: SubViewport
var _stage: Node3D
var _village: VillageDirector
var _burial: BurialDirector
var _eye: Node3D
var _player: Node3D
var _camera: Camera3D


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)


func after_each() -> void:
	Engine.time_scale = 1.0
	Clock.hold(&"loading", false)
	_free()
	PitCuts.set_open([] as Array[PitCuts.Cut])
	Game.new_game(1)
	await _frames(3)


func _free() -> void:
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
	_player = null
	_camera = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


## `before` single deaths on the days before (a grave each), then `dead` on the day before this morning.
func _killed(before: int, dead: int) -> void:
	var v: ValleyState = Game.state.valley
	for i: int in range(before):
		BurialRules.count_death(v.burial_days, v.burial_counts, Clock.day(), BurialRules.Kind.VILLAGER)
		BurialRules.record(v.burial_days, Clock.day(), BurialRules.Kind.VILLAGER)
		Game.state.time.day += 1
	for i: int in range(dead):
		BurialRules.count_death(v.burial_days, v.burial_counts, Clock.day(), BurialRules.Kind.VILLAGER)
		BurialRules.record(v.burial_days, Clock.day(), BurialRules.Kind.VILLAGER)
	Game.state.time.day += 1


func _make(hour: float) -> void:
	Clock.set_hour(hour)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_port.size = Vector2i(640, 360)
	_tree.root.add_child(_port)
	_stage = Node3D.new()
	_port.add_child(_stage)
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var field: HeightMapShape3D = HeightMapShape3D.new()     # as the valley's ground is: nothing pushes a man up out of it
	field.map_width = 257
	field.map_depth = 257
	field.map_data.resize(257 * 257)
	var flat: PackedFloat32Array = PackedFloat32Array()
	flat.resize(257 * 257)
	field.map_data = flat
	shape.shape = field
	floor_body.add_child(shape)
	_stage.add_child(floor_body)
	var places: Dictionary[StringName, PlaceDef] = VillageFixture.places()
	VillageFixture.doors(_stage, places)
	_eye = Node3D.new()
	_stage.add_child(_eye)
	_eye.global_position = Vector3(0.0, 1.6, 62.0)
	_village = VillageDirector.new()
	_village.places_override = places
	_village.player = _eye
	_stage.add_child(_village)
	await _frames(30)
	_begin()
	_burial.refresh(false)


func _begin() -> void:
	var church: Node3D = Node3D.new()
	church.position = CHURCH
	_stage.add_child(church)
	_burial = BurialDirector.new()
	_burial.ground_from_field = false
	church.add_child(_burial)


func _at(p: Vector2, up: float = 0.0) -> Vector3:
	return CHURCH + Vector3(p.x, up, p.y)


## The player stands at `from` (churchyard) and looks at `to`.
func _watch(from: Vector2, to: Vector2) -> void:
	if _player == null:
		_player = Node3D.new()
		_player.add_to_group(GroupNames.PLAYER)
		_stage.add_child(_player)
		_camera = Camera3D.new()
		_stage.add_child(_camera)
		_camera.make_current()
	_player.global_position = _at(from)
	_camera.global_position = _at(from, 1.7)
	_camera.look_at(_at(to, 0.3))


func _until_held(n: int) -> void:
	Engine.time_scale = 4.0
	for i: int in range(1500):
		if _burial.crew.held_count() >= n:
			break
		await _tree.physics_frame
	Engine.time_scale = 1.0
	assert_true(_burial.crew.held_count() >= n, "diggers at work: %d" % _burial.crew.held_count())


## Waits until a digger is down in the pit; null when none ever is.
func _in_pit() -> BurialCrew.Digger:
	Engine.time_scale = 4.0
	for i: int in range(1500):
		for d: BurialCrew.Digger in _burial.crew.diggers:
			if d.held and d.y < -0.5:
				Engine.time_scale = 1.0
				return d
		await _tree.physics_frame
	Engine.time_scale = 1.0
	return null


func _blow(a: CombatActor, damage: float) -> void:
	var h: HitInfo = HitInfo.new()
	h.attacker_id = &"player"
	h.kind = Enums.MoveKind.LIGHT
	h.damage = damage
	h.stagger = 5.0
	h.part = Enums.BodyPart.TORSO
	h.tags = Enums.TAG_SLASH
	h.direction = Vector3(0.0, 0.0, 1.0)
	h.point = a.global_position + Vector3(0.0, 1.2, 0.0)
	EnemyHit.land(h, a, null, a.rules)


## A digger deep in today's pit, the player looking on. Grave 4 is dug by day.
func _digger_down() -> BurialCrew.Digger:
	_killed(3, 1)
	await _make(8.0)
	var s: Vector2 = _burial.grave()
	_watch(s + Vector2(-5.0, 3.0), s)
	var d: BurialCrew.Digger = await _in_pit()
	assert_not_null(d, "somebody digs in the pit (depth %.2f)" % _burial.depth)
	return d


## Never under the ground he was let go on, and on it, clear of the pit, in the end.
func _comes_up(a: CombatActor, seconds: float) -> void:
	var low: float = a.global_position.y
	var floor_m: float = minf(low, _burial.floor_of(false))
	for i: int in range(int(seconds * 60.0)):
		await _tree.physics_frame
		if not is_instance_valid(a):
			return
		low = minf(low, a.global_position.y)
	assert_true(low >= floor_m - 0.05, "never below the pit floor: %.2f from %.2f" % [low, floor_m])
	assert_true(a.global_position.y > -0.1, "on the ground: %.2f" % a.global_position.y)


func test_a_struck_digger_gets_out_of_the_pit() -> void:
	var d: BurialCrew.Digger = await _digger_down()
	if d == null:
		return
	var a: CombatActor = d.body
	_blow(a, 5.0)
	assert_true(_burial.fled, "a real blow: they flee")
	await _comes_up(a, 6.0)


func test_an_ambush_lets_the_digger_out_of_the_pit() -> void:
	var d: BurialCrew.Digger = await _digger_down()
	if d == null:
		return
	var a: CombatActor = d.body
	var wave: WaveDirector = WaveDirector.new()
	wave.process_mode = Node.PROCESS_MODE_DISABLED
	_stage.add_child(wave)
	wave.add_to_group(WaveDirector.GROUP)
	wave.phase = WaveDirector.Phase.FIGHT
	await _comes_up(a, 6.0)
	assert_eq(_burial.crew.held_count(), 0, "and is let go")


func test_the_player_gone_far_the_digger_is_placed_at_the_rim() -> void:
	var d: BurialCrew.Digger = await _digger_down()
	if d == null:
		return
	var a: CombatActor = d.body
	_player.global_position = _at(Vector2(0.0, 300.0))
	_camera.global_position = _at(Vector2(0.0, 300.0), 2.0)
	await _comes_up(a, 2.0)


func test_the_end_of_the_morning_lets_the_digger_out() -> void:
	var d: BurialCrew.Digger = await _digger_down()
	if d == null:
		return
	var a: CombatActor = d.body
	Game.state.time.day += 1                        # the morning is taken down under him
	await _comes_up(a, 12.0)


func test_a_digger_killed_in_the_pit_lies_on_its_floor() -> void:
	var d: BurialCrew.Digger = await _digger_down()
	if d == null:
		return
	var a: CombatActor = d.body
	var site: BurialRules.Site = _burial.site_now()
	var floor_y: float = _burial.floor_of(false)
	_blow(a, 500.0)
	assert_true(a.is_dead(), "killed")
	await _frames(240)
	for bone: String in ["pelvis", "Head", "foot_l", "foot_r"]:
		var i: int = a.skeleton.find_bone(bone)
		assert_true(i >= 0, bone)
		var at: Vector3 = a.skeleton.global_transform * a.skeleton.get_bone_global_pose(i).origin
		var local: Vector3 = at - CHURCH
		var in_grave: Vector2 = site.to_grave(Vector2(local.x, local.z))
		assert_true(absf(in_grave.x) < 0.65 and absf(in_grave.y) < 1.25, "%s inside the pit: %s" % [bone, in_grave])
		assert_true(at.y > floor_y - 0.15 and at.y < floor_y + 0.6, "%s on the floor %.2f: %.2f" % [bone, floor_y, at.y])
	var fill: float = _burial.fill
	var depth: float = _burial.depth
	Clock.set_hour(10.5)
	await _frames(300)
	assert_almost(_burial.fill, fill, 0.001, "nothing is filled over him while looked at")
	assert_almost(_burial.depth, depth, 0.001, "nor dug")
	_player.global_position = _at(Vector2(0.0, 300.0))
	_camera.global_position = _at(Vector2(0.0, 300.0), 2.0)
	await _frames(60)
	assert_almost(_burial.fill, 1.0, 0.001, "unseen it is finished")
	assert_true(a.global_position.y > -0.1, "after he is lifted out: %.2f" % a.global_position.y)


func test_after_a_real_blow_the_replacement_digs() -> void:
	_killed(3, 1)
	await _make(6.9)
	_watch(_burial.grave() + Vector2(-6.0, 4.0), _burial.grave())
	await _until_held(2)
	var first: Array[StringName] = []
	for d: BurialCrew.Digger in _burial.crew.diggers:
		first.append(d.id)
	_blow(_burial.crew.diggers[0].body, 5.0)
	assert_true(_burial.fled)
	var depth: float = _burial.depth
	Engine.time_scale = 4.0
	for i: int in range(1500):
		if _burial.depth > depth + 0.1 or Clock.now_hours() > 9.2:
			break
		await _tree.physics_frame
	assert_true(_burial.crew.held_count() == 1, "one more: %d" % _burial.crew.held_count())
	for d: BurialCrew.Digger in _burial.crew.diggers:
		assert_false(first.has(d.id), "not one who ran")
	assert_true(_burial.depth > depth + 0.1, "and he digs: %.2f from %.2f at %.2f" % [_burial.depth, depth, Clock.now_hours()])


func test_the_block_of_the_common_grave_follows_the_opening() -> void:
	_killed(3, 3)
	await _make(6.45)
	var c: BurialRules.Site = BurialRules.common_site()
	_watch(c.at + Vector2(0.0, 200.0), c.at)           # dug bit by bit behind the player's back
	Engine.time_scale = 4.0
	for i: int in range(6000):
		await _tree.physics_frame
		if _burial.common != null and _burial.common_depth_now() > 0.3:
			break
	Engine.time_scale = 1.0
	await _frames(30)
	var rect: Rect2 = (_burial.common as CommonGrave).cut_rect()
	assert_almost(rect.size.x, 4.58, 0.01, "all open")
	var space: PhysicsDirectSpaceState3D = _stage.get_world_3d().direct_space_state
	for x: float in [-2.0, -1.0, 0.0, 1.0, 2.0]:
		var p: Vector3 = _at(c.to_yard(Vector2(x, 0.0)), 1.0)
		var q: PhysicsPointQueryParameters3D = PhysicsPointQueryParameters3D.new()
		q.position = p
		q.collision_mask = Layers.PIT
		assert_true(not space.intersect_point(q).is_empty(), "walled at x %.0f" % x)


func test_the_block_never_shuts_on_the_player_by_the_heap() -> void:
	_killed(3, 1)
	await _make(6.41)
	var s: BurialRules.Site = _burial.site_now()
	for off: Vector2 in [Vector2(1.17, 0.0), Vector2(1.3, 0.5)]:
		var at: Vector2 = s.to_yard(Vector2(off.x * s.heap, off.y))
		_watch(at, s.at)
		var body: CharacterBody3D = CharacterBody3D.new()
		body.collision_mask = Layers.WORLD | Layers.PIT
		var shape: CollisionShape3D = CollisionShape3D.new()
		var capsule: CapsuleShape3D = CapsuleShape3D.new()
		capsule.radius = 0.35
		capsule.height = 1.7
		shape.shape = capsule
		shape.position.y = 0.87
		body.add_child(shape)
		_stage.add_child(body)
		body.global_position = _at(at)
		await _frames(3)
		_burial.depth = 0.3
		_burial.pit.visible = true
		var moved: float = 0.0
		for i: int in range(40):
			await _tree.physics_frame
			body.velocity = Vector3.ZERO
			body.move_and_slide()
			moved = maxf(moved, Vector2(body.global_position.x - _at(at).x, body.global_position.z - _at(at).z).length())
		assert_true(moved < 0.05, "not thrown at %s: %.2f" % [off, moved])
		body.queue_free()
		_burial.depth = 0.0
		await _frames(20)


func test_loaded_beside_the_graves_they_are_there_at_once() -> void:
	_killed(3, 0)
	var v: ValleyState = Game.state.valley
	BurialRules.count_death(v.burial_days, v.burial_counts, 2, BurialRules.Kind.VILLAGER)    # one in the common grave
	await _make(13.0)
	var c: BurialRules.Site = BurialRules.common_site()
	_watch(c.at + Vector2(0.0, 6.0), c.at)
	_burial.get_parent().free()
	Clock.hold(&"loading", true)
	_begin()
	await _frames(30)
	Clock.hold(&"loading", false)
	assert_true(_burial.common != null and _burial.common.visible, "the common grave")
	assert_eq(PitCuts.open_rects.size(), 1)
	_free()
	Game.new_game(1)
	_killed(3, 1)
	await _make(8.0)
	_watch(_burial.grave() + Vector2(-6.0, 3.0), _burial.grave())
	_burial.get_parent().free()
	Clock.hold(&"loading", true)
	_begin()
	await _frames(30)
	Clock.hold(&"loading", false)
	assert_true(_burial.pit != null and _burial.pit.visible, "today's pit")
	assert_almost(_burial.depth, BurialRules.pit_depth(3, 8.0), 0.02)


func test_a_morning_left_unfinished_stays_as_it_is_while_looked_at() -> void:
	_killed(3, 1)
	await _make(8.0)
	var s: Vector2 = _burial.grave()
	_watch(s + Vector2(-6.0, 4.0), s)
	await _until_held(2)
	_blow(_burial.crew.diggers[0].body, 5.0)
	await _frames(30)
	_burial.crew.off = true                          # nobody more comes: it stays unfinished
	_burial.crew.dismiss()
	Clock.set_hour(11.48)
	await _frames(30)
	var crosses: int = _burial.crosses_shown
	var cuts: int = PitCuts.open_rects.size()
	var depth: float = _burial.depth
	assert_true(cuts >= 1 and depth > 0.1, "a pit is open")
	Clock.set_hour(11.6)
	await _frames(60)
	assert_eq(_burial.crosses_shown, crosses, "no cross out of nowhere")
	assert_eq(PitCuts.open_rects.size(), cuts, "the ground stays open")
	assert_true(_burial.pit != null and _burial.pit.visible, "and the pit")
	_player.global_position = _at(Vector2(0.0, 300.0))
	_camera.global_position = _at(Vector2(0.0, 300.0), 2.0)
	await _frames(60)
	assert_false(_burial.active, "over, unseen")
	assert_eq(_burial.crosses_shown, 4)


func test_watched_from_half_past_ten_all_four_are_thrown_in() -> void:
	_killed(3, 5)
	await _make(5.2)
	Engine.time_scale = 1.0
	Clock.set_hour(6.45)
	var c: BurialRules.Site = BurialRules.common_site()
	_eye.global_position = _at(c.at + Vector2(0.0, 30.0), 1.6)
	Engine.time_scale = 4.0
	while Clock.now_hours() < 10.55:
		await _tree.physics_frame
	Engine.time_scale = 1.0
	_watch(c.at + Vector2(4.5, 6.0), c.at)
	var was: int = _burial.common.get(&"dead") if _burial.common != null else 0
	assert_eq(was, 0, "none in yet")
	while Clock.now_hours() < 11.5:
		await _tree.physics_frame
		var now: int = _burial.common.get(&"dead") if _burial.common != null else 0
		if now > was:
			print("[GRAVES] thrown %d at %.3f" % [now, Clock.now_hours()])
		was = now
	assert_eq(was, 4, "four by half past eleven")


## Two for the common grave and no second pair: the two of the grave walk over after filling it.
func test_watched_the_grave_diggers_alone_get_two_in() -> void:
	_killed(3, 3)
	BurialRules.count_death(Game.state.valley.burial_days, Game.state.valley.burial_counts, 2, BurialRules.Kind.VILLAGER)
	await _make(5.2)
	var c: BurialRules.Site = BurialRules.common_site()
	_eye.global_position = _at(c.at + Vector2(0.0, 30.0), 1.6)
	Clock.set_hour(6.45)
	Engine.time_scale = 4.0
	while Clock.now_hours() < 10.55:
		await _tree.physics_frame
	Engine.time_scale = 1.0
	assert_eq(_burial.crew.diggers.size(), 2)
	_watch(c.at + Vector2(4.5, 6.0), c.at)
	while Clock.now_hours() < 11.5:
		await _tree.physics_frame
	assert_eq(_burial.common.get(&"dead"), 3, "one of before and both of today")


func test_who_is_held_at_the_grave_is_called_away() -> void:
	_killed(3, 1)
	await _make(9.7)
	await _until_held(2)
	await _frames(30)
	assert_true(_burial.mourners.size() > 0)
	for a: CombatActor in _burial.mourners:
		assert_true(_village.is_called_away(a.actor_id), "mourner %s" % a.actor_id)
	for d: BurialCrew.Digger in _burial.crew.diggers:
		assert_true(_village.is_called_away(d.id), "digger %s" % d.id)
		assert_false(_village.may_talk(d.id), "no talk with a digger")


func test_no_mother_with_an_infant_in_her_arms_is_called() -> void:
	_killed(3, 1)
	await _make(9.0)
	var carrier: StringName = &""
	for id: StringName in _village.people():
		if _village.nursing.mothers.has(id):
			carrier = id
	assert_ne(carrier, &"", "a mother")
	_village.nursing.mothers[carrier].held = true
	assert_true(_village.carries(carrier))
	_burial._called.clear()
	_burial.call(&"_call_mourners", _village)
	assert_false(_burial._called.has(carrier), "she stays with her infant")


func test_a_wall_of_the_pit_is_felt_in_steering() -> void:
	_killed(3, 1)
	await _make(9.0)
	_watch(_burial.grave() + Vector2(-6.0, 8.0), _burial.grave())
	await _frames(30)
	var s: Vector2 = _burial.grave()
	var a: CombatActor = null
	await _until_held(2)
	a = _burial.crew.diggers[1].body
	a.global_position = _at(s + Vector2(-1.8, 0.0))
	await _frames(1)
	var h: Vector3 = a.clear_heading(Vector3(1.0, 0.0, 0.0))
	assert_true(h.x < 0.9, "not straight over the grave: %s" % h)


func test_a_second_digger_who_comes_late_is_not_set_into_the_carry() -> void:
	_killed(3, 3)
	await _make(10.62)
	var c: BurialRules.Site = BurialRules.common_site()
	_watch(c.at + Vector2(5.0, 6.0), c.at)
	var late: BurialCrew.Digger = _burial.crew.diggers[1]
	assert_false(late.held)
	_burial.crew.diggers.erase(late)                # not there yet
	Engine.time_scale = 4.0
	for i: int in range(3000):
		if _burial.crew._carry_step >= 2:
			break
		await _tree.physics_frame
		if late.body == null and _village.has_come(late.id):
			late.body = _village.hold(late.id)
			late.held = late.body != null
	Engine.time_scale = 1.0
	assert_true(_burial.crew._carry_step == 2, "a carry %d, %d digging" % [_burial.crew._carry_step, _burial.crew.held_count()])
	var a: CombatActor = late.body
	a.global_position = _at(c.at + Vector2(6.0, 6.0))
	var last: Vector3 = a.global_position
	_burial.crew.diggers.append(late)               # he comes in the middle of it
	var jump: float = 0.0
	for i: int in range(240):
		await _tree.physics_frame
		jump = maxf(jump, a.global_position.distance_to(last))
		last = a.global_position
	assert_true(jump < 0.3, "no jump: %.2f" % jump)


func test_the_cut_shader_is_compiled_while_the_valley_loads() -> void:
	await _make(9.0)
	assert_true(PitCuts.ready_to_cut(), "built with the church, and held")
