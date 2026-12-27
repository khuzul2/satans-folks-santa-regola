extends TestCase
## The dream village under Satan's Shadow (DreamTownShadow, game-design.md 12.5): fewer candles, heads that turn,
## the wolf overhead, chalk on the doors, Vigilio, and at last everybody awake and facing the cave.

const MAIN: String = "res://scenes/main.tscn"
const SHARES: PackedFloat32Array = [1.0, 1.0, 0.6, 0.45, 0.3]

var _tree: SceneTree
var _main: GameMain
var _port: SubViewport
var _tuning: DreamShadowTuning


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_tuning = DreamShadowTuning.load_default()
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_port.add_child(_main)
	for i: int in range(2400):
		if _main.is_ready_to_play:
			break
		await _tree.physics_frame
	Game.set_flag(DreamTown.MET_FLAG, false)


func after_each() -> void:
	_tree.paused = false
	Game.state.run.shadow_start = 1
	Game.state.run.ending = -1
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _enter(level: int = -1) -> DreamTown:
	var town: DreamTown = (load(DreamTown.SCENE_PATH) as PackedScene).instantiate() as DreamTown
	town.shadow_override = level
	_main.add_child(town)
	town.enter(_main.player)
	await _frames(6)
	return town


func _drop(town: DreamTown) -> void:
	town.leave()
	town.queue_free()
	await _frames(3)


func _living(town: DreamTown) -> Array[DreamSleeper]:
	var out: Array[DreamSleeper] = []
	for s: DreamSleeper in town.sleepers:
		if not s.awake:
			out.append(s)
	return out


## The candles nobody holds: their places.
func _free_candles(town: DreamTown) -> PackedVector3Array:
	var held: int = _living(town).size() + (1 if town.shade.vigilio != null else 0)
	var out: PackedVector3Array = PackedVector3Array()
	var all: Array[DreamCandles.Candle] = town.lights.candles.candles
	for i: int in range(all.size() - held):
		out.append(all[i].at)
	return out


func test_the_candles_thin_out_evenly_with_the_shadow() -> void:
	var full: PackedVector3Array = []
	var lamps_full: int = 0
	for level: int in range(1, 7):
		var town: DreamTown = await _enter(level)
		var free: PackedVector3Array = _free_candles(town)
		var lamps: int = town.lights.line_lamps
		var share: float = SHARES[mini(level, 5) - 1]
		if level == 1:
			full = free
			lamps_full = lamps
			assert_true(free.size() > 100, "many candles: %d" % free.size())
			assert_true(lamps_full >= 15, "lamps along the lines: %d" % lamps_full)
		elif level == 2:
			assert_eq(free, full, "as at 1")
			assert_eq(lamps, lamps_full)
		else:
			assert_almost(float(free.size()) / float(full.size()), share, 0.04, "candles at %d" % level)
			assert_almost(float(lamps) / float(lamps_full), share, 0.09, "lamps at %d" % level)
			for at: Vector3 in free:
				assert_true(full.has(at), "%d: one of the same places" % level)
			# no stretch of a line is left dark
			for at: Vector3 in full:
				if at.y > 0.6 or Vector2(at.x, at.z).length() > 45.0:
					continue
				var near: float = INF
				for other: Vector3 in free:
					near = minf(near, Vector2(at.x - other.x, at.z - other.z).length())
				assert_true(near < 8.5, "%d: a candle near %s (%.1f m)" % [level, at, near])
		# those that go out with the visitor's own are the free ones, and they still go out
		assert_eq(town.lights.order().size(), free.size(), "order at %d" % level)
		town.fade_out_candle(0.0)
		await _frames(2)
		assert_eq(town.lights.candles.snuffed(), free.size(), "all go out at %d" % level)
		await _drop(town)


func test_the_level_is_the_runs_own_and_six_is_as_five() -> void:
	var town: DreamTown = await _enter()
	assert_eq(town.shade.level, 1)
	await _drop(town)
	Game.state.run.shadow_start = 4
	town = await _enter()
	assert_eq(town.shade.level, 4)
	assert_not_null(town.shade.vigilio)
	Game.state.run.shadow_start = 1
	await _frames(3)
	assert_eq(town.shade.level, 4, "read once, as the town is built")
	await _drop(town)
	Game.state.run.ending = 0
	assert_eq(Soul.shadow(), 6)
	town = await _enter()
	assert_eq(town.shade.level, 5)


func test_at_one_and_two_nothing_is_changed() -> void:
	for level: int in [1, 2]:
		var town: DreamTown = await _enter(level)
		assert_null(town.shade.wolf)
		assert_null(town.shade.crosses)
		assert_null(town.shade.vigilio)
		assert_null(town.get_node_or_null("SkyWolf"))
		assert_null(town.get_node_or_null("Crosses"))
		for s: DreamSleeper in _living(town):
			assert_eq(s.notice_m, DreamSleeper.NOTICE_M)
			assert_true(s.follows and not s.eyes_open)
		await _drop(town)


func test_from_three_the_heads_turn_without_being_looked_at() -> void:
	for level: int in [1, 3, 4]:
		var town: DreamTown = await _enter(level)
		var turned: int = 0
		for s: DreamSleeper in _living(town):
			# from 11 m, off to one side, not looked at
			var from: Vector3 = s.to_global(Vector3(6.0, 0.0, 9.2))
			s.watch(from, false, 20.0)
			assert_eq(absf(s.pose.turn) > 0.3, level >= 3, "%d: %s turned %s" % [level, s.actor_id, s.pose.turn])
			s.watch(s.to_global(Vector3(9.0, 0.0, 12.0)), false, 20.0)
			assert_almost(s.pose.turn, 0.0, 0.001, "not from 15 m")
			turned += 1
			var lids: bool = false
			for mi: Node in s.find_children("*", "MeshInstance3D", true, false):
				var skin: ShaderMaterial = (mi as MeshInstance3D).get_active_material(0) as ShaderMaterial
				lids = lids or (skin != null and skin.shader.resource_path == DreamSleeper.SHADER)
			assert_true(lids, "%d: %s still sleeps" % [level, s.actor_id])
		assert_true(turned > 50)
		await _drop(town)


func test_the_wolf_walks_the_sky_upside_down_from_three() -> void:
	var town: DreamTown = await _enter(3)
	var wolf: DreamSkyWolf = town.shade.wolf
	assert_not_null(wolf)
	if wolf == null:
		return
	assert_true(wolf.is_visible_in_tree())
	assert_true(wolf.global_basis.y.normalized().dot(Vector3.DOWN) > 0.999, "upside down")
	assert_true(wolf.global_basis.y.length() > 5.0, "far larger than a wolf")
	var underside: Node3D = town.get_node("InvertedVillage/Underside") as Node3D
	assert_almost(wolf.global_position.y, underside.global_position.y, 0.01, "on the underside")
	for mi: Node in wolf.find_children("*", "MeshInstance3D", true, false):
		assert_eq((mi as MeshInstance3D).layers, DreamPlace.VILLAGE_LAYER, "the water mirrors it")
	var at: Vector3 = wolf.global_position
	await _frames(60)
	assert_true(wolf.global_position.distance_to(at) > 1.0, "it walks: %s" % wolf.global_position.distance_to(at))
	var church: MeshInstance3D = town.get_node("HangingChurch") as MeshInstance3D
	var stone: AABB = (church.global_transform * church.get_aabb()).grow(1.0)
	var lap: float = TAU * _tuning.wolf_loop_m / wolf.speed()
	var step: float = 0.05
	var slid: float = 0.0
	var walked: float = 0.0
	var down: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var was: Array[bool] = [false, false, false, false]
	var lifted: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var last: Vector3 = wolf.global_position
	wolf.set_process(false)
	for n: int in range(int(lap / step) + 1):
		wolf.walk(step)
		var moved: float = wolf.global_position.distance_to(last)
		last = wolf.global_position
		for bone: int in range(wolf.skeleton.get_bone_count()):
			var p: Vector3 = wolf.skeleton.global_transform * wolf.skeleton.get_bone_global_pose(bone).origin
			assert_false(stone.has_point(p), "bone %d in the hanging church at %s" % [bone, p])
		for leg: int in range(4):
			var paw: Vector3 = wolf.paw(leg)
			if wolf.planted(leg) and was[leg]:
				slid += paw.distance_to(down[leg])
				walked += moved
			lifted[leg] = maxf(lifted[leg], underside.global_position.y - paw.y)
			was[leg] = wolf.planted(leg)
			down[leg] = paw
	assert_true(walked > 100.0, "walked %s m on planted paws" % walked)
	assert_true(slid < walked * 0.15, "the planted paws hold: slid %.1f of %.1f m" % [slid, walked])
	for leg: int in range(4):
		assert_true(lifted[leg] > 0.5 * _tuning.wolf_scale * _tuning.wolf_stride * 0.3, "paw %d is lifted" % leg)
	await _drop(town)
	town = await _enter(5)
	assert_not_null(town.shade.wolf, "and at 5")


func test_chalk_crosses_lie_on_doors_from_four() -> void:
	var town: DreamTown = await _enter(3)
	assert_null(town.shade.crosses)
	await _drop(town)
	town = await _enter(4)
	var crosses: MultiMeshInstance3D = town.shade.crosses
	assert_not_null(crosses)
	if crosses == null:
		return
	var spots: Array[Transform3D] = town.shade.cross_at
	assert_eq(crosses.multimesh.instance_count, spots.size())
	assert_true(spots.size() >= 3 and spots.size() <= 8, "about every third door: %d" % spots.size())
	var half: Vector2 = _tuning.cross_size * 0.4
	for i: int in range(spots.size()):
		var t: Transform3D = spots[i]
		assert_true(t.origin.y - _tuning.cross_size.y * 0.5 > 0.1, "clear of the water: %s" % t.origin)
		assert_true(absf(t.basis.z.y) < 0.35, "on a standing face")
		var house: DreamTownBuild.House = town.town.house(town.shade.cross_on[i])
		var wall: TriangleMesh = house.mesh.generate_triangle_mesh()
		for corner: Vector2 in [Vector2.ZERO, Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0)] \
				as Array[Vector2]:
			var p: Vector3 = t * Vector3(corner.x * half.x, corner.y * half.y, 0.0)
			var hit: Dictionary = wall.intersect_segment(p + t.basis.z * 0.3, p - t.basis.z * 0.3)
			assert_false(hit.is_empty(), "%d: wood behind %s of %s" % [i, corner, house.id])
			if not hit.is_empty():
				var there: Vector3 = hit["position"]
				var gap: float = (p - there).dot(t.basis.z)
				assert_true(gap > 0.0 and gap < 0.1, "%d: lies on the door of %s, %.3f m off" % [i, house.id, gap])
	print("crosses on ", town.shade.cross_on)


func test_vigilio_prays_the_wrong_way_round_from_four() -> void:
	var town: DreamTown = await _enter(3)
	assert_null(town.shade.vigilio)
	await _drop(town)
	for level: int in [4, 5]:
		town = await _enter(level)
		var v: DreamSleeper = town.shade.vigilio
		assert_not_null(v)
		if v == null:
			return
		assert_eq(v.actor_id, &"npc_inquisitor")
		assert_eq(v.pose.act, DreamSleeperPose.Act.PRAY)
		assert_eq(v.eyes_open, level == 5)
		var at: Vector2 = Vector2(v.position.x, v.position.z)
		var church: DreamTownBuild.House = town.town.house(&"poi_church")
		var face: Vector3 = v.global_basis.z
		assert_true(Vector2(face.x, face.z).normalized().dot(Vector2(0.0, 1.0)) > 0.95, "his back to the church")
		assert_true(church.at.z < at.y - 8.0 and at.distance_to(Vector2(church.at.x, church.at.z)) < 18.0, "it is behind him, near")
		# room and reach, as for every sleeper
		var y: float = town.town.ground_y(at.x, at.y)
		assert_true(_reached(town, at), "a way to him from the well")
		assert_false(town.town.indoors(at, 0.9), "outdoors")
		var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		var room: CylinderShape3D = CylinderShape3D.new()
		room.radius = 0.9
		room.height = 1.0
		query.shape = room
		query.collision_mask = Layers.WORLD
		query.exclude = [(v.get_node("Body") as StaticBody3D).get_rid()]
		query.transform = Transform3D(Basis.IDENTITY, town.global_position + Vector3(at.x, maxf(y, 0.0) + 1.0, at.y))
		assert_true(town.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty(), "free ground")
		for e: DreamRoster.Entry in town.roster:
			assert_true(e.at.distance_to(at) >= 2.4, "apart from %s" % e.who)
		var flame: Vector3 = town.lights.candles.candles[v.candle_index].wick()
		assert_true(Vector2(flame.x - at.x, flame.z - at.y).length() < 1.2, "the candle in his hands: %s" % flame)
		assert_eq(v.line_keys(), [&"DREAM_TOWN_VIGILIO_1", &"DREAM_TOWN_VIGILIO_2", &"DREAM_TOWN_VIGILIO_3"] as Array[StringName])
		v.interactable.trigger(_main.player)
		await _frames(2)
		assert_eq(town.subtitle.text, tr(&"DREAM_TOWN_VIGILIO_1"))
		v.interactable.trigger(_main.player)
		await _frames(2)
		assert_eq(town.subtitle.text, tr(&"DREAM_TOWN_VIGILIO_2"))
		await _drop(town)


func test_at_five_everybody_is_awake_and_faces_the_cave() -> void:
	Game.kill_npc(&"amb_02", &"", 0)
	await _frames(3)
	var town: DreamTown = await _enter(5)
	var seen: Dictionary[StringName, bool] = {}
	var dead: int = 0
	for s: DreamSleeper in town.sleepers:
		var to_cave: Vector2 = (_tuning.cave_at - Vector2(s.position.x, s.position.z)).normalized()
		var face: Vector3 = s.global_basis.z
		if s.awake:
			dead += 1
			assert_eq(s.pose.act, DreamSleeperPose.Act.AWAKE)
			assert_true(s.follows)
			var well: Vector2 = -Vector2(s.position.x, s.position.z).normalized()
			assert_true(Vector2(face.x, face.z).dot(well) > 0.7, "the dead as before")
			s.watch(s.to_global(Vector3(8.0, 0.0, 9.0)), false, 10.0)
			assert_true(s.pose.turn > 0.5, "the dead follow")
			continue
		assert_eq(s.pose.act, DreamSleeperPose.Act.WATCH, String(s.actor_id))
		assert_true(Vector2(face.x, face.z).normalized().dot(to_cave) > 0.999, "%s faces the cave" % s.actor_id)
		for mi: Node in s.find_children("*", "MeshInstance3D", true, false):
			var skin: ShaderMaterial = (mi as MeshInstance3D).get_active_material(0) as ShaderMaterial
			assert_true(skin == null or skin.shader.resource_path != DreamSleeper.SHADER, "%s: eyes open" % s.actor_id)
		assert_eq(s.find_children("Spear", "MeshInstance3D", true, false).size(), 0, "nothing in the hand but the candle")
		s.watch(s.to_global(Vector3(3.0, 0.0, 2.0)), true, 10.0)
		assert_almost(s.pose.turn, 0.0, 0.001, "%s does not look round" % s.actor_id)
		assert_true(s.candle_index >= 0)
		var keys: Array[StringName] = s.line_keys()
		assert_true(String(keys[0]).begins_with("DREAM_TOWN_FIVE_"), str(keys))
		assert_ne(tr(keys[0]), String(keys[0]), "the words are there")
		assert_eq(keys.size(), s.lines + 1)
		assert_eq(keys[1], StringName("DREAM_%s_1" % s.id), "then their own")
		seen[keys[0]] = true
	assert_eq(dead, 1)
	assert_eq(seen.size(), 4, "all four common lines are said")
	var one: DreamSleeper = _living(town)[0]
	one.interactable.trigger(_main.player)
	await _frames(2)
	assert_eq(town.subtitle.text, tr(one.line_keys()[0]))
	one.interactable.trigger(_main.player)
	await _frames(2)
	assert_eq(town.subtitle.text, tr(one.line_keys()[1]))
	assert_true(town.mestema.follows and town.mestema.pose.act == DreamSleeperPose.Act.SIT, "Mestema as ever")
	# the right arm hangs, the left holds the candle
	await _frames(30)
	var smith: DreamSleeper = _living(town)[0]
	smith.advance(0.1, 1.0, town.lights.candles)
	assert_true(smith.pose.hand_r.y < 1.0 / smith.pose.size, "the right hand hangs: %s" % smith.pose.hand_r)
	assert_true(smith.pose.hand_l.y > smith.pose.hand_r.y + 0.08, "the candle is held up")


func test_leaving_leaves_nothing_of_the_shadow_behind() -> void:
	var nodes: int = _main.get_child_count()
	var connections: int = Settings.graphics_changed.get_connections().size()
	var town: DreamTown = await _enter(5)
	var wolf: WeakRef = weakref(town.shade.wolf)
	var crosses: WeakRef = weakref(town.shade.crosses)
	var vigilio: WeakRef = weakref(town.shade.vigilio)
	await _drop(town)
	assert_eq(_main.get_child_count(), nodes)
	assert_eq(Settings.graphics_changed.get_connections().size(), connections)
	assert_null(wolf.get_ref())
	assert_null(crosses.get_ref())
	assert_null(vigilio.get_ref())


func test_prewarming_loads_what_every_level_needs_and_keeps_the_sleepers() -> void:
	var town: DreamTown = (load(DreamTown.SCENE_PATH) as PackedScene).instantiate() as DreamTown
	town.prewarming = true
	Game.state.run.shadow_start = 5
	_main.add_child(town)
	assert_not_null(town.shade.wolf)
	assert_not_null(town.shade.crosses)
	assert_not_null(town.shade.vigilio)
	for s: DreamSleeper in town.sleepers:
		assert_false(s.eyes_open, "the lids' shader is compiled too")
	town.queue_free()
	await _frames(3)


func test_the_console_takes_a_shadow_level() -> void:
	var cmds: DebugCommands = DebugCommands.new(_tree)
	for bad: String in ["dream_town 7", "dream_town 0", "dream_town x"]:
		assert_true(cmds.run(bad)[0].begins_with("error"), bad)
	assert_false(cmds.run("dream_town 4")[0].begins_with("error"))
	await _frames(6)
	assert_eq(DreamTown.active(_tree).shade.level, 4)
	cmds.run("dream_town_skip")
	await _frames(6)


## Whether the player can walk from the well to within reach of `to` (town xz).
func _reached(town: DreamTown, to: Vector2) -> bool:
	var space: PhysicsDirectSpaceState3D = town.get_world_3d().direct_space_state
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.2
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = Layers.WORLD
	var start: Vector2i = Vector2i((Vector2(DreamTown.SPAWN.x, DreamTown.SPAWN.z) / 0.5).round())
	var seen: Dictionary[Vector2i, bool] = {start: true}
	var open: Array[Vector2i] = [start]
	var head: int = 0
	while head < open.size() and open.size() < 40000:
		var cell: Vector2i = open[head]
		head += 1
		if (Vector2(cell) * 0.5).distance_to(to) < 1.9:
			return true
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)] as Array[Vector2i]:
			var next: Vector2i = cell + step
			var p: Vector2 = Vector2(next) * 0.5
			if seen.has(next) or p.length() > 40.0:
				continue
			query.transform = Transform3D(Basis.IDENTITY, town.global_position + Vector3(p.x, maxf(town.town.ground_y(p.x, p.y), 0.0) + 1.0, p.y))
			if space.intersect_shape(query, 1).is_empty():
				seen[next] = true
				open.append(next)
	return false


func test_at_five_the_loud_owner_says_the_common_line_first_and_is_heard_at_the_last() -> void:
	var town: DreamTown = await _enter(5)
	var owner: DreamSleeper = null
	for s: DreamSleeper in town.sleepers:
		if town.loud != null and s.actor_id == town.loud.who:
			owner = s
	assert_not_null(owner, "somebody's house is loud")
	if owner == null:
		return
	var flag: StringName = StringName("dream_heard_" + String(owner.actor_id))
	var lines: int = DreamRoster.lines_of(town.loud.says)
	owner.interactable.trigger(_main.player)
	await _frames(2)
	assert_eq(town.subtitle.text, tr(owner.opening[0]))
	for i: int in range(lines):
		assert_false(Game.flag(flag), "not heard out yet")
		owner.interactable.trigger(_main.player)
		await _frames(2)
		assert_eq(town.subtitle.text, tr("DREAM_%s_%d" % [town.loud.says, i + 1]))
	assert_true(Game.flag(flag))


func test_the_dead_mestema_stands_silent_and_the_dead_vigilio_is_gone() -> void:
	Game.kill_npc(&"npc_madman", &"", 0)
	Game.kill_npc(&"npc_inquisitor", &"", 0)
	await _frames(3)
	var town: DreamTown = await _enter(4)
	assert_true(town.mestema.awake)
	assert_eq(town.mestema.pose.act, DreamSleeperPose.Act.AWAKE)
	assert_null(town.mestema.interactable, "nothing to use")
	for m: DreamCrowd.Member in town.crowd.members:
		assert_ne(m.sleeper.actor_id, &"npc_inquisitor")
