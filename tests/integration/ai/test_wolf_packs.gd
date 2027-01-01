extends TestCase
## NIGHT-W: the wolf packs in chunks of the built valley (the crossroads south of the village): the howl first, bodies only
## out of view, the hunt, the ends of a chase, the dead and the refill, the ambush.

const CHUNK_IX: Array[int] = [7, 8, 9, 10]
const CHUNK_IZ: Array[int] = [9, 10, 11, 12]
const START: Vector2 = Vector2(0.0, 200.0)
const PACK_AT: Vector2 = Vector2(65.0, 205.0)


## An ambush that has begun its tell.
class Ambush:
	extends WaveDirector

	func _ready() -> void:
		add_to_group(WaveDirector.GROUP)
		set_process(false)
		set_physics_process(false)


var tree: SceneTree
var world: Node3D
var player: Player
var packs: WolfPacks
var howls: Array[int] = []            # physics frames
var placed: Array[CombatActor] = []
var placed_at: Array[int] = []
var reasons: Array[StringName] = []
var nearest_well: float = INF
var _weather: WeatherSystem


func after_each() -> void:
	ProjectilePool.reset()
	Clock.reset_to_start()
	if world != null:
		world.queue_free()
		world = null
	var coord: Node = tree.get_first_node_in_group(AttackCoordinator.GROUP) if tree != null else null
	if coord != null:
		coord.remove_from_group(AttackCoordinator.GROUP)
		coord.queue_free()


func _world(seed_value: int = 5) -> void:
	tree = Engine.get_main_loop() as SceneTree
	Game.new_game(seed_value)
	Clock.reset_to_start()
	Clock.set_hour(23.0)
	Game.state.time.weather = Enums.Weather.CLEAR
	Game.state.miclet.opening_over = true
	Soul.debug_set_shadow(1)
	world = Node3D.new()
	tree.root.add_child(world)
	for ix: int in CHUNK_IX:
		for iz: int in CHUNK_IZ:
			var chunk: Node3D = (load(TerrainConsts.CHUNK_DIR + TerrainConsts.chunk_name(ix, iz) + ".tscn") as PackedScene).instantiate() as Node3D
			chunk.position = TerrainConsts.chunk_origin(ix, iz)
			world.add_child(chunk)
	TerrainConsts.tune_nav_map(tree.root.world_3d)
	var map: RID = tree.root.world_3d.navigation_map
	NavigationServer3D.map_set_use_async_iterations(map, false)
	for i: int in range(600):
		NavigationServer3D.map_force_update(map)
		await tree.physics_frame
		var at: Vector3 = _on_ground(PACK_AT)
		if NavigationServer3D.map_get_closest_point(map, at).distance_to(at) < 1.5:
			break
	player = (load(CombatArena.PLAYER_SCENE) as PackedScene).instantiate() as Player
	world.add_child(player)
	player.combat.set_loadout(CombatArena.loadout(), 0)
	_put_player(START, PACK_AT, true)
	player.set_lantern_lit(false)
	AttackCoordinator.of(player).reset()
	howls = []
	placed = []
	placed_at = []
	reasons = []
	nearest_well = INF
	await _frames(5)
	packs = WolfPacks.make(world, player)
	packs.howled.connect(func(_i: int, _at: Vector3) -> void: howls.append(Engine.get_physics_frames()))
	packs.body_placed.connect(_on_placed)
	packs.sent_away.connect(func(_i: int, reason: StringName) -> void: reasons.append(reason))
	packs._bind()
	packs.state[0]["wolves"] = 0                            # one pack is enough here
	WolfPackRules.set_place(packs.state[1], PACK_AT)
	packs.state[1]["way"] = 2


func _on_placed(w: CombatActor) -> void:
	placed.append(w)
	placed_at.append(Engine.get_physics_frames())
	var feet: Vector3 = w.global_position
	var flat: float = Vector2(feet.x - player.global_position.x, feet.z - player.global_position.z).length()
	assert_true(flat >= packs.tuning.body_min_m - 0.1, "appeared %.1f m from the player" % flat)
	assert_false(_seen(feet), "appeared in view at %s" % feet)
	assert_false(howls.is_empty(), "no howl before the first body")


## Seen by the eye, by the camera's own frustum and a ray of its own.
func _seen(feet: Vector3) -> bool:
	var cam: Camera3D = player.camera
	var at: Vector3 = feet + Vector3(0.0, 0.7, 0.0)
	if not cam.is_position_in_frustum(at):
		return false
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(cam.global_position, at, Layers.WORLD)
	return world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _on_ground(at: Vector2) -> Vector3:
	return Vector3(at.x, HeightField.shared().height_at(at.x, at.y), at.y)


func _put_player(at: Vector2, look_at: Vector2, away: bool = false) -> void:
	player.global_position = _on_ground(at) + Vector3(0.0, 0.1, 0.0)
	player.velocity = Vector3.ZERO
	var to: Vector2 = (look_at - at) * (-1.0 if away else 1.0)
	player.set_look(atan2(-to.x, -to.y), 0.0)
	player.feed(PlayerCommand.new())


## Frames pass; the player is kept alive and the nearest any living wolf comes to the well is noted.
func _frames(n: int, until: Callable = Callable()) -> bool:
	for i: int in range(n):
		await tree.physics_frame
		if i % 30 == 0:
			Game.set_wounds(0, 0.0)
		for w: CombatActor in placed:
			if is_instance_valid(w) and w.is_alive() and w.is_inside_tree():
				nearest_well = minf(nearest_well, Vector2(w.global_position.x, w.global_position.z).length())
		if until.is_valid() and until.call():
			return true
	return false


func _size() -> int:
	return WolfPackRules.wolves(packs.state[1])


func _full_pack() -> bool:
	return packs.packs[1].bodies.size() == _size()


func test_it_howls_first_and_gets_bodies_one_a_tick_out_of_view() -> void:
	await _world()
	assert_true(await _frames(900, _full_pack), "%d bodies of %d" % [packs.packs[1].bodies.size(), _size()])
	assert_eq(howls.size(), 1, "one howl")
	assert_true(placed_at[0] - howls[0] >= int(packs.tuning.howl_lead_s * 60.0) - 2, "the howl goes first")
	for i: int in range(1, placed_at.size()):
		assert_true(placed_at[i] > placed_at[i - 1], "one a tick")
	assert_eq(packs.subtitle_log, [&"SUB_WOLF_HOWL"] as Array[StringName])
	assert_ne(tr("SUB_WOLF_HOWL"), "SUB_WOLF_HOWL", "the line is in the text")
	assert_true(packs.has_bodies() and not packs.is_hunting())


func test_calm_they_walk_together_spread_out() -> void:
	await _world()
	await _frames(900, _full_pack)
	var from: Array[Vector3] = []
	for w: CombatActor in placed:
		from.append(w.global_position)
	await _frames(60 * 25)
	var moved: float = 0.0
	var apart: float = 0.0
	var nearest: float = INF
	for i: int in range(placed.size()):
		moved += from[i].distance_to(placed[i].global_position) / placed.size()
		assert_true(placed[i].brain.state == Brain.S.IDLE, "calm: %s" % placed[i].brain.state_name())
		for j: int in range(i + 1, placed.size()):
			var d: float = placed[i].global_position.distance_to(placed[j].global_position)
			apart = maxf(apart, d)
			nearest = minf(nearest, d)
	assert_true(moved > 6.0, "they go: %.1f m" % moved)
	assert_true(apart < 30.0 and nearest > 0.7, "together %.1f, apart %.1f" % [apart, nearest])
	assert_true(nearest_well >= 130.0)


func test_one_notices_and_the_pack_hunts_and_bites() -> void:
	await _world()
	await _frames(900, _full_pack)
	var w: CombatActor = placed[0]
	var at: Vector2 = Vector2(w.global_position.x, w.global_position.z)
	_put_player(at + Vector2(-9.0, 0.0), at)                  # within its smell
	assert_true(await _frames(600, packs.is_hunting), "it notices by itself")
	var bit: Callable = func() -> bool:
		return placed.any(func(o: CombatActor) -> bool: return o.attacks_landed > 0)
	assert_true(await _frames(60 * 30, bit), "no bite in 30 s")
	for o: CombatActor in placed:
		assert_true(o.brain.state != Brain.S.IDLE, "the whole pack: %s" % o.brain.state_name())


func _hunt_at(at: Vector2) -> void:
	await _frames(900, _full_pack)
	_put_player(at, PACK_AT)
	for w: CombatActor in placed:
		w.aggro()
	assert_true(await _frames(120, packs.is_hunting), "hunting")


func test_the_chase_ends_at_the_village_edge_and_they_go_out_of_sight() -> void:
	await _world()
	await _hunt_at(Vector2(20.0, 180.0))
	await _frames(120)
	_put_player(Vector2(0.0, 133.0), Vector2(0.0, 0.0))      # at the edge, looking in: the pack is behind him
	await _frames(60)
	assert_eq(reasons, [&"village"] as Array[StringName])
	assert_false(packs.is_hunting())
	var gone: Callable = func() -> bool: return not packs.has_bodies()
	assert_true(await _frames(60 * 40, gone), "%d still there" % packs.packs[1].bodies.size())
	assert_true(nearest_well >= 130.0, "%.1f m from the well" % nearest_well)
	assert_true(player.wounds == null or not player.wounds.dead)


func test_a_roof_ends_the_chase_and_no_bodies_come_to_it() -> void:
	await _world()
	_weather = WeatherSystem.new()
	_weather.follow_tree = false
	_weather.follow_clock = false
	for other: Node in tree.get_nodes_in_group(WeatherSystem.GROUP):
		other.remove_from_group(WeatherSystem.GROUP)
	world.add_child(_weather)
	await _hunt_at(Vector2(20.0, 180.0))
	_weather.set(&"_indoors", true)
	await _frames(60)
	assert_eq(reasons, [&"indoors"] as Array[StringName])
	assert_eq(packs.blocker(), &"indoors")


func test_dawn_sends_them_off_and_nothing_comes_by_day() -> void:
	await _world()
	await _frames(900, _full_pack)
	Clock.set_hour(5.01)
	await _frames(30)
	assert_eq(reasons, [&"dawn"] as Array[StringName])
	var gone: Callable = func() -> bool: return not packs.has_bodies()
	assert_true(await _frames(60 * 40, gone), "gone")
	var had: int = placed.size()
	packs.packs[1].rest_s = 0.0
	await _frames(600)
	assert_eq(placed.size(), had)


func test_an_ambush_sends_a_calm_pack_away_and_holds_the_others_back() -> void:
	await _world()
	await _frames(900, _full_pack)
	world.add_child(Ambush.new())
	await _frames(30)
	assert_eq(reasons, [&"ambush"] as Array[StringName])
	assert_eq(packs.blocker(), &"ambush")


func test_the_dead_stay_dead_and_the_pack_is_full_again_after_three_nights() -> void:
	await _world()
	await _frames(900, _full_pack)
	var full: int = _size()
	var day: int = Game.state.time.day
	placed[0].die(null, null, &"player")
	await _frames(5)
	assert_eq(_size(), full - 1)
	for night: int in range(1, 3):
		Game.state.time.day = day + night
		await _frames(40)
		assert_eq(_size(), full - 1, "night %d" % night)
	Game.state.time.day = day + 3
	await _frames(40)
	assert_eq(_size(), full)


func test_struck_from_out_of_sight_the_pack_answers() -> void:
	await _world()
	await _frames(900, _full_pack)
	var w: CombatActor = placed[0]
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.kind = Enums.MoveKind.LIGHT
	info.damage = 3.0
	info.part = Enums.BodyPart.TORSO
	info.point = w.chest()
	EnemyHit.land(info, w, player, w.rules)
	await _frames(60)
	assert_true(packs.is_hunting())
	var d0: float = w.distance_to_target()
	await _frames(240)
	assert_true(w.distance_to_target() < d0 - 8.0, "it comes: %.1f to %.1f" % [d0, w.distance_to_target()])


func test_seeded_alike_twice() -> void:
	var seen: Array[PackedVector3Array] = []
	for go: int in range(2):
		await _world(9)
		await _frames(900, _full_pack)
		var at: PackedVector3Array = PackedVector3Array()
		for w: CombatActor in placed:
			at.append(w.global_position.snapped(Vector3.ONE * 0.1))
		seen.append(at)
		after_each()
		await _frames(3)
	assert_eq(seen[0], seen[1])


func test_far_from_the_player_it_costs_next_to_nothing() -> void:
	await _world()
	_put_player(Vector2(-55.0, 135.0), Vector2.ZERO)
	for e: Dictionary in packs.state:
		e["wolves"] = 4
	WolfPackRules.set_place(packs.state[0], Vector2(170.0, -60.0))
	WolfPackRules.set_place(packs.state[1], Vector2(190.0, 214.0))
	packs.state[1]["way"] = 6
	packs.active_usec = 0
	packs.steps = 0
	var began: int = Engine.get_physics_frames()
	await _frames(1200)
	var per_tick: float = packs.active_usec / 1000.0 / float(Engine.get_physics_frames() - began)
	assert_false(packs.has_bodies())
	assert_false(packs.is_physics_processing(), "only the timer runs")
	print("[MEASURE] wolf_packs far: %.5f ms a tick on average, %.4f ms a look, %d looks in 1200 ticks" % [
			per_tick, packs.active_usec / 1000.0 / float(maxi(packs.steps, 1)), packs.steps])
	assert_true(per_tick < 0.05, "%.4f ms" % per_tick)


## Every way point of both packs is on the built valley's navigation mesh, and the ways between them stay out of the village.
func test_the_ways_are_on_the_navigation_mesh() -> void:
	tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	world = Node3D.new()
	tree.root.add_child(world)
	for key: Vector2i in TerrainConsts.slice_chunks():
		var region: NavigationRegion3D = NavigationRegion3D.new()
		region.navigation_mesh = load(TerrainConsts.CHUNK_DIR + TerrainConsts.chunk_name(key.x, key.y) + "_nav.res") as NavigationMesh
		region.position = TerrainConsts.chunk_origin(key.x, key.y)
		world.add_child(region)
	TerrainConsts.tune_nav_map(tree.root.world_3d)
	var map: RID = tree.root.world_3d.navigation_map
	NavigationServer3D.map_set_use_async_iterations(map, false)
	for i: int in range(20):
		NavigationServer3D.map_force_update(map)
		await tree.physics_frame
	var t: WolfPackTuning = load(WolfPackTuning.PATH) as WolfPackTuning
	for loop: PackedVector2Array in t.territories:
		for i: int in range(loop.size()):
			var a: Vector3 = _on_ground(loop[i])
			var b: Vector3 = _on_ground(loop[(i + 1) % loop.size()])
			assert_true(NavigationServer3D.map_get_closest_point(map, a).distance_to(a) < 2.0,
					"%s is %.1f off the mesh" % [loop[i], NavigationServer3D.map_get_closest_point(map, a).distance_to(a)])
			var path: PackedVector3Array = NavProbe.whole_path(map, a, b)
			assert_true(path.size() > 1 and path[path.size() - 1].distance_to(b) < 3.0, "no way %s to %s" % [loop[i], loop[(i + 1) % loop.size()]])
			for p: Vector3 in path:
				assert_true(Vector2(p.x, p.z).length() >= t.never_near_m, "the way %s passes %.1f m from the well" % [loop[i], Vector2(p.x, p.z).length()])


func test_a_rites_hush_holds_the_pack_at_the_edge_of_sight() -> void:
	await _world()
	await _frames(900, _full_pack)
	var w: CombatActor = placed[0]
	var at: Vector2 = Vector2(w.global_position.x, w.global_position.z)
	_put_player(at + Vector2(-14.0, 0.0), at)
	var howled_before: int = howls.size()
	Rites.begin_hush()
	await _frames(60 * 25)
	assert_false(packs.is_hunting(), "nobody hunts")
	for o: CombatActor in packs.packs[1].bodies:
		var d: float = o.global_position.distance_to(player.global_position)
		assert_true(d > 30.0 and d < 65.0, "%.0f m off" % d)
		assert_eq(o.attacks_landed, 0)
	assert_true(howls.size() > howled_before, "and it howls")
	var miclet: MicletDirector = MicletDirector.make(world, player)
	miclet.ask_to_stand(player.global_position, 30.0, 0.5)
	assert_false(miclet.player_view().blocked, "far wolves do not keep the grey wolf away")
	var near: CombatActor = packs.packs[1].bodies[0]
	near.global_position = _on_ground(Vector2(player.global_position.x + 10.0, player.global_position.z))
	assert_true(miclet.player_view().blocked, "a near one does")
	miclet.queue_free()
	Rites.botch(Rites.SMALL_HOURS, player.global_position)
	await _frames(30)
	for o: CombatActor in packs.packs[1].bodies:
		assert_false((o.brain as PackWolfBrain).holding, "let go when the rite is over")


func test_a_wolf_already_at_him_goes_on_through_a_hush() -> void:
	await _world()
	await _frames(900, _full_pack)
	var w: CombatActor = placed[0]
	var at: Vector2 = Vector2(w.global_position.x, w.global_position.z)
	_put_player(at + Vector2(-5.0, 0.0), at)
	for o: CombatActor in placed:
		o.aggro()
	assert_true(await _frames(120, packs.is_hunting), "hunting")
	Rites.begin_hush()
	await _frames(60)
	assert_true(packs.is_hunting(), "who already fights him goes on")
