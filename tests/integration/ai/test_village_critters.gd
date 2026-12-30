class_name TestVillageCritters
extends TestCase
## The ravens and hens in the real village: on the ridges and never two at one perch, shy, drawn to the dead, on the church at
## night, flying over the houses; the hens on free ground round their coops, running off, home at dusk and out at first light.

const SPOT: Vector2 = Vector2(32.0, 84.0)               # the player: near the inn, out of the way
const AWAY: Vector3 = Vector3(600.0, 0.0, 9.0)          # everything is unseen from here
const BUILD_TICKS: int = 200
const FAST: float = 4.0
const ROOFS: int = 1 << 19                              # the drawn houses, made solid for this test alone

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
	await _ticks(5)
	Game.new_game(1)


func _ticks(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _village_at(hour: float) -> VillageDirector:
	_slice = VillageSlice.build(_tree.root, hour, SPOT)
	Clock.hold(&"loading", true)
	_slice.director.process_mode = Node.PROCESS_MODE_DISABLED
	await _slice.settle()
	_slice.director.process_mode = Node.PROCESS_MODE_INHERIT
	Clock.hold(&"loading", false)
	_cam = Camera3D.new()
	_slice.add_child(_cam)
	_cam.global_position = Vector3(0.0, HeightField.shared().height_at(0.0, 0.0) + 2.0, 0.0)
	_cam.make_current()
	_slice.player.process_mode = Node.PROCESS_MODE_DISABLED
	await _ticks(BUILD_TICKS)
	await _map_yards()
	return _slice.director


## The hens come out only into a yard that is mapped, and the game gives that a fraction of each tick: thousands of ticks on a busy
## machine. No test here is about that time.
func _map_yards() -> void:
	var hens: VillageHens = _slice.director.hens
	for i: int in range(BUILD_TICKS):
		if hens.coops.all(func(c: VillageHens.Coop) -> bool: return c.mapped):
			return
		hens._map_yards(50000)
		await _tree.physics_frame
	assert_true(false, "the hens' yards are mapped")


## The hens still in their coops, once all are out or `ticks` have passed.
func _still_in(hens: VillageHens, ticks: int) -> int:
	var left: int = hens.hens.size()
	for i: int in range(ticks):
		left = hens.hens.filter(func(h: VillageHens.Hen) -> bool: return h.does == VillageHens.Do.INSIDE).size()
		if left == 0:
			break
		await _tree.physics_frame
	return left


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _player_at(at: Vector3) -> void:
	_slice.player.global_position = at


func _active(ravens: VillageRavens) -> Array[VillageRavens.Raven]:
	return ravens.ravens.filter(func(r: VillageRavens.Raven) -> bool: return r.active)


## The houses as they are drawn, solid on a layer of their own.
func _make_roofs_solid() -> void:
	var loader: PlaceLoader = PlaceLoader.current(_tree)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = ROOFS
	body.collision_mask = 0
	_slice.add_child(body)
	for house: String in BakePerches.BUILDINGS:
		var place: Node3D = loader.place(StringName(house))
		assert_not_null(place, house)
		for pair: Array in BakePerches.meshes_of(place):
			var mesh: Mesh = pair[0]
			var within: Transform3D = pair[1]
			var xf: Transform3D = place.global_transform * within
			var faces: PackedVector3Array = mesh.get_faces()
			for i: int in range(faces.size()):
				faces[i] = xf * faces[i]
			var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(faces)
			var holder: CollisionShape3D = CollisionShape3D.new()
			holder.shape = shape
			body.add_child(holder)
	await _ticks(3)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _slice.world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, ROOFS))


## WeatherSystem's height field (RainCover): whoever lives here is not in it, also what is added one day.
func _no_body_keeps_the_rain_off(d: VillageDirector) -> void:
	var skinned: int = 0
	var left: PackedStringArray = []
	for node: Node in d.find_children("*", "MeshInstance3D", true, false):
		var body: MeshInstance3D = node as MeshInstance3D
		if body.skin != null or body.get_blend_shape_count() > 0:
			skinned += 1
			if body.layers & RainCover.FIELD_MASK != 0:
				left.append(String(d.get_path_to(body)))
	assert_true(skinned > 60, "%d bodies of people and animals" % skinned)
	assert_eq(left, PackedStringArray(), "bodies that would keep the rain off")


func test_perches_are_on_the_ridges() -> void:
	var d: VillageDirector = await _village_at(9.0)
	_no_body_keeps_the_rain_off(d)
	await _make_roofs_solid()
	var perches: CritterPerches = d.ravens.perches
	assert_true(perches.rails.size() >= 24, "%d rails" % perches.rails.size())
	var worst: float = 0.0
	var n: int = 0
	for rail: CritterPerches.Rail in perches.rails:
		for p: Vector3 in rail.points:
			var hit: Dictionary = _ray(p + Vector3.UP * 0.5, p + Vector3.DOWN * 0.5)
			var off: float = 1.0
			if not hit.is_empty():
				var under: Vector3 = hit["position"]
				off = absf(under.y - p.y)
			worst = maxf(worst, off)
			n += 1
	print("[BIRDS] perches=%d worst=%.4f m" % [n, worst])
	assert_true(n > 500, "%d perches" % n)
	assert_true(worst < 0.02, "a perch %.3f m off its ridge" % worst)


func test_flights_go_over_the_houses() -> void:
	var d: VillageDirector = await _village_at(9.0)
	await _make_roofs_solid()
	var ravens: VillageRavens = d.ravens
	ravens.process_mode = Node.PROCESS_MODE_DISABLED
	var perches: CritterPerches = ravens.perches
	var field: HeightField = HeightField.shared()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var ends: PackedVector3Array = PackedVector3Array()
	for rail: CritterPerches.Rail in perches.rails:
		for k: int in range(0, rail.points.size(), 4):
			ends.append(rail.points[k])
	var ground: int = 0
	var tries: int = 0
	while ground < 60 and tries < 4000:
		tries += 1
		var at: Vector3 = Vector3(rng.randf_range(-70.0, 70.0), 0.0, rng.randf_range(-60.0, 100.0))
		at.y = field.height_at(at.x, at.z)
		if perches.roof_over(at, ravens.tuning.clear_of_roof_m) == -INF:
			ends.append(at)
			ground += 1
	var flight: CritterFlight = CritterFlight.new()
	var through: int = 0
	var corner: float = 0.0
	var usec: int = 0
	for n: int in range(200):
		var from: Vector3 = ends[rng.randi_range(0, ends.size() - 1)]
		var to: Vector3 = ends[rng.randi_range(0, ends.size() - 1)]
		if from.distance_to(to) < 3.0:
			continue
		var t0: int = Time.get_ticks_usec()
		if n % 5 == 0:
			flight.plan(perches, field, from, rng.randf_range(-PI, PI), to, rng.randf_range(-PI, PI), 4.0, from, 6.0, 1.5)
		else:
			flight.plan(perches, field, from, rng.randf_range(-PI, PI), to, rng.randf_range(-PI, PI), 1.5)
		usec = maxi(usec, Time.get_ticks_usec() - t0)
		assert_true(flight.points[0].distance_to(from) < 0.01 and flight.points[flight.points.size() - 1].distance_to(to) < 0.01, "ends")
		var was: Vector3 = flight.at(0.0)
		var s: float = 0.0
		while s < flight.length:
			s = minf(s + 0.25, flight.length)
			var now: Vector3 = flight.at(s)
			corner = maxf(corner, was.distance_to(now))
			if s > 0.6 and s < flight.length - 0.6 and not _ray(was, now).is_empty():
				through += 1
				print("[BIRDS] through a roof: %s -> %s at %.1f of %.1f m" % [from, to, s, flight.length])
				break
			was = now
	print("[BIRDS] 200 flights through=%d longest_step=%.2f plan_usec_max=%d" % [through, corner, usec])
	assert_eq(through, 0, "flights through a house")


## Where `r` is meant to stand is free of the others, and what it stands on is right.
func _check_places(ravens: VillageRavens, what: String) -> void:
	var list: Array[VillageRavens.Raven] = _active(ravens)
	for a: VillageRavens.Raven in list:
		for b: VillageRavens.Raven in list:
			if a.index < b.index and a.does < VillageRavens.Do.TAKEOFF and b.does < VillageRavens.Do.TAKEOFF \
					and a.at.distance_to(b.at) < ravens.tuning.room_m - 0.06:
				fail("%s: ravens %d and %d %.2f m apart at %s" % [what, a.index, b.index, a.at.distance_to(b.at), a.at])
		if a.does == VillageRavens.Do.GROUND:
			assert_almost(a.at.y, HeightField.shared().height_at(a.at.x, a.at.z), 0.25, what + ": on the ground")


func test_day_of_the_ravens() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var ravens: VillageRavens = d.ravens
	assert_eq(_active(ravens).size(), ravens.tuning.count)
	var places: Dictionary[int, bool] = {}
	var acts: Dictionary[StringName, bool] = {}
	var all_same: int = 0
	var landings: int = 0
	var worst_landing: float = 0.0
	var was: Dictionary[int, VillageRavens.Do] = {}
	Engine.time_scale = FAST
	for i: int in range(1500):
		await _ticks(2)
		var same: bool = true
		for r: VillageRavens.Raven in _active(ravens):
			places[r.place] = true
			acts[r.act] = true
			same = same and r.act == ravens.ravens[0].act
			if was.get(r.index, VillageRavens.Do.SIT) == VillageRavens.Do.LAND and r.does < VillageRavens.Do.TAKEOFF:
				landings += 1
				worst_landing = maxf(worst_landing, r.at.distance_to(r.to))
				assert_true(r.bird.position.distance_to(r.to) < 0.001, "landed %.3f m off" % r.bird.position.distance_to(r.to))
			was[r.index] = r.does
		if same:
			all_same += 1
		if i % 10 == 0:
			_check_places(ravens, "day")
	Engine.time_scale = 1.0
	print("[BIRDS] day flights=%d landings=%d places=%s acts=%s calls=%d all_same=%d worst_landing=%.4f" % [ravens.flights,
			landings, places.keys(), acts.keys(), ravens.calls, all_same, worst_landing])
	assert_true(landings >= 5, "%d landings" % landings)
	assert_true(places.has(VillageRavens.Place.ROOF) and places.has(VillageRavens.Place.GROUND), str(places.keys()))
	assert_true(acts.size() >= 6, str(acts.keys()))
	assert_true(all_same < 15, "all alike in %d of 1500 looks" % all_same)
	assert_true(ravens.calls >= 1 and ravens.calls <= 9, "%d calls in 200 s" % ravens.calls)


func test_heads_follow_and_crows_gather() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var ravens: VillageRavens = d.ravens
	var r: VillageRavens.Raven = ravens.ravens[0]
	for o: VillageRavens.Raven in _active(ravens):
		o.stay_s = 1000.0
	assert_true(ravens._aim_roof(r, false))
	ravens._settle(r)
	r.stay_s = 1000.0
	_cam.global_position = r.at + Vector3(3.0, 1.0, 3.0)
	var sides: Vector2 = Vector2.ZERO
	var most: Vector2 = Vector2.ZERO
	var turned: float = 0.0
	var yaw: float = r.yaw
	for k: int in range(12):
		var bearing: float = r.yaw + float(k) * 0.55
		var at: Vector3 = r.at + CritterRules.forward(bearing) * 9.0
		at.y = HeightField.shared().height_at(at.x, at.z)
		_player_at(at)
		await _ticks(100)
		most = Vector2(maxf(most.x, absf(r.bird.look.x)), maxf(most.y, -r.bird.look.y))
		sides = Vector2(minf(sides.x, r.bird.look.x), maxf(sides.y, r.bird.look.x))
		turned += absf(angle_difference(yaw, r.yaw))
		yaw = r.yaw
		var head: Vector3 = Basis(Vector3.UP, r.yaw) * r.bird.head_forward()
		var to: Vector3 = at + Vector3.UP * 1.6 - r.at
		if r.act == VillageRavens.IDLE and absf(r.bird.look.x) > 0.5 and Vector2(head.x, head.z).angle_to(Vector2(to.x, to.z)) > 0.6:
			fail("the head looks %.0f degrees past the player" % rad_to_deg(Vector2(head.x, head.z).angle_to(Vector2(to.x, to.z))))
	print("[BIRDS] head side=%.0f down=%.0f sides=%.0f..%.0f body_turned=%.0f" % [rad_to_deg(most.x), rad_to_deg(most.y),
			rad_to_deg(sides.x), rad_to_deg(sides.y), rad_to_deg(turned)])
	assert_true(most.x <= deg_to_rad(100.01) and most.y <= deg_to_rad(40.01), "past the neck's limits")
	assert_true(sides.x < -0.8 and sides.y > 0.8, "turns to both sides")
	assert_true(turned > 1.0, "the body turns for one far behind")
	Game.state.run.shadow_start = ravens.tuning.extra_shadow
	_player_at(Vector3(0.0, HeightField.shared().height_at(0.0, 0.0), 0.0))
	_cam.global_position = AWAY
	await _ticks(200)
	assert_eq(_active(ravens).size(), ravens.tuning.count + ravens.tuning.extra, "crows gather")


func test_scared_off_one_after_another() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var ravens: VillageRavens = d.ravens
	var centre: Vector3 = Vector3.INF
	var set_down: Array[VillageRavens.Raven] = []
	for r: VillageRavens.Raven in _active(ravens):
		r.stay_s = 1000.0
	for r: VillageRavens.Raven in _active(ravens):
		if set_down.size() >= 4:
			break
		for k: int in range(40):
			var at: Vector3 = centre if centre != Vector3.INF else Vector3(0.0, 0.0, 6.0)
			at += Vector3(cos(float(k)), 0.0, sin(float(k))) * (0.4 + 0.06 * float(k))
			var y: float = ravens._floor(at, true)
			if not is_finite(y):
				continue
			at.y = y
			ravens.claims[r.index] = Vector3.INF
			if ravens._claim(r, at, 0.0, VillageRavens.Place.GROUND, -1, -1):
				ravens._settle(r)
				r.stay_s = 1000.0
				centre = at if centre == Vector3.INF else centre
				set_down.append(r)
				break
	assert_eq(set_down.size(), 4)
	_player_at(centre + Vector3(12.0, 0.0, 0.0))
	await _ticks(30)
	for r: VillageRavens.Raven in set_down:
		assert_true(r.does == VillageRavens.Do.GROUND, "the player 12 m off frightens nobody: %d" % r.does)
	_player_at(centre + Vector3(3.0, 0.0, 0.0))
	var went: Dictionary[int, int] = {}
	for i: int in range(90):
		await _ticks(1)
		for r: VillageRavens.Raven in set_down:
			if r.does == VillageRavens.Do.TAKEOFF and not went.has(r.index):
				went[r.index] = i
	print("[BIRDS] scare ticks=%s" % [went.values()])
	assert_eq(went.size(), 4, "all go up")
	var ticks: Dictionary[int, bool] = {}
	for t: int in went.values():
		ticks[t] = true
	assert_eq(ticks.size(), 4, "never two in one tick")
	var order: Array[int] = went.values()
	order.sort()
	assert_true(order.size() == 4 and order[3] - order[0] >= 12, "the others follow over a while: %s" % [order])
	# violence puts up those on the roofs too
	_player_at(Vector3(SPOT.x, centre.y, SPOT.y))
	await _ticks(600)
	var roof: VillageRavens.Raven = null
	for r: VillageRavens.Raven in _active(ravens):
		if r.does == VillageRavens.Do.SIT:
			roof = r
	assert_not_null(roof)
	var before: int = ravens.flights
	Bus.noise_made.emit(roof.at + Vector3(10.0, -6.0, 0.0), 10.0, &"player")
	await _ticks(40)
	assert_eq(ravens.flights, before, "a footstep is nothing")
	Bus.noise_made.emit(roof.at + Vector3(10.0, -6.0, 0.0), 25.0, &"player")
	await _ticks(40)
	assert_true(roof.does >= VillageRavens.Do.TAKEOFF, "a shot")
	assert_true(roof.circle, "circles")


func test_the_dead_draw_them() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var ravens: VillageRavens = d.ravens
	ravens.tuning = ravens.tuning.duplicate() as VillageRavensTuning
	ravens.tuning.corpse_after_s = Vector2(1.0, 2.0)
	var actors: Array[Node] = _tree.get_nodes_in_group(&"combat_actor")
	var dead: CombatActor = null
	for n: Node in actors:
		var a: CombatActor = n as CombatActor
		if a != null and not a.is_child() and a.is_inside_tree():
			dead = a
			break
	assert_not_null(dead)
	var yard: Vector3 = d.ravens._middens[0]
	for m: Vector3 in d.ravens._middens:
		if m.x < yard.x:
			yard = m                                          # behind the farthest house, out of people's ways
	var at: Vector3 = Vector3(yard.x + 2.0, HeightField.shared().height_at(yard.x + 2.0, yard.z), yard.z)
	dead.global_position = at
	d.process_mode = Node.PROCESS_MODE_PAUSABLE
	dead.lie_dead()
	dead.process_mode = Node.PROCESS_MODE_DISABLED
	var by: int = 0
	Engine.time_scale = FAST
	for i: int in range(200):
		await _ticks(10)
		dead.global_position = at
		by = 0
		for r: VillageRavens.Raven in _active(ravens):
			if r.place == VillageRavens.Place.CORPSE and r.does == VillageRavens.Do.GROUND and r.at.distance_to(at) < 2.0:
				by += 1
		if by >= 2:
			break
	Engine.time_scale = 1.0
	print("[BIRDS] by the dead=%d after flights=%d" % [by, ravens.flights])
	assert_true(by >= 2 and by <= 4, "%d ravens by the dead" % by)
	_player_at(at + Vector3(2.0, 0.0, 0.0))
	await _ticks(120)
	for r: VillageRavens.Raven in _active(ravens):
		assert_false(r.does == VillageRavens.Do.GROUND and r.at.distance_to(at) < 2.0, "driven off")
	_player_at(Vector3(SPOT.x, at.y, SPOT.y))
	Engine.time_scale = FAST
	by = 0
	for i: int in range(60 * 45 / 10):
		await _ticks(10)
		by = 0
		for r: VillageRavens.Raven in _active(ravens):
			if r.place == VillageRavens.Place.CORPSE and r.does == VillageRavens.Do.GROUND and r.at.distance_to(at) < 2.0:
				by += 1
		if by >= 2:
			break
	Engine.time_scale = 1.0
	assert_true(by >= 2, "%d came back" % by)


func test_night_on_the_church() -> void:
	var d: VillageDirector = await _village_at(18.45)
	var ravens: VillageRavens = d.ravens
	var went: Array[int] = []
	var gone: Dictionary[int, bool] = {}
	_player_at(Vector3(SPOT.x, _slice.player.global_position.y, SPOT.y))
	Clock.set_hour(18.45)
	await _ticks(10)
	Engine.time_scale = FAST
	for i: int in range(1200):
		await _ticks(2)
		for r: VillageRavens.Raven in _active(ravens):
			if r.roosts and not gone.has(r.index):
				gone[r.index] = true
				went.append(i)
	Engine.time_scale = 1.0
	assert_eq(went.size(), ravens.tuning.count, "all go")
	assert_true(went.size() > 0 and went[went.size() - 1] - went[0] > 60, "one after the other: %s" % [went])
	var church: Transform3D = ravens.perches.frames_of_places["poi_church"]
	for r: VillageRavens.Raven in _active(ravens):
		assert_true(r.does == VillageRavens.Do.SIT and r.place == VillageRavens.Place.ROW, "raven %d does %d at %d" % [r.index, r.does, r.place])
		var local: Vector3 = church.affine_inverse() * r.at
		assert_true(absf(local.x) < 0.2 and local.y > 10.0 and local.y < 11.0, "on the nave's ridge: %s" % local)
		assert_eq(r.act, VillageRavens.IDLE)
	_check_places(ravens, "night")
	var calls: int = ravens.calls
	Clock.set_hour(1.0)
	await _ticks(400)
	assert_eq(ravens.calls, calls, "none at night")
	# first light
	Clock.set_hour(4.99)
	await _ticks(10)
	Engine.time_scale = FAST
	await _ticks(60 * 40 / 4)
	Engine.time_scale = 1.0
	for r: VillageRavens.Raven in _active(ravens):
		assert_false(r.roosts, "raven %d still on the church" % r.index)


## What is wrong with where the hens that are out stand.
func _check_hens(d: VillageDirector, space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D) -> void:
	var hens: VillageHens = d.hens
	for h: VillageHens.Hen in hens.hens:
		if h.does == VillageHens.Do.INSIDE:
			continue
		if hens.in_coop(h.coop, h.at):
			fail("hen %d in its coop's boards at %s" % [h.index, h.at])
		query.transform = Transform3D(Basis.IDENTITY, h.at + Vector3.UP * 0.25)
		var hit: Array[Dictionary] = space.intersect_shape(query, 1)
		if not hit.is_empty():
			fail("hen %d inside %s at %s" % [h.index, hit[0]["collider"], h.at])
		if _flat(h.at, h.coop.frame.origin) > hens.tuning.flee_most_m + 0.3:
			fail("hen %d %.1f m from its coop" % [h.index, _flat(h.at, h.coop.frame.origin)])
		for o: VillageHens.Hen in hens.hens:
			if o.index > h.index and o.does != VillageHens.Do.INSIDE and _flat(o.at, h.at) < hens.tuning.room_m * 0.7:
				fail("hens %d and %d %.2f m apart" % [h.index, o.index, _flat(o.at, h.at)])


func test_hens_about_their_coops() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var hens: VillageHens = d.hens
	assert_eq(hens.coops.size(), 6)
	assert_true(hens.hens.size() >= 18 and hens.hens.size() <= 24, "%d hens" % hens.hens.size())
	await _ticks(300)
	assert_eq(await _still_in(hens, 3600), 0, "all out by day")
	var space: PhysicsDirectSpaceState3D = _slice.world.get_world_3d().direct_space_state
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = 0.08
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = Layers.WORLD | Layers.DOOR
	var seen: Dictionary[int, bool] = {}
	var walked: float = 0.0
	var slid: float = 0.0
	var was: PackedVector3Array = PackedVector3Array()
	var was_yaw: PackedFloat32Array = PackedFloat32Array()
	for h: VillageHens.Hen in hens.hens:
		was.append(h.at)
		was_yaw.append(h.yaw)
	Engine.time_scale = FAST
	for i: int in range(60 * 600 / 4 / 8):               # ten simulated minutes
		await _ticks(8)
		for h: VillageHens.Hen in hens.hens:
			seen[h.does] = true
			if h.does == VillageHens.Do.WALK or h.does == VillageHens.Do.BACK:
				var moved: Vector3 = h.at - was[h.index]
				moved.y = 0.0
				walked += moved.length()
				if absf(angle_difference(was_yaw[h.index], h.yaw)) < 0.01 and moved.length() > 0.02:
					var forward: Vector3 = CritterRules.forward(h.yaw)
					slid = maxf(slid, (moved - forward * moved.dot(forward)).length())
			was[h.index] = h.at
			was_yaw[h.index] = h.yaw
		if i % 4 == 0:
			_check_hens(d, space, query)
			if failures.size() > 5:
				break
	Engine.time_scale = 1.0
	print("[BIRDS] hens=%d walked=%.0f m slid=%.4f acts=%s" % [hens.hens.size(), walked, slid, seen.keys()])
	assert_true(walked > 100.0, "walked %.0f m in ten minutes" % walked)
	assert_true(slid < 0.02, "slid sideways %.3f m" % slid)
	for act: VillageHens.Do in [VillageHens.Do.STAND, VillageHens.Do.WALK, VillageHens.Do.PECK, VillageHens.Do.SCRATCH,
			VillageHens.Do.BACK, VillageHens.Do.PREEN, VillageHens.Do.ROOST]:
		assert_true(seen.has(act), "never did %d" % act)


## A hen close behind the corner of its coop, from where the door can't be walked to straight, goes round it and home.
func test_a_hen_behind_the_corner_finds_its_door() -> void:
	var d: VillageDirector = await _village_at(12.0)           # not close to dusk yet: it would fall before a busy machine has the ground in
	var hens: VillageHens = d.hens
	await _ticks(300)
	assert_eq(await _still_in(hens, 3600), 0, "all out")
	Clock.set_hour(18.1)
	await _ticks(10)
	assert_eq(await _still_in(hens, 600), 0, "set down again, the ground is there")
	var h: VillageHens.Hen = hens.hens[0]
	var behind: Vector3 = Vector3(-56.95, h.at.y, -15.38)
	assert_true(hens.reaches(h.coop, behind) and not hens._clear(h.coop, behind, h.coop.door), "a corner lies between")
	Engine.time_scale = FAST
	for i: int in range(60 * 60):
		if hens._night:
			break
		await _ticks(1)
	assert_true(hens._night, "dusk")
	hens._come_out(h, behind, -2.86)
	h.homing = true
	h.homing_s = 0.0
	_cam.global_position = behind + Vector3(0.0, 2.0, 4.0)
	var took: int = 0
	while h.does != VillageHens.Do.INSIDE and took < 600:
		await _ticks(1)
		took += 1
	Engine.time_scale = 1.0
	assert_true(took < 600, "home after %d ticks, else at %s" % [took, h.at])


func test_hens_run_go_home_and_come_out() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var hens: VillageHens = d.hens
	await _ticks(300)
	assert_eq(await _still_in(hens, 3600), 0, "all out by day")
	var h: VillageHens.Hen = null
	var fled: PackedFloat32Array = PackedFloat32Array()
	for coop: VillageHens.Coop in [hens.coops[4], hens.coops[2], hens.coops[0]]:
		h = hens.hens.filter(func(o: VillageHens.Hen) -> bool: return o.coop == coop)[0]
		var from: Vector3 = h.at
		_cam.global_position = from + Vector3(0.0, 2.0, 6.0)
		_player_at(from + Vector3(1.5, 0.0, 0.0))
		var off: bool = false
		for i: int in range(45):
			await _ticks(1)
			off = off or h.does == VillageHens.Do.FLEE
		assert_true(off, "hen %d runs off" % h.index)
		await _ticks(200)
		fled.append(_flat(h.at, from + Vector3(1.5, 0.0, 0.0)))
		_player_at(Vector3(SPOT.x, from.y, SPOT.y))
	fled.sort()                                          # one in forty stands between walls and gets no further, or runs past the player
	assert_true(fled[1] > 2.0, "from the player: %s m" % str(fled))
	await _ticks(900)
	var at_shot: Vector3 = h.at
	Bus.noise_made.emit(at_shot + Vector3(8.0, 0.0, 0.0), 25.0, &"player")
	var ran: bool = false
	var fluttered: bool = false
	for i: int in range(45):
		await _ticks(1)
		ran = ran or h.does == VillageHens.Do.FLEE
		fluttered = fluttered or h.bird.clip == VillageHens.FLUTTER
	assert_true(ran and fluttered, "a shot: ran %s fluttered %s at %s" % [ran, fluttered, at_shot])
	await _ticks(600)
	# dusk: home, and gone only at the door or where nobody looks
	Clock.set_hour(18.1)
	await _ticks(10)
	assert_eq(await _still_in(hens, 600), 0, "set down by day after the clock was set")
	var door_far: float = 0.0
	var was_out: PackedByteArray = PackedByteArray()
	was_out.resize(hens.hens.size())
	var went: Array[int] = []
	var last: PackedVector3Array = PackedVector3Array()
	last.resize(hens.hens.size())
	Engine.time_scale = FAST
	for i: int in range(60 * 200 / 4):
		await _ticks(1)
		var still: int = 0
		for o: VillageHens.Hen in hens.hens:
			var out: bool = o.does != VillageHens.Do.INSIDE
			if out:
				still += 1
				last[o.index] = o.at
			elif was_out[o.index] == 1:
				went.append(i)
				if not d.unseen(last[o.index]):
					door_far = maxf(door_far, _flat(last[o.index], o.coop.door))
			was_out[o.index] = 1 if out else 0
		if still == 0 and Clock.now_hours() > 18.45:
			break
	Engine.time_scale = 1.0
	var left: int = hens.hens.filter(func(o: VillageHens.Hen) -> bool: return o.does != VillageHens.Do.INSIDE).size()
	print("[BIRDS] dusk went=%d left=%d farthest_from_door_in_view=%.2f over=%d ticks" % [went.size(), left, door_far,
			went[went.size() - 1] - went[0] if not went.is_empty() else 0])
	assert_eq(left, 0, "all home")
	assert_true(door_far < 0.45, "one vanished %.2f m from its door in view" % door_far)
	assert_true(went.size() > 1 and went[went.size() - 1] - went[0] > 100, "one after the other")
	# first light: out of the door
	_cam.global_position = hens.coops[0].door + Vector3(0.0, 2.0, 8.0)
	Clock.set_hour(4.99)
	await _ticks(10)
	var came: Dictionary[int, float] = {}
	Engine.time_scale = FAST
	for i: int in range(60 * 240 / 4):                   # 30 to 80 s: the last one waits while another stands on the doorstep
		await _ticks(1)
		for o: VillageHens.Hen in hens.hens:
			if o.does != VillageHens.Do.INSIDE and not came.has(o.index):
				came[o.index] = _flat(o.at, o.coop.door)
		if came.size() == hens.hens.size():
			break
	Engine.time_scale = 1.0
	assert_eq(came.size(), hens.hens.size(), "all out again")
	for k: int in came:
		assert_true(came[k] < 0.4, "hen %d appeared %.2f m from its door" % [k, came[k]])
	# the clock set: where the hour wants them
	Clock.set_hour(23.0)
	await _ticks(20)
	assert_eq(hens.hens.filter(func(o: VillageHens.Hen) -> bool: return o.does != VillageHens.Do.INSIDE).size(), 0, "night")


func test_cost() -> void:
	var d: VillageDirector = await _village_at(9.0)
	await _ticks(600)
	var eye: Vector3 = Vector3(0.0, HeightField.shared().height_at(0.0, 0.0) + 1.7, 0.0)
	var spent: PackedInt32Array = []
	var plans: int = d.ravens.flights
	var pace: VillageSlice.Pace = VillageSlice.Pace.new()
	var space: PhysicsDirectSpaceState3D = _slice.world.get_world_3d().direct_space_state
	for spot: Vector3 in [eye, d.hens.coops[0].door + Vector3(0.0, 1.7, 4.0)]:
		_cam.global_position = spot
		_cam.look_at(spot + Vector3(-1.0, 0.0, -0.2))
		for i: int in range(900):
			await _tree.physics_frame
			if i % 300 == 100:
				Bus.noise_made.emit(spot, 25.0, &"player")
			spent.append(d.ravens.last_usec + d.hens.last_usec)
			pace.measure(space)
	spent.sort()
	var middle: int = spent[spent.size() / 2]
	var nearly_all: int = spent[spent.size() * 99 / 100]
	var slow: float = pace.factor()
	print("[BIRDS] cost middle=%.3f ms, 99 of 100 under %.3f ms, worst=%.3f ms flights=%d machine=%.2f" % [float(middle) / 1000.0,
			float(nearly_all) / 1000.0, float(spent[-1]) / 1000.0, d.ravens.flights - plans, slow])
	# a quiet machine: 0.2 and 0.6 ms (2026-12-29); three times that, and more only as far as the machine itself is slower now
	assert_true(middle < 200.0 * 3.0 * slow, "%d usec a tick on a machine %.2f times as slow" % [middle, slow])
	assert_true(nearly_all < 600.0 * 3.0 * slow, "99 of 100 ticks under %d usec on a machine %.2f times as slow" % [nearly_all, slow])
