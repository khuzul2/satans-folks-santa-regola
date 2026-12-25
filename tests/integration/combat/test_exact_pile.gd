extends TestCase
## Exact cuts, fallen bodies: corpses, parted halves and limbs rest on each other without being thrown, never touch the
## player or the living, sleep when still, and what is thrown off a parted body does not come at the eyes. Off: as before.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const TOUCH_M: float = 0.02
const SUNK_M: float = 0.04              # soft contact
const FASTEST_MPS: float = 6.5          # a body falling on a pile from standing; an overlap thrown apart is far faster

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree
var _was_enabled: bool = false
var _was_wait: int = 0


func before_each() -> void:
	_was_enabled = ExactCuts.enabled
	_was_wait = ExactCuts.tuning().wait_ticks_max
	ExactCuts.tuning().wait_ticks_max = 100000
	ExactCuts.enabled = true


func after_each() -> void:
	ExactCuts.enabled = _was_enabled
	ExactCuts.tuning().wait_ticks_max = _was_wait
	if _root != null:
		DismemberGuard.clear()
		_root.free()
		_root = null
	if _tree != null:
		var holder: Node = _tree.current_scene if _tree.current_scene != null else _tree.root
		var pile: Node = holder.get_node_or_null(ExactPile.NAME)
		if pile != null:
			pile.free()
	Game.new_game(1)
	Soul.update_effects()


func _setup() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	Rng.configure(99, 1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, -0.12)
	await _tree.physics_frame


func _spawn(at: Vector3) -> CombatActor:
	var a: CombatActor = EnemySpawner.spawn(_arena, &"en_brigand", at, true, _p.global_position, 0)
	await _tree.physics_frame
	await _tree.physics_frame
	return a


func _kill(a: CombatActor) -> void:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.direction = Vector3(0.1, 0.0, -0.3)
	a.die(info)


func _wait(n: int) -> float:
	var fastest: float = 0.0
	for i: int in range(n):
		await _tree.physics_frame
		for node: Node in _root.find_children("*", "PhysicalBone3D", true, false):
			fastest = maxf(fastest, (node as PhysicalBone3D).linear_velocity.length())
	return fastest


func _chest(a: CombatActor) -> Vector3:
	for pb: PhysicalBone3D in a.ragdoll.bones:
		if pb.get(&"bone_name") == "spine_01":
			return pb.global_position
	return a.ragdoll.bones[0].global_position


## Three fall on the same spot, the first two lying already: they come to rest one on another.
func test_corpses_rest_on_each_other_and_are_not_thrown() -> void:
	await _setup()
	var spot: Vector3 = _p.global_position + Vector3(0.0, 0.0, -3.0)
	var foes: Array[CombatActor] = []
	var fastest: float = 0.0
	for i: int in range(3):
		var a: CombatActor = await _spawn(spot)
		_kill(a)
		foes.append(a)
		fastest = maxf(fastest, await _wait(100))
	await _wait(420)
	var top: float = -INF
	var low: float = INF
	var asleep: int = 0
	var total: int = 0
	for a: CombatActor in foes:
		top = maxf(top, _chest(a).y)
		low = minf(low, _chest(a).y)
		for pb: PhysicalBone3D in a.ragdoll.bones:
			total += 1
			asleep += 1 if PhysicsServer3D.body_get_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING) else 0
			assert_true((pb.collision_mask & ExactPile.LAYER) != 0 and (pb.collision_mask & Layers.BODY) == 0, "bone masks")
	print("[PILE] test: chests %.2f..%.2f m, fastest %.2f m/s, %d of %d asleep" % [low, top, fastest, asleep, total])
	# where each falls varies with what ran before, so what is asked is contact without sinking, not who ends on top
	var pile: ExactPile = ExactPile.of(foes[0])
	var touching: int = 0
	var sunk: float = 0.0
	var excepted: int = 0
	for i: int in range(pile._groups.size()):
		for j: int in range(i + 1, pile._groups.size()):
			for x: ExactPile.Part in pile._groups[i].parts:
				for y: ExactPile.Part in pile._groups[j].parts:
					if x.body.get_collision_exceptions().has(y.body):
						excepted += 1
						continue
					var gap: float = ExactPile._gap(x, y)
					touching += 1 if gap < TOUCH_M else 0
					sunk = maxf(sunk, -gap)
	print("[PILE] test: %d pairs of two corpses touching, deepest %.3f m, %d excepted" % [touching, sunk, excepted])
	assert_true(touching > 0, "they lie against one another")
	assert_true(sunk < SUNK_M, "and not through one another: %.3f m" % sunk)
	assert_true(fastest < FASTEST_MPS, "nothing thrown: %.2f m/s" % fastest)
	assert_eq(asleep, total, "all sleep")
	assert_eq(_p.collision_mask & ExactPile.LAYER, 0, "the player does not look at them")
	for a: CombatActor in foes:
		assert_eq(a.collision_mask & ExactPile.LAYER, 0, "nor do the living")


func test_two_dying_on_one_spot_are_not_thrown_apart() -> void:
	await _setup()
	var spot: Vector3 = _p.global_position + Vector3(0.0, 0.0, -3.0)
	var a: CombatActor = await _spawn(spot)
	a.set_physics_process(false)
	var b: CombatActor = await _spawn(spot + Vector3(0.05, 0.0, 0.0))
	b.set_physics_process(false)
	b.global_position = a.global_position + Vector3(0.05, 0.0, 0.0)
	_kill(a)
	_kill(b)
	await _wait(12)                       # a body joins the pile when its ragdoll takes over, after the killing blow is seen
	var pile: ExactPile = ExactPile.of(a)
	assert_true(pile.waiting() > 0, "overlapping at the start: excepted")
	var fastest: float = await _wait(120)
	print("[PILE] test: died together, fastest %.2f m/s, %d pairs still through each other" % [fastest, pile.waiting()])
	assert_true(fastest < FASTEST_MPS, "nothing thrown: %.2f m/s" % fastest)


func test_a_limb_rests_on_a_corpse() -> void:
	await _setup()
	var spot: Vector3 = _p.global_position + Vector3(0.0, 0.0, -3.0)
	var a: CombatActor = await _spawn(spot)
	_kill(a)
	await _wait(300)
	var donor: CombatActor = await _spawn(spot + Vector3(2.5, 0.0, 0.0))
	donor.set_physics_process(false)
	assert_true((donor.get_node("Dismemberment") as Dismemberment).sever(DismemberRules.ARM_UP_L))
	await _wait(2)
	var limb: SeveredLimb = DismemberGuard.live_limbs()[0]
	limb.global_position = _chest(a) + Vector3(0.0, 0.7, 0.0)
	limb.linear_velocity = Vector3.ZERO
	limb.angular_velocity = Vector3.ZERO
	var touched: bool = false
	limb.contact_monitor = true
	limb.max_contacts_reported = 4
	for i: int in range(120):
		await _tree.physics_frame
		for other: Node3D in limb.get_colliding_bodies():
			touched = touched or other is PhysicalBone3D
	assert_true(touched, "the arm lands on the body")
	assert_true((limb.collision_layer & ExactPile.LAYER) != 0, "the arm is on the pile's layer")
	assert_true((limb.collision_mask & ExactPile.LAYER) != 0, "and looks at it")
	var piled: bool = false
	for group: ExactPile.Group in ExactPile.of(a)._groups:
		for part: ExactPile.Part in group.parts:
			piled = piled or part.body == limb
	assert_true(piled, "the arm is in a pile")


func test_switch_off_bodies_are_as_before() -> void:
	await _setup()
	ExactCuts.enabled = false
	var a: CombatActor = await _spawn(_p.global_position + Vector3(0.0, 0.0, -3.0))
	_kill(a)
	await _wait(5)
	for pb: PhysicalBone3D in a.ragdoll.bones:
		# the ragdoll's own rules (its parts collide with each other on a layer of this body's own), none of the pile's
		var own: int = pb.collision_layer & ~Layers.DEBRIS
		assert_true(own >= 1 << ActorRagdoll.SELF_BIT_FIRST, "the body's own layer: %d" % own)
		assert_eq(pb.collision_layer, Layers.DEBRIS | own)
		assert_eq(pb.collision_mask, Layers.WORLD | own)
		assert_eq(pb.collision_layer & ExactPile.LAYER, 0)
	var holder: Node = _tree.current_scene if _tree.current_scene != null else _tree.root
	assert_null(holder.get_node_or_null(ExactPile.NAME))


func test_what_is_thrown_off_never_points_at_the_eyes() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	for i: int in range(500):
		var from: Vector3 = Vector3(rng.randf_range(-3.0, 3.0), 0.0, rng.randf_range(-3.0, 3.0))
		var eye: Vector3 = Vector3(rng.randf_range(-3.0, 3.0), 1.7, rng.randf_range(-3.0, 3.0))
		var push: Vector3 = Vector3(rng.randf_range(-30.0, 30.0), rng.randf_range(-30.0, 30.0), rng.randf_range(-30.0, 30.0))
		var out: Vector3 = ExactBody.aim_push(push, from, eye, 8.0)
		var toward: Vector3 = Vector3(eye.x - from.x, 0.0, eye.z - from.z).normalized()
		assert_true(out.dot(toward) <= -7.99, "away: %.3f" % out.dot(toward))
		assert_true(is_equal_approx(out.y, push.y), "the lift stays")


## The real path: a torso parted by a killing blow in Ire, seen by the player: the upper half ends farther from the eyes
## than it began, whichever way the blade went, and is not thrown out of the lower.
func test_the_upper_half_goes_away_from_the_player() -> void:
	await _setup()
	for side: float in [-1.0, 1.0]:
		var a: CombatActor = await _spawn(_p.global_position + Vector3(side * 0.6, 0.0, -1.3))
		a.set_physics_process(false)
		var e: ExactBody = ExactBody.of(a)
		var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, DismemberRules.TORSO)
		var at: Vector3 = a.skeleton.global_transform * line[0].lerp(line[1], 0.3)
		var blow: BladePlane.Blow = BladePlane.Blow.new()
		blow.wound = ExactCuts.tuning().class_for(&"wpn_sword", Enums.TAG_SLASH)
		blow.may_sever = true
		blow.eye = _p.camera.global_position
		# the cut's normal leans at the eyes, the worst case
		var toward: Vector3 = (blow.eye - at) * Vector3(1.0, 0.0, 1.0)
		blow.plane = Plane((Vector3.UP + toward.normalized()).normalized(), at)
		blow.along = toward.normalized().cross(Vector3.UP)
		blow.contact = at
		blow.drawn = [PackedVector3Array([at - blow.along * 0.3, at + blow.along * 0.3])]
		var info: HitInfo = HitInfo.new()
		info.attacker_id = &"player"
		info.kind = Enums.MoveKind.HEAVY
		info.damage = 42.0
		info.tags = Enums.TAG_SLASH
		info.is_ire = true
		info.direction = -toward.normalized()
		var result: HitResult = HitResult.new()
		result.outcome = Enums.HitOutcome.HIT
		result.part = Enums.BodyPart.TORSO
		result.killed = true
		result.damage_dealt = 40.0
		_kill(a)
		assert_true(e.on_hit(blow, info, result))
		e.flush()
		assert_not_null(e.last_piece, "parted")
		if e.last_piece == null:
			continue
		var upper: ActorRagdoll = e.last_piece.get_meta(&"ragdoll")
		var start: float = _flat_to_eye(upper.bones[0].global_position)
		var fastest: float = 0.0
		var nearest: float = start
		for i: int in range(120):
			await _tree.physics_frame
			nearest = minf(nearest, _flat_to_eye(upper.bones[0].global_position))
			for pb: PhysicalBone3D in upper.bones:
				fastest = maxf(fastest, pb.linear_velocity.length())
		print("[PILE] test: upper half %.2f m off the eyes, then nearest %.2f, last %.2f, fastest %.2f m/s" % [start, nearest,
				_flat_to_eye(upper.bones[0].global_position), fastest])
		assert_true(nearest > start - 0.15, "never at the eyes: %.2f then %.2f" % [start, nearest])
		assert_true(fastest < FASTEST_MPS, "not thrown out of its other half: %.2f m/s" % fastest)


func _flat_to_eye(point: Vector3) -> float:
	var v: Vector3 = point - _p.camera.global_position
	return Vector2(v.x, v.z).length()
