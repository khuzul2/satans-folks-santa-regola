extends AiTestBase
## P3-W: the standoff. A villager that stands still (a dummy's brain on its body, physics on) is not carried by the player's lunge or walk,
## the player does not walk through a live enemy, nobody lunges into the player, and a body put down too near steps out: never faster than a
## plausible step.

const STEP_MPS: float = 2.5
const MAX_STEP_M: float = STEP_MPS / 60.0 + 0.002
const STILL_M: float = 0.02
const WALK_STEP_M: float = 5.0 / 60.0         # no more than a brisk walk, blows and all
const CONTACT_M: float = 0.6                 # player capsule 0.3 + actor capsule 0.32, less a little
const KNIFE_STAND_M: float = 0.8             # between the centres: the knife's blade reaches a body from here
const ACTORS: Array[StringName] = [&"en_villager", &"en_revived", &"en_elite_revived", &"en_struck", &"en_elite_struck", &"en_straw_man",
		&"en_penitent", &"en_cross_bearer", &"en_zealot", &"en_thrall", &"en_sister", &"en_brigand", &"en_elite_brigand", &"en_watchman",
		&"en_shade", &"en_demon", &"en_wolf_timber", &"en_dummy"]

var _v: CombatActor
var _walls: Array[Node] = []
var _moved: float = 0.0
var _step: float = 0.0
var _gap: float = 0.0
var _hits: Array[int] = [0]


func after_each() -> void:
	for w: Node in _walls:
		w.queue_free()
	_walls.clear()
	super.after_each()


func _setup(dist: float, id: StringName = &"en_villager") -> void:
	await make_world(7)
	player.combat.equip_slot(0)                     # the knife
	await frames(30)
	_v = spawn(id, Vector3(0.0, 0.05, -dist))
	_v.health = 9999.0
	_v.archetype = _v.archetype.duplicate() as ArchetypeDef
	_v.archetype.stagger_step_m = 0.0               # a hurt body's own step back is not what is measured here
	_v.brain = DummyBrain.new()                     # still: whatever moves it now is not its own walking
	_v.brain.setup(_v)
	_hits = [0]
	var hits: Array[int] = _hits
	player.hit_landed.connect(func(_i: HitInfo, _r: HitResult, _p: Vector3) -> void: hits[0] += 1)


func _gap_now() -> float:
	var d: Vector3 = _v.global_position - player.global_position
	d.y = 0.0
	return d.length()


## `script` gives the command of each frame; what the villager did is left in _moved, _step (longest in one frame) and _gap (nearest).
func _run(count: int, script: Callable) -> void:
	var start: Vector3 = _v.global_position
	var last: Vector3 = start
	_step = 0.0
	_gap = _gap_now()
	for f: int in range(count):
		var cmd: PlayerCommand = script.call(f)
		player.feed(cmd)
		await frames(1)
		_step = maxf(_step, Vector2(_v.global_position.x - last.x, _v.global_position.z - last.z).length())
		last = _v.global_position
		_gap = minf(_gap, _gap_now())
	_moved = Vector2(last.x - start.x, last.z - start.z).length()


func _heavy(f: int) -> PlayerCommand:
	var held: Array[StringName] = []
	var pressed: Array[StringName] = []
	if f < 45:
		held.append(InputActions.ATTACK)
	if f == 0:
		pressed.append(InputActions.ATTACK)
	return PlayerCommand.make(Vector2.ZERO, held, pressed)


func _walk(_f: int) -> PlayerCommand:
	return PlayerCommand.make(Vector2(0.0, 1.0))


func _idle(_f: int) -> PlayerCommand:
	return PlayerCommand.make()


func test_a_lunge_does_not_carry_a_still_villager() -> void:
	for spec: Vector2 in [Vector2(1.0, 0.0), Vector2(0.8, 0.0), Vector2(1.4, 0.0), Vector2(1.0, 25.0), Vector2(0.9, 15.0), Vector2(1.6, 60.0)]:
		await _setup(spec.x)
		var p0: Vector3 = player.global_position
		player.set_look(deg_to_rad(spec.y), -0.3)
		await _run(150, _heavy)
		print("[STAND] heavy dist %.2f yaw %.0f: villager moved %.3f m, step %.3f, gap %.3f, player moved %.3f, hits %d" % [spec.x, spec.y, _moved, _step, _gap, player.global_position.distance_to(p0), _hits[0]])
		assert_true(_moved < STILL_M, "heavy at %.2f m, %.0f deg: the villager was carried %.3f m" % [spec.x, spec.y, _moved])
		assert_true(_step <= MAX_STEP_M, "heavy at %.2f m: a step of %.3f m in one frame" % [spec.x, _step])
		assert_true(_gap >= minf(CONTACT_M, spec.x), "heavy at %.2f m: the centres came to %.3f m" % [spec.x, _gap])


func test_the_player_does_not_walk_through_a_live_villager() -> void:
	await _setup(1.5)
	await _run(150, _walk)
	print("[STAND] walk into: villager moved %.3f m, step %.3f, gap %.3f, player z %.3f" % [_moved, _step, _gap, player.global_position.z])
	assert_true(_moved < STILL_M, "the villager was pushed %.3f m" % _moved)
	assert_true(_gap >= CONTACT_M, "the player went in to %.3f m" % _gap)
	assert_true(player.global_position.z > _v.global_position.z, "the player is still on his side of the villager")


func test_a_lunging_body_ends_at_its_standoff() -> void:
	await _setup(2.5)
	var p0: Vector3 = player.global_position
	_v.lunge(player.global_position - _v.global_position, 8.0)
	_gap = _gap_now()
	for f: int in range(60):
		_v.lunge(player.global_position - _v.global_position, 8.0)
		await frames(1)
		_gap = minf(_gap, _gap_now())
	print("[STAND] lunge at the player: gap %.3f, player moved %.3f" % [_gap, player.global_position.distance_to(p0)])
	assert_true(_gap >= _v.archetype.standoff_m - 0.01, "the lunge carried it to %.3f m" % _gap)
	assert_true(player.global_position.distance_to(p0) < STILL_M, "the lunge shoved the player")


func test_a_body_put_down_too_near_steps_out() -> void:
	await _setup(1.5)
	var p0: Vector3 = player.global_position
	_v.global_position = Vector3(0.0, _v.global_position.y, -0.45)
	await _run(60, _idle)
	print("[STAND] too near: moved %.3f m, step %.3f, gap now %.3f, player moved %.3f" % [_moved, _step, _gap_now(), player.global_position.distance_to(p0)])
	assert_true(player.global_position.distance_to(p0) < STILL_M, "the player was thrown %.3f m" % player.global_position.distance_to(p0))
	assert_true(_step <= MAX_STEP_M, "a step of %.3f m in one frame" % _step)
	assert_true(_gap_now() >= _v.archetype.standoff_m - 0.02, "still %.3f m from the player" % _gap_now())


## The physics server counts collision exceptions: one added every frame would leave the villager walk-through for ever.
func test_one_exception_while_overlapped_and_none_after() -> void:
	await _setup(1.5)
	_v.set_physics_process(false)
	_v.global_position = Vector3(0.0, _v.global_position.y, -0.3)
	await _run(30, _idle)
	assert_eq(player.get_collision_exceptions().size(), 1, "one exception while the two overlap")
	_v.global_position = Vector3(0.0, _v.global_position.y, -1.5)
	await _run(1, _idle)
	assert_eq(player.get_collision_exceptions().size(), 0, "none on the frame after it has stepped out")
	_v.global_position = Vector3(0.0, _v.global_position.y, -0.3)
	await _run(5, _idle)
	_v.queue_free()
	await frames(2)
	assert_eq(player.get_collision_exceptions().size(), 0, "none for an actor that has left the tree")


## The two capsules of this body and of the player touching.
func _touching() -> float:
	return player.tuning.radius + _v.capsule_radius


func test_no_archetype_comes_inside_the_players_capsule() -> void:
	var bad: PackedStringArray = PackedStringArray()
	for id: StringName in ACTORS:
		await _setup(2.5, id)
		var p0: Vector3 = player.global_position
		var at: float = 9.0
		var step: float = 0.0
		var last: Vector3 = _v.global_position
		for f: int in range(60):
			_v.lunge(player.global_position - _v.global_position, 8.0)
			await frames(1)
			at = minf(at, _gap_now())
		var lunged: float = player.global_position.distance_to(p0)
		_v.global_position = Vector3(0.0, _v.global_position.y, -0.45)
		last = _v.global_position
		for f: int in range(90):
			await frames(1)
			step = maxf(step, Vector2(_v.global_position.x - last.x, _v.global_position.z - last.z).length())
			last = _v.global_position
		var out: float = _gap_now()
		var thrown: float = player.global_position.distance_to(p0)
		print("[STAND] %s capsule %.2f: lunge gap %.3f, stepped out to %.3f (step %.3f), player moved %.3f" % [id, _v.capsule_radius, at, out, step, thrown])
		if at < _touching() or out < _touching() - 0.005:
			bad.append("%s came to %.2f / %.2f m, the capsules touch at %.2f" % [id, at, out, _touching()])
		if lunged > STILL_M or thrown > STILL_M:
			bad.append("%s moved the player %.3f m" % [id, maxf(lunged, thrown)])
		if step > MAX_STEP_M:
			bad.append("%s stepped %.3f m in a frame" % [id, step])
	assert_true(bad.is_empty(), ", ".join(bad))


func test_the_straw_mans_pounce_ends_outside_the_player() -> void:
	await make_world(7)
	_v = spawn(&"en_straw_man", Vector3(0.0, 0.05, -3.0), true)
	_v.health = 9999.0
	player.set_look(PI, 0.0)                      # turned away: it is not held
	await frames(5)
	var p0: Vector3 = player.global_position
	var brain: StrawBrain = _v.brain as StrawBrain
	_gap = _gap_now()
	for f: int in range(120):
		brain._pounce_left_s = 1.0
		await frames(1)
		_gap = minf(_gap, _gap_now())
	print("[STAND] straw pounce: gap %.3f, player moved %.3f" % [_gap, player.global_position.distance_to(p0)])
	assert_true(_gap >= _touching() - 0.005, "the pounce carried it to %.3f m (capsules touch at %.2f)" % [_gap, _touching()])
	assert_true(_gap < 1.2, "it did pounce at him (%.2f m)" % _gap)
	assert_true(player.global_position.distance_to(p0) < STILL_M, "the pounce shoved the player %.3f m" % player.global_position.distance_to(p0))


func _wall(at: Vector3, size: Vector3) -> void:
	var wall: StaticBody3D = StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	tree.root.add_child(wall)
	wall.global_position = at
	_walls.append(wall)


func test_a_knocked_down_enemy_does_not_hold_the_player_in() -> void:
	await _setup(0.8)
	for x: float in [-0.53, 0.53]:                    # a dead end 0.86 m wide: nobody gets past a standing body
		_wall(Vector3(x, 1.0, -1.0), Vector3(0.2, 2.0, 4.0))
	_wall(Vector3(0.0, 1.0, 0.6), Vector3(1.2, 2.0, 0.2))
	await frames(5)
	await _run(60, _walk)
	assert_true(player.global_position.z > _v.global_position.z, "standing, it holds him in (player z %.2f)" % player.global_position.z)
	_v.knock_down(Vector3.BACK)
	await frames(2)
	assert_true((_v.collision_layer & Layers.BODY) != 0, "it is still on the body layer for doors, projectiles and triggers")
	var q: PhysicsPointQueryParameters3D = PhysicsPointQueryParameters3D.new()
	q.position = _v.global_position + Vector3.UP * 0.8
	q.collision_mask = Layers.BODY
	var found: bool = false
	for hit: Dictionary in player.get_world_3d().direct_space_state.intersect_point(q):
		var who: Object = hit["collider"]
		found = found or who == _v
	assert_true(found, "a query for bodies finds it")
	var before: float = _v.health
	blow(_v, hit_info(5.0, 0.0, Enums.BodyPart.TORSO))
	assert_true(_v.health < before, "a blow still lands on it")
	await _run(60, _walk)
	print("[STAND] corner: player z %.2f, villager z %.2f body %d" % [player.global_position.z, _v.global_position.z, _v.body])
	assert_true(player.global_position.z < -1.8, "he walks out over it (player z %.2f)" % player.global_position.z)
	await wait_for(func() -> bool: return _v.body == CombatActor.Body.LIVE, 200)
	await frames(2)
	assert_eq(player.get_collision_exceptions().size(), 0, "up again and behind him, it is solid")


func test_the_step_back_stays_near_the_shortest_blade() -> void:
	var space: ActorSpaceTuning = ActorSpaceTuning.load_default()
	var limit: float = space.step_back_limit_m()
	assert_true(absf(limit - 1.15) < 0.001, "knife reach 0.9 m and 0.25 m past it (%.2f)" % limit)


func test_a_corpse_against_a_wall_stays_put() -> void:
	await _setup(0.75)
	_wall(Vector3(0.0, 1.0, -1.25), Vector3(3.0, 2.0, 0.2))           # its back is to a wall: it cannot be carried off the camera
	await frames(5)
	var p0: Vector3 = player.global_position
	_v.health = 0.0
	_v.die(hit_info(9999.0, 60.0, Enums.BodyPart.TORSO, Enums.MoveKind.HEAVY, Enums.TAG_FIRE))
	await _run(180, _idle)
	print("[STAND] corpse at a wall: z %.2f, player moved %.3f" % [_v.global_position.z, player.global_position.distance_to(p0)])
	assert_eq(_v.body, CombatActor.Body.DEAD)
	assert_true(_v.global_position.z > -1.15 and _v.global_position.z < 0.0, "it is still this side of the wall (z %.2f)" % _v.global_position.z)
	assert_true(player.global_position.distance_to(p0) < STILL_M, "the player was moved %.3f m" % player.global_position.distance_to(p0))


func test_four_enemies_crowding_him_in_a_corner_never_throw_him() -> void:
	await make_world(7)
	player.combat.equip_slot(0)
	_wall(Vector3(0.6, 1.0, 0.0), Vector3(0.2, 2.0, 4.0))             # right and back: a corner
	_wall(Vector3(0.0, 1.0, 0.6), Vector3(4.0, 2.0, 0.2))
	await frames(30)
	var crowd: Array[CombatActor] = []
	for spot: Vector3 in [Vector3(0.0, 0.05, -1.2), Vector3(-0.9, 0.05, -0.9), Vector3(-1.3, 0.05, -0.1), Vector3(-0.2, 0.05, -2.0)]:
		var a: CombatActor = spawn(&"en_struck", spot, true)
		a.health = 9999.0
		crowd.append(a)
	var hits: Array[int] = [0]
	player.hit_landed.connect(func(_i: HitInfo, _r: HitResult, _p: Vector3) -> void: hits[0] += 1)
	var thrown: float = 0.0
	var last: Vector3 = player.global_position
	for f: int in range(480):                         # still: they close on him and strike
		Game.state.player.wound_points = 0              # he is not to fall in this test
		await frames(1)
		thrown = maxf(thrown, Vector2(player.global_position.x - last.x, player.global_position.z - last.z).length())
		last = player.global_position
	var still: float = thrown
	var swung: Array[int] = [0]
	player.combat.move_started.connect(func(_id: StringName) -> void: swung[0] += 1)
	var presses: int = 0
	for f: int in range(600):                         # he fights: a light blow every 3/4 s at whoever is nearest, stepping in when it stands off
		var near: CombatActor = crowd[0]
		for a: CombatActor in crowd:
			if a.global_position.distance_to(player.global_position) < near.global_position.distance_to(player.global_position):
				near = a
		var to: Vector3 = near.global_position - player.global_position
		player.set_look(atan2(-to.x, -to.z), -0.35)
		var pressed: Array[StringName] = []
		var held: Array[StringName] = []
		if f % 45 == 0:
			pressed.append(InputActions.ATTACK)
			presses += 1
			player.stamina.value = player.tuning.stamina_max   # what is asked here is whether the four stop him, not his breath
		if f % 45 < 6:
			held.append(InputActions.ATTACK)
		# Standing still, a centimetre in where they started decided between 0 and 13 blows: the nearest one waited out of the knife's reach.
		var step_in: Vector2 = Vector2(0.0, 1.0) if Vector2(to.x, to.z).length() > KNIFE_STAND_M else Vector2.ZERO
		player.feed(PlayerCommand.make(step_in, held, pressed))
		Game.state.player.wound_points = 0
		await frames(1)
		thrown = maxf(thrown, Vector2(player.global_position.x - last.x, player.global_position.z - last.z).length())
		last = player.global_position
	var gaps: PackedStringArray = PackedStringArray()
	for a: CombatActor in crowd:
		gaps.append("%.2f" % a.global_position.distance_to(player.global_position))
	print("[STAND] crowd at %s, player state %d" % [", ".join(gaps), player.state_id])
	print("[STAND] corner crowd: longest step of the player %.3f m still, %.3f m fighting, blows landed %d" % [still, thrown, hits[0]])
	assert_true(still <= MAX_STEP_M, "a still player was moved %.3f m in a frame" % still)
	assert_true(thrown <= WALK_STEP_M, "he was moved %.3f m in a frame" % thrown)
	assert_eq(swung[0], presses, "every press swings")
	assert_true(hits[0] >= 3, "he can always fight (%d blows landed)" % hits[0])


## Doors, projectiles and triggers find a knocked-down enemy as before: only the player walks over it.
func test_a_door_a_projectile_and_a_trigger_still_find_a_knocked_down_enemy() -> void:
	await _setup(3.0)
	_v.knock_down(Vector3.FORWARD)
	await frames(20)
	assert_eq(_v.body, CombatActor.Body.KNOCKDOWN)
	var door: Door = Door.new()                       # a leaf 1 m long whose swing passes over him
	door.door_id = &"door_test"
	door.interactable = Interactable.new()
	door.add_child(door.interactable)
	var leaf: CollisionShape3D = CollisionShape3D.new()
	var panel: BoxShape3D = BoxShape3D.new()
	panel.size = Vector3(1.0, 2.0, 0.1)
	leaf.shape = panel
	leaf.position = Vector3(0.5, 1.0, 0.0)
	door.add_child(leaf)
	root.add_child(door)
	door.global_position = _v.global_position - Vector3(0.6, 0.0, 0.0).rotated(Vector3.UP, 0.8)
	_walls.append(door)
	var trigger: Area3D = Area3D.new()
	trigger.collision_layer = 0
	trigger.collision_mask = Layers.BODY
	var cell: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(0.5, 0.5, 0.5)
	cell.shape = box
	trigger.add_child(cell)
	root.add_child(trigger)
	trigger.global_position = _v.global_position + Vector3.UP * 0.5
	_walls.append(trigger)
	await frames(5)
	assert_true(door._swing_blocked(0.8), "the door halts against him")
	assert_true(trigger.get_overlapping_bodies().has(_v), "an area that watches bodies sees him")
	door.global_position = Vector3(0.0, -20.0, 0.0)      # out of the line of the shot
	await frames(3)
	var zone: HitZone = _v.zones[0]
	var at: Vector3 = zone.global_position
	var before: float = _v.health
	var from: Vector3 = at + Vector3(0.0, 1.5, 1.5)
	var info: HitInfo = Projectile.default_hit(&"proj_arrow", &"player", Enums.Faction.VILLAGE)
	Projectile.fire(root, &"proj_arrow", from, (at - from).normalized() * 40.0, info, player)
	await frames(30)
	assert_true(_v.health < before, "an arrow hits him (health %.0f of %.0f)" % [_v.health, before])
	ProjectilePool.reset()


func test_the_player_shoves_one_down_and_walks_out_through_four() -> void:
	await make_world(7)
	_wall(Vector3(0.6, 1.0, 0.0), Vector3(0.2, 2.0, 4.0))             # right and back: a corner
	_wall(Vector3(0.0, 1.0, 0.6), Vector3(4.0, 2.0, 0.2))
	await frames(30)
	var crowd: Array[CombatActor] = []
	for spot: Vector3 in [Vector3(0.0, 0.05, -0.68), Vector3(-0.68, 0.05, 0.05), Vector3(-0.72, 0.05, -0.68), Vector3(-1.35, 0.05, -0.35)]:
		var a: CombatActor = spawn(&"en_struck", spot)
		a.brain = DummyBrain.new()                   # they stand: what holds him is their bodies
		a.brain.setup(a)
		a.in_wave = true
		crowd.append(a)
	await frames(5)
	for f: int in range(45):
		player.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
		await frames(1)
	assert_true(player.global_position.z > -0.2, "the four hold him in (player z %.2f)" % player.global_position.z)
	var shove: Array[StringName] = [InputActions.SHOVE]
	player.feed(PlayerCommand.make(Vector2.ZERO, shove, shove))
	var down: int = await wait_for(func() -> bool: return crowd[0].body == CombatActor.Body.KNOCKDOWN, 60)
	assert_true(down >= 0, "the shove puts the one in front down (body %d)" % crowd[0].body)
	for f: int in range(75):
		player.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
		await frames(1)
	print("[STAND] shoved out: player at %s, the shoved one %s body %d" % [player.global_position, crowd[0].global_position, crowd[0].body])
	assert_true(player.global_position.z < -1.6, "he walks out over it (player z %.2f)" % player.global_position.z)


## P3-W2: with no breath and four live enemies round him in a corner, a player who only pushes outwards gets out, and they never move him.
func test_an_exhausted_player_pushes_out_of_a_corner() -> void:
	await make_world(7)
	_wall(Vector3(0.6, 1.0, 0.0), Vector3(0.2, 2.0, 4.0))             # right and back: a corner
	_wall(Vector3(0.0, 1.0, 0.6), Vector3(4.0, 2.0, 0.2))
	await frames(30)
	var spots: Array[Vector3] = [Vector3(0.0, 0.05, -1.0), Vector3(-1.0, 0.05, 0.0), Vector3(-0.8, 0.05, -0.8), Vector3(-1.7, 0.05, -0.5)]
	var ids: Array[StringName] = [&"en_struck", &"en_straw_man", &"en_revived", &"en_straw_man"]
	for i: int in range(spots.size()):
		var a: CombatActor = spawn(ids[i], spots[i], true)
		a.health = 9999.0
	await frames(30)                                  # they close on him
	player.set_look(deg_to_rad(45.0), 0.0)            # out of the corner, between the walls
	var start: Vector3 = player.global_position
	var way: Vector3 = -player.global_transform.basis.z
	var last: Vector3 = start
	var longest: float = 0.0
	var back: float = 0.0
	var out: int = -1
	for f: int in range(300):
		player.stamina.value = 0.0
		Game.state.player.wound_points = 0
		player.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
		await frames(1)
		var step: Vector3 = player.global_position - last
		step.y = 0.0
		longest = maxf(longest, step.length())
		back = maxf(back, -step.dot(way))
		last = player.global_position
		if Vector2(last.x - start.x, last.z - start.z).length() >= 3.0:
			out = f + 1
			break
	print("[STAND] exhausted push out: 3 m after %.2f s, longest step %.3f m, most backwards %.3f m" % [float(out) / 60.0, longest, back])
	assert_true(out > 0, "he is 3 m away within 5 s (got %.2f m)" % Vector2(last.x - start.x, last.z - start.z).length())
	assert_true(longest <= WALK_STEP_M, "no step longer than a brisk walk (%.3f m)" % longest)
	assert_true(back <= 0.01, "nothing threw him back (%.3f m in a frame)" % back)

