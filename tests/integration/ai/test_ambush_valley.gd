extends TestCase
## M3-27: a night ambush on the valley's real ground (ValleyGround): where bodies are set, the two ways a wave ends (fought out,
## dissolved), and the weather under its fog. The built valley, at night.

const SPOTS_WANTED: int = 1000
const HOLY: Array[Vector2] = [Vector2(0.0, -38.0), Vector2(36.0, -44.0)]
const HOLY_M: float = 30.0
const SUB_STEP: int = 30


## The valley's ground with eyes the test turns: `eye_on` is a spot the player looks at, `everywhere` that he sees it all.
## Ground that answers only once it is opened, as while the chunks stream in.
class LateGround extends ValleyGround:
	var open: bool = false

	func ready() -> bool:
		return open and super.ready()


class Watched:
	extends ValleyGround
	var eye_on: Vector3 = Vector3.INF
	var everywhere: bool = false

	func unseen(_space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
		return not everywhere and p.distance_to(eye_on) > 1.0

var tree: SceneTree
var world: Node3D
var arena: Node3D
var player: Player
var probe: NavProbe
var space: PhysicsDirectSpaceState3D
var zones: Array[CollisionShape3D] = []


func _set_up(seed_value: int) -> void:
	tree = Engine.get_main_loop() as SceneTree
	_tear_down()
	Game.new_game(seed_value)
	world = (load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene).instantiate() as Node3D
	tree.root.add_child(world)
	probe = NavProbe.new(world, HeightField.shared())
	await probe.settle(tree)
	Clock.set_hour(23.0)
	arena = Node3D.new()
	arena.name = "Ambushes"
	world.add_child(arena)
	player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Player
	world.add_child(player)
	await _frames(3)
	space = world.get_world_3d().direct_space_state
	zones.clear()
	for n: Node in world.find_children("*", "Area3D", true, false):
		if n is IndoorZone:
			for c: Node in n.get_children():
				if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
					zones.append(c as CollisionShape3D)


func after_each() -> void:
	_tear_down()


func _tear_down() -> void:
	ProjectilePool.reset()
	if world != null:
		world.queue_free()
		world = null
	var coord: Node = tree.get_first_node_in_group(AttackCoordinator.GROUP) if tree != null else null
	if coord != null:
		coord.remove_from_group(AttackCoordinator.GROUP)
		coord.queue_free()


func _frames(n: int) -> void:
	for i: int in range(n):
		await tree.physics_frame


func _put_player(at: Vector3, yaw: float) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.set_look(yaw, 0.0)
	player.feed(PlayerCommand.new())


func _valley(d: WaveDirector) -> void:
	d.ground = ValleyGround.new()
	d.subtitle_host = arena


## A wave that is only planned: its queries answer, nothing ticks.
func _planner(type_id: StringName) -> WaveDirector:
	var d: WaveDirector = WaveDirector.start(arena, player, 1.0, type_id, _valley)
	d.process_mode = Node.PROCESS_MODE_DISABLED
	return d


## What is wrong with a body standing at `at` while the player is at `to`, asked without the ground that chose it; "" when nothing is.
func _fault(at: Vector3, to: Vector3) -> String:
	var h: float = HeightField.shared().height_at(at.x, at.z)
	if absf(at.y - h) > 0.15:
		return "off the ground by %.2f" % (at.y - h)
	for c: Vector2 in HOLY:
		if Vector2(at.x, at.z).distance_to(c) <= HOLY_M:
			return "consecrated"
	var light: float = LightProbeSampler.lamps_at(at, world)
	if light >= (load(NightTuning.PATH) as NightTuning).lamp_lit_min:
		return "in bright lamp light %.2f" % light
	for z: CollisionShape3D in zones:
		var half: Vector3 = (z.shape as BoxShape3D).size * 0.5
		var local: Vector3 = z.global_transform.affine_inverse() * (at + Vector3.UP)
		if absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z:
			return "indoors"
	var down: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, h + 40.0, at.z), Vector3(at.x, h - 1.0, at.z), Layers.WORLD))
	if down.is_empty():
		return "no ground"
	var under: Vector3 = down["position"]
	if absf(under.y - h) > 0.15:
		return "under a roof, on a house or on a rock"
	var solid: String = probe.solid_at(at)
	if solid != "":
		return "in %s" % solid
	var goal: Vector3 = NavigationServer3D.map_get_closest_point(probe.map, to)
	var path: PackedVector3Array = NavigationServer3D.map_get_path(probe.map, at, goal, true)
	if path.is_empty() or path[path.size() - 1].distance_to(goal) > 1.5 or Vector2(path[0].x - at.x, path[0].z - at.z).length() > 1.5:
		return "no way to the player"
	return ""


## Player places spread over the built valley: good ground, so that he could be attacked there.
func _places(rng: RandomNumberGenerator, ground: AmbushGround, count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var cols: int = 6
	var r: Rect2 = MicletGround.SLICE
	var tries: int = 0
	while out.size() < count and tries < count * 60:
		var cell: int = tries % (cols * cols)
		tries += 1
		@warning_ignore("integer_division")
		var corner: Vector2 = r.position + Vector2(cell % cols, cell / cols) * r.size / float(cols)
		var xz: Vector2 = corner + Vector2(rng.randf(), rng.randf()) * r.size / float(cols)
		var at: Vector3 = ground.ground_at(space, Vector3(xz.x, 0.0, xz.y))
		if at != Vector3.INF:
			out.append(at)
	return out


func test_a_thousand_spawn_spots_are_good_ground() -> void:
	await _set_up(5101)
	var began: int = Time.get_ticks_msec()
	var spots: int = 0
	var none: int = 0
	var faults: Dictionary[String, int] = {}
	var first: PackedStringArray = PackedStringArray()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5101
	_put_player(Vector3(0.0, HeightField.shared().height_at(0.0, 30.0) + 0.05, 30.0), 0.0)
	var types: Array[StringName] = [WaveDirector.TYPE_BRIGANDS, WaveDirector.TYPE_REVIVED, WaveDirector.TYPE_STRUCK]
	var planners: Array[WaveDirector] = []
	var d: WaveDirector = _planner(types[0])
	planners.append(d)
	var places: Array[Vector3] = _places(rng, d.ground, 400)
	var i: int = 0
	var regions: Dictionary[Vector2i, bool] = {}
	while spots < SPOTS_WANTED and i < places.size() and Time.get_ticks_msec() - began < 50000:
		var at: Vector3 = places[i]
		d.type = d.tuning.type_def(types[i % types.size()])
		i += 1
		_put_player(at, rng.randf() * TAU)
		var far: Array[Vector3] = d._pick_gates(2)
		for gate: Vector3 in d._pick_ring_gates(far, false):
			if gate == Vector3.INF:
				none += 1
				continue
			var cluster: Array[Vector3] = d._cluster(gate, 8)
			for spot: Vector3 in cluster:
				spots += 1
				regions[Vector2i(floori(spot.x / 64.0), floori(spot.z / 64.0))] = true
				var wrong: String = _fault(spot, at)
				if wrong != "":
					var key: String = wrong.get_slice(" /", 0)
					faults[key] = faults.get(key, 0) + 1
					if first.size() < 8:
						first.append("%s at %s player %s" % [wrong, spot, at])
	print("[AMBUSH] spots=%d places=%d no_gate=%d chunks=%d faults=%s ms=%d" % [spots, i, none, regions.size(), faults, Time.get_ticks_msec() - began])
	assert_true(spots >= SPOTS_WANTED, "%d spots" % spots)
	assert_true(regions.size() >= 20, "spread over %d chunks" % regions.size())
	assert_true(faults.is_empty(), "%s: %s" % [faults, "; ".join(first)])


## A slope of 9 to 22 degrees among trunks, away from lamps.
func _slope_among_trees(ground: AmbushGround) -> Vector3:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 77
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = 14.0
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = Layers.WORLD
	for i: int in range(4000):
		var r: Rect2 = MicletGround.SLICE.grow(-45.0)
		var x: float = rng.randf_range(r.position.x, r.end.x)
		var z: float = rng.randf_range(r.position.y, r.end.y)
		var slope: float = ValleyGround.slope_deg(x, z)
		if slope < 9.0 or slope > 22.0 or Vector2(x, z).length() < 90.0:
			continue
		var at: Vector3 = ground.ground_at(space, Vector3(x, 0.0, z))
		if at == Vector3.INF or ground.lit(at):
			continue
		q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 3.0)
		var trunks: int = 0
		for hit: Dictionary in space.intersect_shape(q, 32):
			var body: Node = hit["collider"]
			if body.name.begins_with("Trunks"):
				trunks += 1
		if trunks > 0:
			return at
	return Vector3.INF


## Starts a wave of `type_id` on a slope between trees.
func _wave(type_id: StringName, scale: float) -> WaveDirector:
	AmbushReveal.mark_all_seen()
	var scratch: WaveDirector = _planner(type_id)
	var at: Vector3 = _slope_among_trees(scratch.ground)
	scratch.dismiss()
	assert_true(at != Vector3.INF, "a slope among trees")
	_put_player(at, 0.3)
	await _frames(2)
	var d: WaveDirector = WaveDirector.start(arena, player, scale, type_id, _valley)
	print("[AMBUSH] %s at %s slope %.0f" % [type_id, at, ValleyGround.slope_deg(at.x, at.z)])
	return d


## Lethal hits until the wave is over; every body's starting place is checked.
func _fight_out(d: WaveDirector) -> void:
	var cleared: Array[bool] = [false]
	d.cleared.connect(func() -> void: cleared[0] = true)
	var faults: PackedStringArray = PackedStringArray()
	d.burst_spawned.connect(func(_i: int, made: Array[CombatActor]) -> void:
		var a: CombatActor = made[made.size() - 1]
		var wrong: String = _fault(Vector3(a.global_position.x, HeightField.shared().height_at(a.global_position.x, a.global_position.z) + 0.05,
				a.global_position.z), player.global_position)
		if wrong != "":
			faults.append(wrong))
	for i: int in range(60 * 90 / SUB_STEP):
		await _frames(SUB_STEP)
		for a: CombatActor in d.actors:
			if is_instance_valid(a) and a.is_alive():
				var h: float = a.global_position.y - HeightField.shared().height_at(a.global_position.x, a.global_position.z)
				assert_true(h > -0.6 and h < 1.5, "%s on the ground (%.2f)" % [a.actor_id, h])
				if not a.is_rising():
					a.die(null)
		if d.is_over():
			break
	assert_true(cleared[0], "won")
	assert_true(d.is_over(), "over")
	assert_eq(d.spawned_fodder, d.fodder_planned)
	assert_eq(d.spawned_elites, d.elites_planned)
	assert_eq(faults.size(), 0, "; ".join(faults))
	await _frames(2)
	assert_false(d.is_in_group(WaveDirector.GROUP), "out of the group")


func test_brigands_are_fought_out_on_a_slope() -> void:
	await _set_up(5102)
	var before: Enums.Weather = Game.state.time.weather
	var d: WaveDirector = await _wave(WaveDirector.TYPE_BRIGANDS, 0.05)
	await _fight_out(d)
	assert_eq(Game.state.time.weather, before, "the weather is put back")


func test_the_revived_are_fought_out_on_a_slope() -> void:
	await _set_up(5103)
	var before: Enums.Weather = Game.state.time.weather
	var d: WaveDirector = await _wave(WaveDirector.TYPE_REVIVED, 0.05)
	await _fight_out(d)
	assert_eq(Game.state.time.weather, before, "the weather is put back")


func test_dissolved_in_the_tell_nothing_comes() -> void:
	await _set_up(5104)
	var before: Enums.Weather = Game.state.time.weather
	var d: WaveDirector = await _wave(WaveDirector.TYPE_BRIGANDS, 1.0)
	var reasons: Array[StringName] = []
	d.dissolved.connect(func(r: StringName) -> void: reasons.append(r))
	d.post_scale = 0.3
	await _frames(90)
	assert_eq(d.phase, WaveDirector.Phase.TELL)
	d.dissolve(&"safety")
	d.dissolve(&"again")
	assert_eq(reasons, [&"safety"] as Array[StringName])
	assert_true(d.is_done(), "no fight for anyone else")
	assert_false(d.is_over(), "the signs are still fading")
	await _frames(60 * 4)
	assert_true(d.is_over())
	assert_eq(d.actors.size(), 0)
	assert_eq(Game.state.time.weather, before)
	assert_false(d.is_in_group(WaveDirector.GROUP))
	assert_true(tree.get_nodes_in_group(AmbushMist.GROUP).is_empty(), "the mist is gone")


## Dissolves a wave in the fight; returns the frames until nobody is left. Nobody vanishes before the player's eyes.
func _dissolve_in_fight(d: WaveDirector) -> int:
	var all_in: bool = false
	for i: int in range(60 * 30):
		await tree.physics_frame
		if d.phase == WaveDirector.Phase.FIGHT:
			all_in = true
			break
	assert_true(all_in, "every burst came")
	await _frames(60)
	var seen_go: Array[int] = [0]
	for a: CombatActor in d.actors:
		if is_instance_valid(a) and a.is_alive():
			a.tree_exiting.connect(func() -> void:
				var sight: float = 45.0
				for m: Node in tree.get_nodes_in_group(AmbushMist.GROUP):
					sight = (m as AmbushMist).visibility_m()
				if not d.type.rises and a.global_position.distance_to(player.global_position) <= sight and not d.ground.out_of_view(space, a.global_position):
					seen_go[0] += 1)
	d.post_scale = 0.3
	d.dissolve(&"safety")
	var coord: AttackCoordinator = AttackCoordinator.of(player)
	assert_eq(coord.count(AttackCoordinator.Kind.MELEE) + coord.count(AttackCoordinator.Kind.FODDER), 0, "every token is back")
	assert_eq(d.unresolved_count(), 0 if not d.type.rises else d.unresolved_count(), "beaten")
	for n: Node in tree.get_nodes_in_group(GroupNames.HOSTILE):
		assert_false(d.actors.has(n), "none of them is hostile")
	for i: int in range(60 * 45):
		if i % 240 == 120:
			player.set_look(float(i) * 0.011, 0.0)      # he looks about: they are taken where he does not
		await tree.physics_frame
		if d.is_over():
			assert_eq(seen_go[0], 0, "nobody vanished in view")
			assert_eq(coord.count(AttackCoordinator.Kind.MELEE) + coord.count(AttackCoordinator.Kind.FODDER), 0)
			return i
	return -1


func test_dissolved_in_the_fight_the_living_walk_into_the_mist() -> void:
	await _set_up(5105)
	var before: Enums.Weather = Game.state.time.weather
	var d: WaveDirector = await _wave(WaveDirector.TYPE_BRIGANDS, 0.05)
	var took: int = await _dissolve_in_fight(d)
	assert_true(took >= 0, "they are all gone: %d left" % d.alive_count())
	assert_eq(Game.state.time.weather, before)
	assert_false(d.is_in_group(WaveDirector.GROUP))


func test_dissolved_revived_go_into_the_earth() -> void:
	await _set_up(5106)
	var d: WaveDirector = await _wave(WaveDirector.TYPE_REVIVED, 0.05)
	var took: int = await _dissolve_in_fight(d)
	assert_true(took >= 0 and took < 60 * 8, "sunk in %d frames" % took)


func test_no_body_is_set_where_the_player_has_turned_to_look() -> void:
	await _set_up(5109)
	AmbushReveal.mark_all_seen()
	var at: Vector3 = _slope_among_trees(_planner(WaveDirector.TYPE_BRIGANDS).ground)
	_put_player(at, 0.3)
	await _frames(2)
	var eyes: Watched = Watched.new()
	var d: WaveDirector = WaveDirector.start(arena, player, 0.05, WaveDirector.TYPE_BRIGANDS, func(w: WaveDirector) -> void:
		w.ground = eyes
		w.subtitle_host = arena)
	for i: int in range(60 * 20):
		await tree.physics_frame
		if d.queued_bodies() > 0:
			break
	assert_true(d.queued_bodies() > 0, "a burst is being set")
	eyes.eye_on = d._queue[0][1]                        # he turns to the next one's spot
	var before: int = d.actors.size()
	for i: int in range(150):
		await tree.physics_frame
		if d.actors.size() > before:
			break
	assert_true(d.actors.size() > before, "it comes all the same")
	assert_true(d.actors[before].global_position.distance_to(eyes.eye_on) > 0.9, "but not where he looks")
	eyes.everywhere = true                              # he sees every spot: nothing appears, and the wave still ends
	var shown: int = d.actors.size()
	for i: int in range(60 * 90):
		await tree.physics_frame
		for a: CombatActor in d.actors:
			if is_instance_valid(a) and a.is_alive():
				a.die(null)
		if d.is_done():
			break
	assert_eq(d.actors.size(), shown, "nobody popped into view")
	assert_true(d.is_done(), "the wave ends")


## The weather a save written now would hold.
func _saved_weather() -> int:
	var time: Dictionary = Game.state.to_dict()["time"]
	return JsonUtil.get_int(time, "weather")


func test_the_clock_and_a_save_never_get_the_ambush_fog() -> void:
	await _set_up(5107)
	Game.state.time.weather = Enums.Weather.CLEAR
	var d: WaveDirector = await _wave(WaveDirector.TYPE_BRIGANDS, 1.0)
	d.post_scale = 0.1
	await _frames(10)
	assert_eq(Game.state.time.weather, Enums.Weather.FOG)
	assert_eq(_saved_weather(), int(Enums.Weather.CLEAR), "a save holds the weather under the fog")
	Game.state.time.weather_until = 0.0
	Clock.advance(0.1)                                            # the spell is over: the clock draws a new one
	var spell: Enums.Weather = Game.state.time.weather
	await _frames(3)
	assert_eq(Game.state.time.weather, Enums.Weather.FOG, "the fog stays for the wave")
	var drawn: int = _saved_weather()
	Clock.debug_set_weather(Enums.Weather.RAIN)
	await _frames(3)
	assert_eq(Game.state.time.weather, Enums.Weather.FOG)
	assert_eq(_saved_weather(), int(Enums.Weather.RAIN))
	d.dissolve(&"dawn")
	await _frames(30)
	assert_eq(Game.state.time.weather, Enums.Weather.RAIN, "the newest spell, not the one before the wave (drew %d then %d)" % [spell, drawn])
	assert_eq(Game.state.time.saved_weather, -1)


func test_first_meeting_size_tell_length_and_origin() -> void:
	await _set_up(5108)
	AmbushReveal.mark_all_seen()
	var at: Vector3 = _slope_among_trees(_planner(WaveDirector.TYPE_REVIVED).ground)
	_put_player(at, 0.0)
	await _frames(2)
	Rng.stream(&"ambush").seed = 9
	var full: WaveDirector = WaveDirector.start(arena, player, 1.0, WaveDirector.TYPE_RED_EYES, _valley)
	var full_fodder: int = full.fodder_planned
	var full_elites: int = full.elites_planned
	Rng.stream(&"ambush").seed = 9
	var side: Vector3 = at + Vector3(60.0 * (-signf(at.x) if at.x != 0.0 else 1.0), 0.0, 0.0)
	var d: WaveDirector = WaveDirector.start(arena, player, 1.0, WaveDirector.TYPE_RED_EYES, func(w: WaveDirector) -> void:
		_valley(w)
		w.size_scale = 0.5
		w.tell_length_s = 8.0
		w.origin = side)
	assert_true(d.fodder_planned < full_fodder and d.fodder_planned >= d.bursts_planned, "%d of %d" % [d.fodder_planned, full_fodder])
	assert_eq(d.elites_planned, full_elites)
	assert_almost(d.tell_total_s(), 8.0, 0.05)
	var want: float = atan2(side.x - at.x, side.z - at.z)
	for g: Vector3 in d.gates():
		var off: float = absf(angle_difference(atan2(g.x - at.x, g.z - at.z), want))
		assert_true(off <= WaveDirector.ORIGIN_CONE_RAD + 0.01, "a gate %.2f rad off the origin's side" % off)
	var frames_taken: int = 0
	while d.phase == WaveDirector.Phase.TELL and frames_taken < 60 * 12:
		await tree.physics_frame
		frames_taken += 1
	assert_true(absi(frames_taken - 480) <= 12, "the tell took %d frames" % frames_taken)


## The signs before an attack can be made out: near enough for the night, and the torch bearers go round the player, never past his nose.
func test_the_signs_stand_where_they_are_seen() -> void:
	await _set_up(5)
	AmbushReveal.mark_all_seen()
	_put_player(Vector3(0.0, HeightField.shared().height_at(0.0, 165.0) + 0.1, 165.0), 0.0)
	await _frames(20)
	var tuning: AmbushTuning = null
	for type_id: StringName in [&"straw", &"penitents", &"brigands"] as Array[StringName]:
		var d: WaveDirector = WaveDirector.start(arena, player, 0.5, type_id, _valley)
		tuning = d.tuning
		var centre: Vector3 = player.global_position
		for i: int in range(600):
			if d.tell != null and not d.tell.marks.is_empty():
				break
			await _frames(1)
		assert_false(d.tell.marks.is_empty(), "%s: signs" % type_id)
		if type_id == &"penitents":
			var line: float = 0.0
			for m: Vector3 in d.tell.marks:
				line += m.distance_to(centre) / float(d.tell.marks.size())
			assert_true(line >= tuning.mark_min_m and line <= tuning.mark_seen_max_m + 4.0, "the candles stand %.1f m off" % line)
		elif type_id == &"straw":
			for m: Vector3 in d.tell.marks:
				var far: float = m.distance_to(centre)
				assert_true(far >= tuning.mark_min_m and far <= tuning.mark_seen_max_m + 2.0, "a straw man %.1f m off" % far)
		else:
			var nearest: float = INF
			while d.phase == WaveDirector.Phase.TELL:
				for t: TellTorches.Torch in (d.tell as TellTorches).torches:
					nearest = minf(nearest, t.node.global_position.distance_to(centre))
				await _frames(5)
			assert_true(nearest > tuning.mark_min_m, "a torch bearer passed %.1f m from the player" % nearest)
		d.queue_free()
		await _frames(2)


## The south road beyond the old limit (z 316), on which the player arrives at z 470: every kind finds its gates there.
func test_the_arrival_road_has_ground() -> void:
	await _set_up(5)
	for z: float in [340.0, 400.0, 470.0] as Array[float]:
		_put_player(Vector3(0.0, HeightField.shared().height_at(0.0, z) + 0.1, z), 0.0)
		await _frames(3)
		for type_id: StringName in [&"brigands", &"penitents", &"sisters"] as Array[StringName]:
			var d: WaveDirector = _planner(type_id)
			var found: Array[Vector3] = d._spawn_gates.filter(func(g: Vector3) -> bool: return g != Vector3.INF)
			assert_false(found.is_empty(), "%s at z %.0f: gates" % [type_id, z])
			for g: Vector3 in found:
				assert_eq(_fault(g, player.global_position), "", "%s at z %.0f" % [type_id, z])
			d.dismiss()


## The player walks on while the chunks are read: the bursts come from where the gates were planned, not from a side turned by his way.
func test_a_wave_is_planned_from_where_he_stands_once_the_ground_is_ready() -> void:
	await _set_up(5)
	_put_player(Vector3(0.0, HeightField.shared().height_at(0.0, 400.0) + 0.1, 400.0), 0.0)
	await _frames(3)
	var late: LateGround = LateGround.new()
	var d: WaveDirector = WaveDirector.start(arena, player, 1.0, &"brigands", func(w: WaveDirector) -> void:
		w.ground = late
		w.spread_begin = true)
	await _frames(5)
	assert_true(d.is_planning(), "it waits for the ground")
	_put_player(Vector3(0.0, HeightField.shared().height_at(0.0, 360.0) + 0.1, 360.0), 0.0)
	late.open = true
	for i: int in range(600):
		if not d.is_planning():
			break
		await _frames(1)
	assert_false(d.is_planning(), "planned")
	assert_true(d._planned_at.distance_to(player.global_position) < 2.0, "planned at %s, he stands at %s" % [d._planned_at, player.global_position])
	d.dismiss()
