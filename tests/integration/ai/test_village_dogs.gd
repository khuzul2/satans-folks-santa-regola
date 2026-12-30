class_name TestVillageDogs
extends TestCase
## The dogs in the real village: their places by the doors, their rounds over free ground without a sliding foot, the night's
## alarm, flight from violence, blood on the player, and what they cost.

const SPOT: Vector2 = Vector2(32.0, 70.0)               # the player: out of every dog's way
const FAST: float = 4.0

var _tree: SceneTree
var _slice: VillageSlice
var _cam: Camera3D
var _noises: int = 0


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)


func after_each() -> void:
	Engine.time_scale = 1.0
	if Bus.noise_made.is_connected(_on_noise):
		Bus.noise_made.disconnect(_on_noise)
	if _slice != null:
		_slice.queue_free()
		_slice = null
	await _ticks(5)
	Game.new_game(1)


func _on_noise(_at: Vector3, _radius: float, source: StringName) -> void:
	if source == VillageDogs.SOURCE:
		_noises += 1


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
	_cam.global_position = Vector3(10.0, HeightField.shared().height_at(10.0, 25.0) + 6.0, 25.0)
	_cam.make_current()
	_slice.player.process_mode = Node.PROCESS_MODE_DISABLED
	await _ticks(200)
	return _slice.director


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _player_at(at: Vector3) -> void:
	_slice.player.global_position = Vector3(at.x, HeightField.shared().height_at(at.x, at.z) + 0.05, at.z)


func _far_off() -> void:
	_player_at(Vector3(SPOT.x, 0.0, SPOT.y))


## A point `m` from the dog, out in front of its door's wall.
func _near(d: VillageDogs.Dog, m: float) -> Vector3:
	return d.at + CritterRules.forward(d.home_yaw + PI * 0.5) * m


func _solid(query: PhysicsShapeQueryParameters3D, at: Vector3) -> String:
	var floor_y: float = maxf(at.y, HeightField.shared().height_at(at.x, at.z))     # a slope is not a thing in the way...
	var step_y: float = _slice.director.dogs._floor(at)
	if is_finite(step_y):                                                           # ...nor is a step a dog may stand on
		floor_y = maxf(floor_y, step_y)
	query.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, floor_y + 0.3, at.z))
	var hit: Array[Dictionary] = _slice.world.get_world_3d().direct_space_state.intersect_shape(query, 1)
	if hit.is_empty():
		return ""
	var body: CollisionObject3D = hit[0]["collider"]
	var index: int = hit[0]["shape"]
	var node: CollisionShape3D = body.shape_owner_get_owner(body.shape_find_owner(index)) as CollisionShape3D
	var box: BoxShape3D = node.shape as BoxShape3D
	return "%s %s at %s %s" % [body.get_path(), node.shape, node.global_position, "" if box == null else str(box.size)]


func _ball(radius: float) -> PhysicsShapeQueryParameters3D:
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = radius
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = Layers.WORLD | Layers.DOOR
	return query


## Whether a way leads from `at` to somewhere 12 m off.
func _has_way_out(dogs: VillageDogs, at: Vector3) -> bool:
	for k: int in range(16):
		var to: Vector3 = at + CritterRules.forward(TAU * float(k) / 16.0) * 12.0
		to.y = HeightField.shared().height_at(to.x, to.z)
		if not is_finite(dogs._floor(to)):
			continue
		var way: DogWay = DogWay.new(at, to, PackedVector3Array(), dogs._walkable, PackedVector3Array(), 0.0)
		way.work(1000000)
		if not way.points.is_empty():
			return true
	return false


func test_their_places_by_the_doors() -> void:
	var d: VillageDirector = await _village_at(23.0)
	var dogs: VillageDogs = d.dogs
	assert_eq(dogs.dogs.size(), 3)
	var models: Dictionary[String, bool] = {}
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(1.0, 0.45, 1.6)
	var query: PhysicsShapeQueryParameters3D = _ball(0.1)
	query.shape = box
	var routes: VillageRoutes = d.routes as VillageRoutes
	for dog: VillageDogs.Dog in dogs.dogs:
		models[dogs.tuning.scenes[dog.index].resource_path] = true
		assert_eq(dog.mode, VillageDogs.Mode.REST)
		assert_eq(dog.pose, VillageDogs.Pose.DOWN)
		assert_true(_flat(dog.at, dog.home) < 0.01, "at home by night")
		var door: Door = d.door_of(dog.door)
		assert_not_null(door, String(dog.door))
		var mid: Vector3 = door.global_transform * Vector3(d._width(door) * 0.5, 0.0, 0.0)
		var beside: float = _flat(mid, dog.home)
		assert_true(beside >= 0.8 and beside <= 2.5, "dog %d: %.2f m beside its door" % [dog.index, beside])
		query.transform = Transform3D(Basis(Vector3.UP, dog.home_yaw), dog.home + Vector3.UP * 0.4)
		assert_true(_slice.world.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty(), "dog %d: something in its place" % dog.index)
		var clear: float = INF
		for key: String in routes.paths:
			var pts: PackedVector3Array = routes.paths[key]
			for i: int in range(pts.size() - 1):
				for along: float in [-0.45, 0.0, 0.45]:
					var p: Vector3 = dog.home + CritterRules.forward(dog.home_yaw) * along
					var near: Vector2 = Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z),
							Vector2(pts[i].x, pts[i].z), Vector2(pts[i + 1].x, pts[i + 1].z))
					clear = minf(clear, near.distance_to(Vector2(p.x, p.z)))
		print("[DOGS] home %d %s at %s beside=%.2f m from_ways=%.2f m" % [dog.index, dog.door, dog.home, beside, clear])
		assert_true(clear > 0.4, "dog %d lies %.2f m from a baked way" % [dog.index, clear])
		assert_eq(dog.bird.clip, VillageDogs.SLEEP)
		assert_true(_has_way_out(dogs, dog.at), "dog %d: walled in at its place" % dog.index)
	assert_eq(models.size(), 3, "one of each coat")


## Whether somebody stands beside a dog on its way home.
func _somebody_by(dogs: VillageDogs) -> bool:
	for dog: VillageDogs.Dog in dogs.dogs:
		if dog.mode != VillageDogs.Mode.HOME:
			continue
		for p: VillageDirector.Person in dogs._folk:
			if _flat(p.body.global_position, dog.at) < 1.5:
				return true
		for o: VillageDogs.Dog in dogs.dogs:
			if o != dog and _flat(o.at, dog.at) < 1.5:
				return true
	return false


func test_rounds_over_free_ground() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var dogs: VillageDogs = d.dogs
	dogs.tuning = dogs.tuning.duplicate() as VillageDogsTuning
	dogs.tuning.rest_s = Vector2(5.0, 30.0)
	for dog: VillageDogs.Dog in dogs.dogs:
		dog.left_s = 2.0 + 5.0 * float(dog.index)
	var query: PhysicsShapeQueryParameters3D = _ball(0.08)
	var doors: PackedVector3Array = dogs._doorways
	var was: PackedVector3Array = PackedVector3Array()
	for dog: VillageDogs.Dog in dogs.dogs:
		was.append(dog.at)
	var walked: float = 0.0
	var slid: float = 0.0
	var straight: int = 0
	var off_rate: float = 0.0
	var moving: int = 0
	var seen: Dictionary[StringName, bool] = {}
	var far_from_home: float = 0.0
	var close: float = INF
	var clips: Dictionary[StringName, float] = {VillageDogs.WALK: dogs.tuning.walk_clip_mps, VillageDogs.TROT: dogs.tuning.trot_clip_mps,
			VillageDogs.RUN: dogs.tuning.run_clip_mps, VillageDogs.SNIFF_WALK: dogs.tuning.sniff_clip_mps}
	var clip_was: Array[StringName] = [&"", &"", &""]
	var yaw_was: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0])
	var step_s: float = FAST / 60.0
	var waited: PackedInt32Array = PackedInt32Array([0, 0, 0])
	var lost_was: int = dogs.lost_home
	var by_folk: int = 0                                   # ...of them with somebody standing in the way: it tries again
	for i: int in range(10500):                             # some ten simulated minutes
		# slower for a while beside each dog: there two ticks are one step of its way, so that no turn there and back within them
		# looks like a slide
		var slow: bool = i % 450 < 150
		step_s = (2.0 if slow else FAST) / 60.0
		Engine.time_scale = step_s * 60.0
		if i % 450 == 0:                                    # the eye goes from dog to dog
			_cam.global_position = dogs.dogs[(i / 450) % 3].at + Vector3(0.0, 5.0, 9.0)
		await _ticks(1)
		for dog: VillageDogs.Dog in dogs.dogs:
			var moved: Vector3 = dog.at - was[dog.index]
			moved.y = 0.0
			was[dog.index] = dog.at
			waited[dog.index] += 1
			if dog.since_s != 0.0:
				continue                                        # not worked this tick
			var n: int = waited[dog.index]
			waited[dog.index] = 0
			var fine: bool = n <= 4                             # not one far off
			if not fine or i % 150 < 6 and i % 450 < 160:       # nor one whose clock has just changed
				walked += moved.length()
				moved = Vector3.ZERO
			if dogs.lost_home != lost_was and dog.at == dog.home:   # its way home led nowhere: put there while nobody looked
				moved = Vector3.ZERO
			var clip: StringName = dog.bird.clip
			seen[clip] = true
			far_from_home = maxf(far_from_home, _flat(dog.at, dog.home))
			if moved.length() > 0.02:
				walked += moved.length()
				var forward: Vector3 = CritterRules.forward(dog.yaw)
				# straight on: a turn has a chord of its own
				if step_s * float(n) <= VillageDogs.STEP_S and absf(angle_difference(yaw_was[dog.index], dog.yaw)) < 0.01:
					straight += 1
					slid = maxf(slid, (moved - forward * moved.dot(forward)).length())
				# the ground covered against what the clip's feet cover
				if clips.has(clip) and clip_was[dog.index] == clip:
					var feet: float = dog.bird._anim.speed_scale * clips[clip] * step_s * float(n)
					moving += 1
					off_rate += absf(moved.length() - absf(feet)) / (step_s * float(n))
			clip_was[dog.index] = clip
			yaw_was[dog.index] = dog.yaw
			var inside: String = _solid(query, dog.at)
			if inside == "":
				inside = _solid(query, dog.at + CritterRules.forward(dog.yaw) * 0.4)
			if inside != "":
				fail("dog %d inside %s at %s (%d)" % [dog.index, inside, dog.at, dog.mode])
			for door: Vector3 in doors:
				if _flat(door, dog.at) < 0.7 and absf(door.y - dog.at.y) < 2.0:
					fail("dog %d on a sill at %s" % [dog.index, dog.at])
			for other: VillageDogs.Dog in dogs.dogs:
				if other.index > dog.index:
					close = minf(close, _flat(other.at, dog.at))
					if dogs.claims[dog.index] != Vector3.INF and dogs.claims[other.index] != Vector3.INF \
							and dog.mode == VillageDogs.Mode.ROUND and other.mode == VillageDogs.Mode.ROUND \
							and not dog.path.is_empty() and not other.path.is_empty() \
							and _flat(dog.target, other.target) < dogs.tuning.stop_room_m - 0.05:
						fail("dogs %d and %d bound for one stop" % [dog.index, other.index])
		if dogs.lost_home != lost_was and _somebody_by(dogs):
			by_folk += dogs.lost_home - lost_was
		lost_was = dogs.lost_home
		if failures.size() > 5:
			break
	Engine.time_scale = 1.0
	var mean_off: float = off_rate / maxf(float(moving), 1.0)
	print("[DOGS] walked=%.0f m straight=%d slid=%.4f off_rate=%.3f m/s over=%d far=%.1f m closest=%.2f acts=%s" % [walked, straight, slid, mean_off,
			moving, far_from_home, close, seen.keys()])
	assert_true(walked > 150.0, "walked %.0f m" % walked)
	print("[DOGS] stops reached=%d ways given up=%d, of them home=%d" % [dogs.arrivals, dogs.given_up, dogs.lost_home])
	assert_true(dogs.arrivals >= 10 and dogs.given_up <= dogs.arrivals / 3, "%d reached, %d given up" % [dogs.arrivals, dogs.given_up])
	assert_true(dogs.lost_home - by_folk <= 1 and dogs.lost_home <= 4, "%d times the way home led nowhere, %d of them past somebody" % [dogs.lost_home, by_folk])
	assert_true(straight > 60 and slid < 0.02, "slid sideways %.3f m in %d straight steps" % [slid, straight])
	assert_true(moving > 500 and mean_off < 0.12, "feet and ground differ by %.3f m/s" % mean_off)
	assert_true(far_from_home < 75.0, "%.0f m from home" % far_from_home)
	assert_true(close > 0.45, "two dogs %.2f m apart" % close)
	# by now it is dark: home they go, however far their rounds have come. Each way is found at once here, not a little a
	# tick, or a busy machine lets them stand for minutes
	assert_true(dogs._night, "still day at %.2f" % Clock.now_hours())
	Engine.time_scale = FAST
	var lain: Dictionary[int, bool] = {}
	for i: int in range(3000):
		await _ticks(1)
		for dog: VillageDogs.Dog in dogs.dogs:
			if dog.plan != null:
				dog.plan.work(100000)
			seen[dog.bird.clip] = true
			if dog.mode == VillageDogs.Mode.REST and dog.pose == VillageDogs.Pose.DOWN and dog.trans_s <= 0.0:
				lain[dog.index] = true
		if lain.size() == dogs.dogs.size():
			print("[DOGS] all lie at home %.0f s after dusk" % (float(i) * FAST / 60.0))
			break
	Engine.time_scale = 1.0
	assert_eq(lain.size(), dogs.dogs.size(), "home and lying after dusk")
	for act: StringName in [VillageDogs.LIE, VillageDogs.GET_UP, VillageDogs.LIE_DOWN, VillageDogs.WALK, VillageDogs.TROT,
			VillageDogs.SNIFF, VillageDogs.SIT, VillageDogs.SIT_UP]:
		assert_true(seen.has(act), "never %s" % act)


## A post on either side of its muzzle: it can turn neither way, so it goes backwards a little and then on its way.
func test_backs_out_of_a_corner() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var dogs: VillageDogs = d.dogs
	var dog: VillageDogs.Dog = dogs.dogs[0]
	var cell: float = dogs.tuning.cell_m
	var at: Vector3 = Vector3.INF
	for k: int in range(400):                              # open ground, outwards from its home
		var out: Vector3 = dog.home + CritterRules.forward(float(k) * 2.4) * (3.0 + float(k) * 0.02)
		out = Vector3((floorf(out.x / cell) + 0.5) * cell, 0.0, (floorf(out.z / cell) + 0.5) * cell)
		var open: bool = true
		for x: int in range(-4, 5):
			for z: int in range(-4, 5):
				open = open and is_finite(dogs._floor(out + Vector3(float(x), 0.0, float(z)) * cell))
		if open:
			at = Vector3(out.x, dogs._floor(out), out.z)
			break
	assert_true(at != Vector3.INF, "open ground")
	dogs._enter(dog, VillageDogs.Mode.HOME)
	dog.pose = VillageDogs.Pose.STAND
	dog.next_pose = VillageDogs.Pose.STAND
	dog.trans_s = 0.0
	dog.at = at
	dog.yaw = CritterRules.yaw_to(dog.home, at)            # its back to where it is going
	dog.bird.transform = Transform3D(Basis(Vector3.UP, dog.yaw), at)
	var ahead: Vector3 = CritterRules.forward(dog.yaw)
	for side: float in [-1.0, 1.0]:
		var post: StaticBody3D = StaticBody3D.new()
		post.collision_layer = Layers.WORLD
		var shape: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(0.04, 1.6, 0.04)
		shape.shape = box
		post.add_child(shape)
		_slice.world.add_child(post)
		post.global_position = at + ahead * dogs.tuning.nose_m + Vector3(ahead.z, 0.0, -ahead.x) * side * 0.15
	await _ticks(2)
	dogs._rises.clear()
	assert_false(dogs._nose_in(at, dog.yaw), "its muzzle is between the posts")
	for turn: float in [-0.2, 0.2]:
		assert_true(dogs._nose_in(at, dog.yaw + turn), "a post to the side %.1f" % turn)
	_cam.global_position = at + Vector3(0.0, 4.0, 6.0)
	var query: PhysicsShapeQueryParameters3D = _ball(0.08)
	var backed: bool = false
	for i: int in range(1200):
		await _ticks(1)
		backed = backed or dog.backing_s > 0.0
		var inside: String = _solid(query, dog.at + CritterRules.forward(dog.yaw) * 0.4)
		assert_eq(inside, "", "after %d ticks at %s" % [i, dog.at])
		if _flat(dog.at, at) > 1.0 or failures.size() > 3:
			break
	assert_true(backed, "backwards first")
	assert_true(_flat(dog.at, at) > 1.0, "still %.2f m from the corner" % _flat(dog.at, at))


func test_wakes_at_night_and_stops() -> void:
	var d: VillageDirector = await _village_at(23.0)
	var dogs: VillageDogs = d.dogs
	dogs.tuning = dogs.tuning.duplicate() as VillageDogsTuning
	dogs.tuning.woods_every_s = Vector2(1000.0, 1001.0)
	dogs._woods_s = 1000.0
	var dog: VillageDogs.Dog = dogs.dogs[0]
	_cam.global_position = dog.at + Vector3(0.0, 4.0, 8.0)
	Bus.noise_made.connect(_on_noise)
	_player_at(_near(dog, 9.0))
	await _ticks(120)
	assert_eq(dog.mode, VillageDogs.Mode.REST, "9 m wakes nobody")
	_slice.player.crouched = true
	_player_at(_near(dog, 6.0))
	await _ticks(120)
	assert_eq(dog.mode, VillageDogs.Mode.REST, "sneaking at 6 m")
	_slice.player.crouched = false
	await _ticks(20)
	assert_eq(dog.mode, VillageDogs.Mode.ALARM, "wakes at 6 m")
	var before: int = dogs.barks
	var bouts: int = dogs.bouts
	var ticks: int = 0
	var growled: int = 0
	var first_bark: int = -1
	while dog.mode == VillageDogs.Mode.ALARM and ticks < 60 * 40:
		await _ticks(1)
		ticks += 1
		if dog.bird.clip == VillageDogs.GROWL:
			growled += 1
		if first_bark < 0 and dogs.barks > before:
			first_bark = ticks
	var said: int = dogs.barks - before
	print("[DOGS] alarm %.1f s growl %.1f s first bark %.1f s barks=%d bouts=%d" % [float(ticks) / 60.0, float(growled) / 60.0,
			float(first_bark) / 60.0, said, dogs.bouts - bouts])
	assert_true(ticks > 60 * 20 and ticks <= 60 * 26, "%d ticks of alarm" % ticks)
	assert_true(absi(growled - 90) < 20, "growls 1.5 s: %d ticks" % growled)
	assert_true(said >= (dogs.bouts - bouts) * 2 - 1 and said <= (dogs.bouts - bouts) * 4, "%d barks in %d bouts" % [said, dogs.bouts - bouts])
	assert_true(dogs.bouts - bouts >= 3, "bouts with rests")
	assert_true(Audio.ambience.near_dog_s > 0.0, "the far dog keeps still")
	assert_eq(_noises, 0, "nobody hears it while the noise is off")
	await _ticks(60 * 20)
	assert_true(dog.mode == VillageDogs.Mode.REST or dog.mode == VillageDogs.Mode.HOME, "lies down and does not start anew")
	assert_eq(dogs.barks - before, said, "quiet again")
	_far_off()
	await _ticks(60 * 75)
	dogs.tuning.alarm_noise_m = 25.0
	_player_at(_near(dog, 6.0))
	await _ticks(60 * 12)
	assert_eq(dog.mode, VillageDogs.Mode.ALARM, "wakes again after 90 s")
	assert_true(_noises > 0, "heard when the noise is on")
	_far_off()
	await _ticks(60 * 8)
	assert_true(dog.mode != VillageDogs.Mode.ALARM, "stops when the player is gone")


func test_barks_at_the_woods() -> void:
	var d: VillageDirector = await _village_at(23.0)
	var dogs: VillageDogs = d.dogs
	var before: int = dogs.barks
	dogs._woods_s = 0.5
	await _ticks(60 * 20)
	assert_true(dogs.barks - before >= 2 and dogs.barks - before <= 5, "%d barks" % (dogs.barks - before))
	assert_true(dogs._woods_s > 200.0, "not again for minutes")
	for dog: VillageDogs.Dog in dogs.dogs:
		assert_eq(dog.mode, VillageDogs.Mode.REST, "down again")


func test_flees_violence_and_barks() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var dogs: VillageDogs = d.dogs
	var dog: VillageDogs.Dog = dogs.dogs[0]
	_cam.global_position = dog.at + Vector3(0.0, 4.0, 8.0)
	var from: Vector3 = _near(dog, 10.0)
	Bus.noise_made.emit(from, 10.0, &"player")
	await _ticks(20)
	assert_eq(dog.mode, VillageDogs.Mode.REST, "a footstep is nothing")
	var before: int = dogs.barks
	Bus.noise_made.emit(from, 25.0, &"player")
	await _ticks(2)
	assert_eq(dog.mode, VillageDogs.Mode.FLEE)
	var fastest: float = 0.0
	var ran: bool = false
	var ticks: int = 0
	while dog.mode == VillageDogs.Mode.FLEE and ticks < 60 * 60:
		await _ticks(1)
		ticks += 1
		fastest = maxf(fastest, dog.speed)
		ran = ran or dog.bird.clip == VillageDogs.RUN
	print("[DOGS] fled %.1f m from the threat, fastest %.1f m/s, barks=%d" % [_flat(dog.at, from), fastest, dogs.barks - before])
	assert_true(ran and fastest > 4.0, "runs: %.1f m/s" % fastest)
	assert_true(dogs.barks - before >= 3 and dogs.barks - before <= 6, "%d barks" % (dogs.barks - before))
	assert_true(dog.mode == VillageDogs.Mode.HOME or dog.mode == VillageDogs.Mode.REST, "goes home after")


func test_blood_and_greeting() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var dogs: VillageDogs = d.dogs
	var dog: VillageDogs.Dog = dogs.dogs[0]
	_cam.global_position = dog.at + Vector3(0.0, 4.0, 8.0)
	_player_at(_near(dog, 5.0))
	await _ticks(90)
	assert_true(absf(dog.look) > 0.3 and absf(dog.look) <= deg_to_rad(75.01), "looks: %.0f" % rad_to_deg(dog.look))
	var head: Vector3 = Basis(Vector3.UP, dog.yaw) * dog.bird.head_forward()
	var to: Vector3 = _slice.player.global_position - dog.at
	var off: float = absf(Vector2(head.x, head.z).angle_to(Vector2(to.x, to.z)))
	assert_true(off < absf(angle_difference(dog.yaw, CritterRules.yaw_to(dog.at, _slice.player.global_position))) - 0.25,
			"the head is turned towards the player: %.0f degrees off" % rad_to_deg(off))
	Game.set_blood(0.5)
	await _ticks(300)
	assert_eq(dog.mode, VillageDogs.Mode.WARN)
	assert_eq(dog.bird.clip, VillageDogs.GROWL)
	var near: Vector3 = dog.at + CritterRules.forward(dog.yaw) * 2.0
	var was: float = _flat(dog.at, near)
	_player_at(near)
	await _ticks(180)
	assert_true(_flat(dog.at, near) > was + 0.7 or dog.mode == VillageDogs.Mode.HOME, "backs off: %.1f -> %.1f m" % [was, _flat(dog.at, near)])
	Game.set_blood(0.0)
	_far_off()
	await _ticks(60 * 30)
	dog.greet_cd_s = 0.0
	_player_at(_near(dog, 1.5))
	await _ticks(20)
	assert_eq(dog.mode, VillageDogs.Mode.GREET)
	await _ticks(150)
	assert_eq(dog.pose, VillageDogs.Pose.STAND, "stands up")


func test_two_that_meet_stand_and_look() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var dogs: VillageDogs = d.dogs
	var a: VillageDogs.Dog = dogs.dogs[0]
	var b: VillageDogs.Dog = dogs.dogs[2]
	var from: Vector3 = Vector3.INF
	for x: int in range(-12, 13):                               # an open stretch of the square, 7 m long
		var open: bool = true
		for k: int in range(29):
			var at: Vector3 = Vector3(float(x), 0.0, 4.0 + 0.25 * float(k))
			at.y = HeightField.shared().height_at(at.x, at.z)
			open = open and is_finite(dogs._floor(at))
		if open:
			from = Vector3(float(x), HeightField.shared().height_at(float(x), 4.0), 4.0)
			break
	assert_true(from != Vector3.INF, "open ground")
	var to: Vector3 = from + Vector3(0.0, 0.0, 7.0)
	_cam.global_position = from + Vector3(6.0, 4.0, 3.0)
	for pair: Array in [[a, from, to], [b, to, from]]:
		var dog: VillageDogs.Dog = pair[0]
		var start: Vector3 = pair[1]
		var end: Vector3 = pair[2]
		dog.at = start
		dog.yaw = CritterRules.yaw_to(start, end)
		dog.pose = VillageDogs.Pose.STAND
		dogs._enter(dog, VillageDogs.Mode.ROUND)
		dog.stops_left = 3
		dogs._set_out_straight(dog, end, dogs.tuning.walk_mps)
	var met: int = 0
	var ticks: int = 0
	var looked: float = 0.0
	while ticks < 60 * 12:
		await _ticks(1)
		ticks += 1
		if a.mode == VillageDogs.Mode.MEET and b.mode == VillageDogs.Mode.MEET:
			met += 1
			looked = maxf(looked, absf(a.look) + absf(b.look))
			assert_true(_flat(a.at, b.at) < dogs.tuning.meet_m + 0.1)
		elif met > 0 and a.mode != VillageDogs.Mode.MEET and b.mode != VillageDogs.Mode.MEET:
			break
	print("[DOGS] met %.1f s, %.1f m apart" % [float(met) / 60.0, _flat(a.at, b.at)])
	assert_true(met >= 60 * 2 - 10 and met <= 60 * 4 + 10, "%d ticks" % met)
	assert_eq(a.mode, VillageDogs.Mode.ROUND)
	assert_true(not a.path.is_empty() and _flat(a.target, to) < 0.01, "goes on to where it was going")


func test_clock_and_distance() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var dogs: VillageDogs = d.dogs
	for dog: VillageDogs.Dog in dogs.dogs:
		dog.left_s = 0.0
	Engine.time_scale = FAST
	await _ticks(300)
	Engine.time_scale = 1.0
	Clock.set_hour(23.0)
	await _ticks(10)
	for dog: VillageDogs.Dog in dogs.dogs:
		assert_true(_flat(dog.at, dog.home) < 0.01 and dog.pose == VillageDogs.Pose.DOWN and dog.mode == VillageDogs.Mode.REST,
				"dog %d where the hour wants it" % dog.index)
	_cam.global_position = Vector3(600.0, 0.0, 9.0)
	await _ticks(20)
	for dog: VillageDogs.Dog in dogs.dogs:
		assert_false(dog.bird.visible, "hidden far off")


func test_cost() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var dogs: VillageDogs = d.dogs
	for dog: VillageDogs.Dog in dogs.dogs:
		dog.left_s = 1.0 + float(dog.index)
	var spent: PackedInt32Array = []
	var pace: VillageSlice.Pace = VillageSlice.Pace.new()
	var space: PhysicsDirectSpaceState3D = _slice.world.get_world_3d().direct_space_state
	for i: int in range(3600):
		await _tree.physics_frame
		spent.append(dogs.last_usec)
		pace.measure(space)
		if i % 600 == 0:
			var dog: VillageDogs.Dog = dogs.dogs[(i / 600) % 3]
			_cam.global_position = dog.at + Vector3(0.0, 3.0, 6.0)
	spent.sort()
	var middle: int = spent[spent.size() / 2]
	var nearly_all: int = spent[spent.size() * 99 / 100]
	var slow: float = pace.factor()
	print("[DOGS] cost middle=%.3f ms, 99 of 100 under %.3f ms, worst=%.3f ms machine=%.2f" % [float(middle) / 1000.0,
			float(nearly_all) / 1000.0, float(spent[-1]) / 1000.0, slow])
	# a quiet machine: 0.1 and 0.4 ms (2026-12-29); three times that, and more only as far as the machine itself is slower now
	assert_true(middle < 100.0 * 3.0 * slow, "%d usec a tick on a machine %.2f times as slow" % [middle, slow])
	assert_true(nearly_all < 400.0 * 3.0 * slow, "99 of 100 ticks under %d usec on a machine %.2f times as slow" % [nearly_all, slow])
