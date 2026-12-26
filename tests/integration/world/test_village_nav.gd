extends TestCase
## P3-103: the ground knows houses. The places of the village are exported and reachable, the routes between them cross no
## solid, and bodies walking the full world (houses, dressing, rocks, trunks) arrive. The schedules here are made by the
## test, so that every place is joined, whatever content/schedules holds.

const HOUSEHOLDS: Array[String] = ["house_1", "house_2", "house_3", "house_4", "house_5", "house_6", "house_7", "house_8",
		"square_row_1", "square_row_2", "square_row_3", "square_row_4", "square_row_5", "baker", "smith", "herbalist",
		"housekeeper", "priest_house", "rectory"]
const BODY_RADIUS: float = 0.32
const SWEEP_HEIGHT: float = 0.6      # middle of the swept capsule over the ground: it covers 0.1 to 1.1 m
const LIMIT_S: float = 150.0
## Walkers: from one place to another; the gate of the churchyard, the lanes, the smithy, the herb garden, the inn's front.
const WALKS: Array[Array] = [
	[&"plc_well", &"plc_churchyard"], [&"plc_churchyard", &"plc_market_1"], [&"plc_church_door", &"plc_watch_church"],
	[&"plc_home_house_1", &"plc_churchyard"], [&"plc_home_house_2", &"plc_well"], [&"plc_home_house_3", &"plc_forge_work"],
	[&"plc_home_house_4", &"plc_market_3"], [&"plc_home_house_5", &"plc_watch_inn"], [&"plc_home_house_7", &"plc_herb_garden_1"],
	[&"plc_home_house_8", &"plc_market_4"], [&"plc_home_rectory", &"plc_talk_3a"], [&"plc_home_baker", &"plc_talk_1b"],
	[&"plc_home_priest_house", &"plc_field_1"], [&"plc_home_herbalist", &"plc_bakery_front"],
	[&"plc_watch_gate", &"plc_watch_square"], [&"plc_home_square_row_2", &"plc_field_3"]]
## Past the trunk a walker stuck to (P3-103: at 36.2, 429.1), from four sides.
const WOOD_WALKS: Array[Array] = [[Vector2(36, 445), Vector2(36, 414)], [Vector2(37, 415), Vector2(35, 444)],
		[Vector2(22, 429), Vector2(52, 429)], [Vector2(50, 430), Vector2(21, 428)]]


class WalkBrain extends Brain:
	var goal: Vector3 = Vector3.ZERO
	var arrived: bool = false

	func tick(_delta: float) -> void:
		var d: Vector3 = goal - actor.global_position
		if Vector2(d.x, d.z).length() < 1.5:
			arrived = true
		if not arrived:
			actor.go_to(goal, arch.walk_speed)


var _world: Node3D
var _probe: NavProbe


## before_each is not awaited by the runner, so each test awaits this itself.
func _setup_world() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	Game.new_game(97)
	_world = (load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene).instantiate() as Node3D
	tree.root.add_child(_world)
	_probe = NavProbe.new(_world, HeightField.shared())
	await _probe.settle(tree)


func after_each() -> void:
	if _world != null:
		_world.queue_free()
		_world = null


func _ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for h: String in HOUSEHOLDS:
		out.append(StringName("plc_home_" + h))
	for id: String in ["inn_common", "inn_counter", "well", "forge_work", "bakery_front", "churchyard", "church_door",
			"watch_gate", "watch_square", "watch_church", "watch_inn", "herb_garden_1", "herb_garden_2"]:
		out.append(StringName("plc_" + id))
	for i: int in range(1, 6):
		if i < 5:
			out.append(StringName("plc_market_%d" % i))
			out.append(StringName("plc_field_%d" % i))
	for i: int in range(1, 7):
		out.append(StringName("plc_talk_%da" % i))
		out.append(StringName("plc_talk_%db" % i))
	return out


## One schedule that visits every place in turn and sleeps at the first: all homes, all legs.
func _schedule() -> ScheduleDef:
	var schedule: ScheduleDef = ScheduleDef.new()
	schedule.id = &"sch_every_place"
	var ids: Array[StringName] = _ids()
	for i: int in range(ids.size()):
		var e: ScheduleEntry = ScheduleEntry.new()
		e.from_hour = 24.0 * float(i) / float(ids.size())
		e.activity = ScheduleRules.ACTIVITY_SLEEP if i == 0 else &"work"
		e.place_id = ids[i]
		schedule.entries.append(e)
	return schedule


func test_every_place_is_there_and_reached_from_the_well() -> void:
	await _setup_world()
	var well: Vector3 = Content.place(&"plc_well").outside
	for id: StringName in _ids():
		assert_true(Content.has_def(id), "%s is exported" % id)
		if not Content.has_def(id):
			continue
		var place: PlaceDef = Content.place(id)
		assert_true(_probe.on_mesh(place.outside), "%s: its ground is on the mesh" % id)
		assert_true(id == &"plc_well" or not _probe.path(well, place.outside).is_empty(), "%s: reached from the well" % id)
		assert_eq(_probe.solid_at(place.position), "", "%s: nothing solid where one stands" % id)
	for n: int in range(1, 7):
		var a: PlaceDef = Content.place(StringName("plc_talk_%da" % n))
		var b: PlaceDef = Content.place(StringName("plc_talk_%db" % n))
		var apart: float = a.position.distance_to(b.position)
		assert_true(apart >= 1.2 and apart <= 1.5, "talk %d: %.2f m apart" % [n, apart])
		var ahead: Vector3 = Vector3(-sin(a.facing), 0.0, -cos(a.facing))
		assert_true(ahead.dot((b.position - a.position).normalized()) > 0.95, "talk %d: a faces b" % n)


func test_the_pairs_of_a_schedule_go_round_midnight_and_home() -> void:
	var schedule: ScheduleDef = ScheduleDef.new()
	for row: Array in [[6.0, &"work", &"plc_b"], [12.0, &"eat", &"plc_c"], [14.0, &"work", &"plc_d"], [21.0, &"sleep", &"plc_a"]]:
		var e: ScheduleEntry = ScheduleEntry.new()
		e.from_hour = row[0]
		e.activity = row[1]
		e.place_id = row[2]
		schedule.entries.append(e)
	var keys: Array[String] = []
	for pair: PackedStringArray in BakeRoutes.pairs([schedule]):
		keys.append("|".join(pair))
	assert_eq(keys, ["plc_a|plc_b", "plc_a|plc_c", "plc_a|plc_d", "plc_b|plc_c", "plc_c|plc_d"] as Array[String], "pairs")


func test_no_route_crosses_a_solid() -> void:
	await _setup_world()
	var baker: BakeRoutes = BakeRoutes.new()
	var wanted: Array[PackedStringArray] = BakeRoutes.pairs([_schedule()])
	var routes: VillageRoutes = baker.build(_world, _probe, BakeRoutes.load_places(), wanted)
	assert_eq(baker.errors, [] as Array[String], "every route gets there")
	baker.free()
	assert_eq(routes.paths.size(), wanted.size(), "a route for every pair")
	var terrain: Array[RID] = []
	for n: Node in _world.get_node("Chunks").find_children("*", "StaticBody3D", true, false):
		terrain.append((n as StaticBody3D).get_rid())
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS
	capsule.height = 1.0
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = Layers.WORLD
	query.exclude = terrain
	var space: PhysicsDirectSpaceState3D = _world.get_world_3d().direct_space_state
	var crossed: PackedStringArray = PackedStringArray()
	var segments: int = 0
	for pair: PackedStringArray in wanted:
		var points: PackedVector3Array = routes.points(StringName(pair[0]), StringName(pair[1]))
		assert_true(points[0].distance_to(Content.place(StringName(pair[0])).position) < 0.1, "%s starts at its place" % pair[0])
		assert_true(points[points.size() - 1].distance_to(Content.place(StringName(pair[1])).position) < 0.1, "%s ends at its place" % pair[1])
		for i: int in range(1, points.size()):
			segments += 1
			query.transform = Transform3D(Basis.IDENTITY, points[i - 1] + Vector3.UP * SWEEP_HEIGHT)
			query.motion = points[i] - points[i - 1]
			var hit: bool = not space.intersect_shape(query, 1).is_empty()
			if not hit:
				hit = space.cast_motion(query)[0] < 1.0
			if hit:
				crossed.append("%s-%s at %s" % [pair[0], pair[1], points[i - 1]])
				break
	print("[NAV] routes=%d segments=%d crossing=%d" % [wanted.size(), segments, crossed.size()])
	assert_eq(crossed.size(), 0, "no route crosses a solid: %s" % ", ".join(crossed))
	var a: StringName = StringName(wanted[0][0])
	var b: StringName = StringName(wanted[0][1])
	var back: PackedVector3Array = routes.points(b, a)
	back.reverse()
	assert_eq(back, routes.points(a, b), "the other direction is the same way turned over")
	assert_true(routes.length(a, b) > 0.0 and routes.length(a, b) == routes.length(b, a), "one length for both directions")
	assert_eq(routes.length(a, a), 0.0, "no way from a place to itself")


func test_bodies_walk_the_village_and_the_wood() -> void:
	await _setup_world()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var walkers: Array[WalkBrain] = []
	for walk: Array in WALKS:
		var from_id: StringName = walk[0]
		var to_id: StringName = walk[1]
		walkers.append(_walker(Content.place(from_id).outside, Content.place(to_id).outside))
	for walk: Array in WOOD_WALKS:
		var from: Vector2 = walk[0]
		var to: Vector2 = walk[1]
		var start: Vector3 = NavigationServer3D.map_get_closest_point(_probe.map, _probe.ground(from.x, from.y))
		var goal: Vector3 = NavigationServer3D.map_get_closest_point(_probe.map, _probe.ground(to.x, to.y))
		walkers.append(_walker(_probe.ground(start.x, start.z), _probe.ground(goal.x, goal.z)))
	for i: int in range(int(LIMIT_S * 60.0)):
		await tree.physics_frame
		if walkers.all(func(w: WalkBrain) -> bool: return w.arrived):
			break
	var there: int = 0
	var left: PackedStringArray = PackedStringArray()
	for w: WalkBrain in walkers:
		if w.arrived:
			there += 1
		else:
			var at: Vector3 = w.actor.global_position
			left.append("(%.1f, %.1f) for (%.1f, %.1f)" % [at.x, at.z, w.goal.x, w.goal.z])
	print("[NAV] village walkers arrived=%d of %d left: %s" % [there, walkers.size(), ", ".join(left)])
	assert_eq(there, walkers.size(), "every body arrives; left: %s" % ", ".join(left))


func _walker(from: Vector3, to: Vector3) -> WalkBrain:
	var body: CombatActor = EnemySpawner.spawn(_world, &"en_villager", from + Vector3.UP * 0.1)
	var brain: WalkBrain = WalkBrain.new()
	brain.setup(body)
	brain.goal = to
	body.brain = brain
	return brain
