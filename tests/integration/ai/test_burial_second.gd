extends TestCase
## The graves dug by day (studio/village/plan-graves.md): what the second review found wrong, each on its own.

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


## Looks at one who steps down, as each frame is about to be drawn.
class Probe:
	extends Node
	var d: BurialCrew.Digger
	var seen: int = 0
	var worst: float = 0.0
	var told_right: bool = true

	func _process(_delta: float) -> void:
		var clip: StringName = d.body.clip_of(&"pit_down")
		if d.downs_s < 0.3 or d.body.animator.current != clip:
			return
		seen += 1
		var want: Transform3D = d.stood * BurialTracks.moved(clip, BurialTracks.time_of(d.body.animator), d.deep_m)
		worst = maxf(worst, d.body.global_position.distance_to(want.origin))
		var told: float = d.spade.get(&"pit_m")
		told_right = told_right and absf(told - d.deep_m) < 0.001


func _far() -> void:
	_player.global_position = _at(Vector2(0.0, 300.0))
	_camera.global_position = _at(Vector2(0.0, 300.0), 2.0)


func _yard(p: Vector3) -> Vector2:
	var local: Vector3 = p - CHURCH
	return Vector2(local.x, local.z)


## Every part of a lying body is beside the opening, its wall and its heap, and off the cross.
func _assert_beside(a: CombatActor, s: BurialRules.Site, in_common: bool, what: String) -> void:
	var open: Rect2 = (BurialDirector.COMMON_OPEN if in_common else BurialDirector.PIT_OPEN).grow(0.08)
	var parts: Array[Vector3] = []
	for bone: String in ["pelvis", "Head", "foot_l", "foot_r", "hand_l", "hand_r"]:
		var i: int = a.skeleton.find_bone(bone)
		parts.append(a.skeleton.global_transform * a.skeleton.get_bone_global_pose(i).origin)
	for k: int in range(2, 6):
		parts.append(parts[0].lerp(parts[k], 0.5))
	parts.append(parts[0].lerp(parts[1], 0.5))
	for at: Vector3 in parts:
		var q: Vector2 = s.to_grave(_yard(at))
		assert_false(open.has_point(q), "%s: not over the opening: %s" % [what, q])
		if not in_common:
			var heap: Rect2 = BurialDirector.HEAP_RECT
			if s.heap < 0.0:
				heap.position.x = -BurialDirector.HEAP_RECT.end.x
			assert_false(heap.has_point(q), "%s: not in the heap: %s" % [what, q])
			assert_true(_yard(at).distance_to(BurialRules.head_of(s)) > 0.3, "%s: not on the cross" % what)
		assert_true(at.y > -0.05, "%s: on the ground: %.2f" % [what, at.y])


func test_one_killed_in_his_grave_is_laid_wholly_beside_it() -> void:
	var d: BurialCrew.Digger = await _digger_down()
	if d == null:
		return
	var a: CombatActor = d.body
	var s: BurialRules.Site = _burial.site_now()
	_blow(a, 500.0)
	await _frames(240)
	_far()
	await _frames(60)
	_assert_beside(a, s, false, "own")


func test_one_killed_in_the_common_grave_is_laid_wholly_beside_it() -> void:
	_killed(3, 3)
	await _make(8.0)
	var c: BurialRules.Site = BurialRules.common_site()
	_watch(c.at + Vector2(5.0, 6.0), c.at)
	await _until_held(1)
	var a: CombatActor = null
	for one: BurialCrew.Digger in _burial.crew.diggers:
		if one.held:
			a = one.body
	_burial.lies_in(a, c, true)
	_blow(a, 500.0)
	await _frames(240)
	_far()
	await _frames(60)
	_assert_beside(a, c, true, "common")


func test_let_go_twice_in_the_pit_he_is_still_got_out_of_it_first() -> void:
	var d: BurialCrew.Digger = await _digger_down()
	if d == null:
		return
	var a: CombatActor = d.body
	var id: StringName = d.id
	_burial.crew.dismiss(false)
	assert_false(_burial.crew.leaving.is_empty(), "on the way out")
	_burial.crew.dismiss(false)
	assert_true(_village.is_called_away(id), "not given back while he is being lifted")
	assert_true(a.seated and a.lies_in_hole, "still held in the pit")
	_burial.crew.flee()
	assert_true(_village.is_called_away(id), "nor when the others flee")
	await _comes_up(a, 6.0)


func test_the_cut_is_warmed_as_the_ground_is_drawn() -> void:
	await _make(9.0)
	await _frames(20)
	var root: Viewport = _tree.root
	var was: Viewport.MSAA = root.msaa_3d
	root.msaa_3d = Viewport.MSAA_2X
	PitCuts._cut = null
	PitCuts.prewarm(_stage)
	var port: SubViewport = null
	for n: Node in _stage.get_children():
		if n is SubViewport:
			port = n as SubViewport
	root.msaa_3d = was
	assert_not_null(port)
	assert_eq(port.msaa_3d, Viewport.MSAA_2X, "as the game's view")
	var patch: MeshInstance3D = port.find_children("*", "MeshInstance3D", false, false)[0] as MeshInstance3D
	assert_true(patch.mesh is ArrayMesh, "a chunk's vertex format")
	if patch.mesh is ArrayMesh:
		var format: int = (patch.mesh as ArrayMesh).surface_get_format(0)
		var chunk: ArrayMesh = load(TerrainConsts.CHUNK_DIR + "c_10_10_lod0.res") as ArrayMesh
		assert_eq(format, chunk.surface_get_format(0))
	var lights: Array[Node] = port.find_children("*", "DirectionalLight3D", false, false)
	assert_true(not lights.is_empty() and (lights[0] as DirectionalLight3D).shadow_enabled, "lit and shadowed")
	await _frames(10)


func _cut_at(p: Vector2) -> bool:
	for r: Rect2 in PitCuts.open_rects:
		if r.has_point(p):
			return true
	return false


func test_a_grave_filled_in_view_stays_open_under_its_mound() -> void:
	_killed(3, 1)
	await _make(10.9)
	var s: Vector2 = _burial.grave()
	_watch(s + Vector2(-6.0, 4.0), s)
	await _frames(30)
	assert_almost(_burial.fill, 1.0, 0.001, "filled")
	var here: Vector2 = Vector2(_at(s).x, _at(s).z)
	assert_true(_cut_at(here), "cut under the mound")
	Clock.set_hour(11.6)
	await _frames(60)
	assert_false(_burial.active)
	assert_not_null(_burial._left_pit, "the mound still stands")
	assert_true(_cut_at(here), "no turf through it while looked at")
	_far()
	await _frames(60)
	assert_false(_cut_at(here), "closed unseen")


func test_the_step_down_goes_with_the_pose_that_is_drawn() -> void:
	_killed(3, 1)
	await _make(6.45)
	var s: Vector2 = _burial.grave()
	_watch(s + Vector2(-5.0, 3.0), s)
	Engine.time_scale = 4.0
	var d: BurialCrew.Digger = null
	for i: int in range(3000):
		for one: BurialCrew.Digger in _burial.crew.diggers:
			if one.held and one.downs_s >= 0.0:
				d = one
		if d != null:
			break
		await _tree.physics_frame
	Engine.time_scale = 1.0
	assert_not_null(d, "somebody steps down")
	if d == null:
		return
	var probe: Probe = Probe.new()
	probe.process_priority = 200                          # after the director has put him there, before the frame is drawn
	probe.d = d
	_stage.add_child(probe)
	for i: int in range(600):
		if d.downs_s < 0.0:
			break
		await _tree.process_frame
	var seen: int = probe.seen
	var worst: float = probe.worst
	assert_true(probe.told_right, "the spade knows the depth")
	assert_true(seen > 20, "watched %d" % seen)
	assert_true(worst < 0.005, "where the drawn pose has it: %.3f off" % worst)
	await _frames(30)
	assert_almost(d.y, _burial.floor_of(false), 0.02, "on the floor")


func test_into_the_common_grave_the_rim_is_before_him_and_a_deep_pit_is_not_stepped_into() -> void:
	_killed(3, 3)
	await _make(8.0)
	var c: BurialRules.Site = BurialRules.common_site()
	_watch(c.at + Vector2(5.0, 6.0), c.at)
	await _until_held(1)
	var d: BurialCrew.Digger = null
	for one: BurialCrew.Digger in _burial.crew.diggers:
		if one.held:
			d = one
	d.in_common = true
	d.site = c
	d.y = 0.0
	d.downs_s = -1.0
	d.climbs_s = -1.0
	d.body.global_position = _at(c.to_yard(Vector2(-2.87, 0.0)))
	assert_true(_burial.crew._start_step_down(d, -0.5, 0.016), "steps down")
	assert_true(c.to_grave(_yard(d.stood.origin)).distance_to(Vector2(-2.87, 0.0)) < 0.02, "the rim 0.62 m ahead")
	var ends: Transform3D = d.stood * BurialTracks.moved(d.body.clip_of(&"pit_down"), INF, 0.5)
	var end: Vector2 = c.to_grave(_yard(ends.origin))
	assert_true(end.distance_to(Vector2(-1.53, 0.0)) < 0.03, "down at -1.53: %s" % end)
	d.downs_s = -1.0
	d.y = 0.0
	assert_false(_burial.crew._may_go_down(d, -1.5), "1.5 m, looked at: from above")
	assert_true(_burial.crew._may_go_down(d, -0.7), "0.7 m: he steps")
	_far()
	assert_true(_burial.crew._may_go_down(d, -1.5), "unseen he is down there")


func test_nobody_is_planned_onto_the_bier_the_second_pair_or_the_swing() -> void:
	for before: int in [3, 16]:
		Game.new_game(1)
		_killed(before, 3)
		await _make(6.45)
		var c: BurialRules.Site = BurialRules.common_site()
		var bier: Vector2 = _yard(_burial._bier.global_position)
		for seed: int in range(20):
			Game.state.valley.world_seed = seed
			for m: BurialRules.Mourner in _burial._plan_now():
				var off: Vector2 = c.to_grave(m.spot)
				assert_false(absf(m.spot.x - bier.x) < 1.2 and absf(m.spot.y - bier.y) < 0.55, "%d: on the bier %s" % [before, m.spot])
				assert_false(BurialSpots.SWING_AREA.has_point(off), "%d: in the swing %s" % [before, off])
				for rest: Vector2 in BurialCrew.COMMON_REST:
					assert_true(off.distance_to(rest) > 0.3, "%d: on the second pair %s" % [before, off])
		_free()


func test_the_bier_is_never_where_a_digger_of_the_morning_works() -> void:
	for before: int in range(3, 16):
		Game.new_game(1)
		_killed(before, 3)
		await _make(6.45)
		var own: BurialRules.Site = _burial.site_now()
		var bier: Vector2 = _yard(_burial._bier.global_position)
		var rect: Rect2 = Rect2(bier - BurialSpots.BIER_HALF, BurialSpots.BIER_HALF * 2.0).grow(0.3)
		for clip: StringName in GravePit.STANDS:
			var v: Vector3 = GravePit.STANDS[clip]
			assert_false(rect.has_point(own.to_yard(Vector2(v.x, v.y))), "grave %d: %s in the bier" % [before + 1, clip])
		_free()


func test_who_gets_out_stands_clear_of_the_dead_and_the_living() -> void:
	_killed(3, 1)
	await _make(8.0)
	var s: BurialRules.Site = _burial.site_now()
	_watch(s.at + Vector2(-8.0, 3.0), s.at)
	var from: Vector3 = Vector3(s.at.x, 0.0, s.at.y + 0.3)
	var free: Vector2 = _burial.rim_spot(from, s, false)
	_player.global_position = _at(free)
	var next: Vector2 = _burial.rim_spot(from, s, false)
	assert_true(next.distance_to(free) >= 0.6, "not into the player: %s %s" % [free, next])
	_player.global_position = _at(Vector2(0.0, 40.0))
	_burial._own_dead.visible = true
	_burial._own_dead.global_position = _at(free, 0.2)
	var third: Vector2 = _burial.rim_spot(from, s, false)
	assert_true(third.distance_to(free) >= 0.6, "not onto the dead: %s" % third)
	for q: Vector2 in [free, next, third]:
		assert_true(q.distance_to(BurialRules.head_of(s)) > 0.5, "not at the cross: %s" % q)


func test_a_digger_who_burns_in_the_pit_stays_down_there() -> void:
	var d: BurialCrew.Digger = await _digger_down()
	if d == null:
		return
	var a: CombatActor = d.body
	a.die(null)
	await _frames(120)
	assert_true(a.lies_in_hole, "still marked as in the hole")
	assert_true(_burial.fouled(false), "and the grave knows")


func test_a_mourner_is_never_taken_to_dig() -> void:
	_killed(3, 1)
	await _make(9.0)
	var order: Array[StringName] = BurialRules.choose_diggers(_burial.crew.candidates(), _burial.crew.dead_houses(),
			Game.state.valley.world_seed, Clock.day())
	var free: Array[StringName] = []
	for id: StringName in order:
		if not _burial.crew.used.has(id):
			free.append(id)
	_burial._called.clear()
	_burial._called[free[0]] = BurialRules.Mourner.new()
	_burial._mourner_ids.assign([free[1]])
	_burial.crew.replaced = false
	_burial.crew.diggers.clear()
	_burial.crew._replace(0)
	assert_eq(_burial.crew.diggers[0].id, free[2], "neither the called nor the held")
	_burial._mourner_ids.clear()
	_burial._called.clear()


func test_the_wall_grows_in_the_same_tick_as_the_opening() -> void:
	_killed(3, 1)
	await _make(8.0)
	var s: Vector2 = _burial.grave()
	_watch(s + Vector2(-6.0, 4.0), s)
	_burial.depth = 0.0
	_burial.call(&"_open_ground")
	await _frames(1)
	_burial.depth = 0.0
	_burial.on_dug()
	assert_true(_burial.depth > 0.05, "dug %.2f" % _burial.depth)
	assert_not_null(_burial._block, "walled at once")
	if _burial._block != null:
		var shape: CollisionShape3D = _burial._block.get_child(0) as CollisionShape3D
		var rect: Rect2 = (_burial.pit as GravePit).cut_rect().grow(0.08)
		assert_almost((shape.shape as BoxShape3D).size.z, rect.size.y, 0.001)
