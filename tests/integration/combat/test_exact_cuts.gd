extends TestCase
## Trial "exact cuts": the player's arming sword on en_brigand through the real swing. Off: today's game. On: a gash along
## the drawn blade, on the skin, in rest space; killing limb blows sever outside Ire; the torso parts only in Ire;
## children never.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const APART_MIN_M: float = 0.7          # measured 1.05; with the old upward push 0.40
const SWORD_SLOT: int = 4
# en_brigand's bodies (arch_brigand model_candidates): each case takes the one, and the place, where its situation occurs
const PLATED: int = 0                   # iron helm, breast and back plate, shoulder plates, buckler
const HATTED: int = 1                   # felt hat, buckler
const BARE: int = 2                     # cloth hood: nothing on chest or head

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree
var _was_enabled: bool = false
var _was_min: float = 0.0
var _was_wait: int = 0


func before_each() -> void:
	_was_enabled = ExactCuts.enabled
	_was_min = ExactCuts.tuning().sever_min_damage
	_was_wait = ExactCuts.tuning().wait_ticks_max
	ExactCuts.tuning().wait_ticks_max = 100000    # headless ticks run faster than the worker: a test waits for the slice
	ExactCuts.enabled = true
	ExactCuts.tuning().sever_min_damage = 1.0      # any killing blow of the chain's first light counts, unless a test says so


func after_each() -> void:
	ExactCuts.enabled = _was_enabled
	ExactCuts.tuning().sever_min_damage = _was_min
	ExactCuts.tuning().wait_ticks_max = _was_wait
	ExactCuts.tuning().steady_ticks = 0
	if _root != null:
		DismemberGuard.clear()
		_root.queue_free()
		_root = null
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
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(SWORD_SLOT)
	for i: int in range(3):
		await _tree.physics_frame
	_step(40)


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		Clock.advance(DT)
		Soul.update_effects()
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(DT)


func _brigand(health: float, parts: Array[Enums.BodyPart], variant: int = PLATED, away: float = 1.0) -> CombatActor:
	var a: CombatActor = EnemySpawner.spawn(_arena, &"en_brigand", _p.global_position + Vector3(0.0, 0.0, -away), true,
			_p.global_position, variant)
	await _tree.physics_frame
	await _tree.physics_frame
	a.set_physics_process(false)
	a.health = health
	for z: HitZone in a.zones:
		if not parts.has(z.part):
			z.collision_layer = 0
	await _tree.physics_frame
	return a


## Swings until the brigand takes a blow (at most `tries`); true when it did.
## `at_once`: the slice is waited for before any tick passes, so that what is measured of the fall does not depend on how
## busy the machine is (in play a slice later than wait_ticks_max is given up).
func _swing(a: CombatActor, tries: int = 6, at_once: bool = false) -> bool:
	var had: int = a.hits_taken
	for i: int in range(tries):
		_p.stamina.value = 100.0
		_p.stamina.winded_left = 0.0
		var held: Array[StringName] = [InputActions.ATTACK]
		_step(1, PlayerCommand.make(Vector2.ZERO, held, held))
		_step(45)
		if a.hits_taken > had:
			if at_once:
				_exact(a).flush()
			for k: int in range(6):
				await _tree.physics_frame
			await _applied(_exact(a))
			return true
		await _tree.physics_frame
	return false


## Headless frames are faster than the worker: wait until a slice on its way is applied.
func _applied(e: ExactBody) -> void:
	var deadline: int = Time.get_ticks_msec() + 5000
	while e != null and e.pending() and Time.get_ticks_msec() < deadline:
		await _tree.physics_frame
	for k: int in range(2):
		await _tree.physics_frame


func _exact(a: CombatActor) -> ExactBody:
	return a.get_node_or_null(ExactBody.NAME) as ExactBody


func _cede() -> void:
	_p.wounds._set_points(5)
	_p.wounds.note_combat()
	_step(2)
	var held: Array[StringName] = [InputActions.CEDE]
	_step(30, PlayerCommand.make(Vector2.ZERO, held, [] as Array[StringName]))
	_step(1)


func _body(a: CombatActor) -> MeshInstance3D:
	return (a.get_node("Dismemberment") as Dismemberment).body_mesh()


func _surface_distance(mesh: ArrayMesh, posed: PackedVector3Array, point: Vector3) -> float:
	var src: MeshSlicer.Source = MeshSlicer.read(mesh)
	var at: PackedVector3Array = posed if not posed.is_empty() else src.verts
	var best: float = INF
	for t: int in range(0, src.indices.size(), 3):
		var a: Vector3 = at[src.indices[t]]
		var b: Vector3 = at[src.indices[t + 1]]
		var c: Vector3 = at[src.indices[t + 2]]
		var n: Vector3 = (b - a).cross(c - a)
		if n.length_squared() < 1e-14:
			continue
		n = n.normalized()
		var flat: Vector3 = point - n * n.dot(point - a)
		var bary: Vector3 = Geometry3D.get_triangle_barycentric_coords(flat, a, b, c)
		if bary.x >= -0.001 and bary.y >= -0.001 and bary.z >= -0.001:
			best = minf(best, point.distance_to(flat))
		else:
			for edge: PackedVector3Array in [PackedVector3Array([a, b]), PackedVector3Array([b, c]), PackedVector3Array([c, a])]:
				best = minf(best, point.distance_to(Geometry3D.get_closest_point_to_segment(point, edge[0], edge[1])))
	return best


## One brigand struck by the real swing until dead, in Ire, at its arms: what the game booked and drew from its dice.
## `feature`: false leaves every line of the trial out of the path (no actor is listed, and the weapon is another).
func _killed_arm(feature: bool) -> Dictionary:
	var ids: Array[StringName] = ExactCuts.tuning().actor_ids
	var weapon: StringName = ExactCuts.tuning().weapon_id
	if not feature:
		ExactCuts.tuning().actor_ids = [] as Array[StringName]
		ExactCuts.tuning().weapon_id = &"none"
	await _setup()
	var a: CombatActor = await _brigand(60.0, [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R])
	_cede()
	var damage: Array[float] = []
	a.damaged.connect(func(_i: HitInfo, r: HitResult) -> void: damage.append(r.damage_dealt))
	for i: int in range(6):
		if a.is_dead():
			break
		await _swing(a)
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	var out: Dictionary = {"damage": damage, "health": a.health, "mask": d.severed_mask, "limbs": d.limbs_made,
			"rng": Rng.stream(d.tuning.rng_stream).state, "dead": a.is_dead(), "exact": _exact(a) != null,
			"mesh": _body(a).mesh.resource_path, "blow": a.exact_blow == null}
	ExactCuts.tuning().actor_ids = ids
	ExactCuts.tuning().weapon_id = weapon
	DismemberGuard.clear()
	_root.free()
	_root = null
	return out


func test_switch_off_changes_nothing() -> void:
	ExactCuts.enabled = false
	var off: Dictionary = await _killed_arm(true)
	var without: Dictionary = await _killed_arm(false)
	print("[EXACT] switch off: %s" % off)
	var dead: bool = off["dead"]
	var mask: int = off["mask"]
	assert_true(dead and mask != 0, "the run severs: %s" % off)
	var made: bool = off["exact"]
	assert_false(made, "no ExactBody")
	assert_eq(off, without, "the same damage, health, mask, limbs and dice as without the feature")


## With the switch off a severed limb of a two-surface body (demons and shades have eyes) is drawn as on main.
func test_switch_off_two_surface_bodies_sever_as_before() -> void:
	ExactCuts.enabled = false
	await _setup()
	for id: StringName in [&"en_demon", &"en_shade"]:
		var a: CombatActor = EnemySpawner.spawn(_arena, id, _p.global_position + Vector3(0.0, 0.0, -2.0), true,
				_p.global_position, 0)
		await _tree.physics_frame
		await _tree.physics_frame
		a.set_physics_process(false)
		var d: Dismemberment = a.get_node_or_null("Dismemberment") as Dismemberment
		assert_not_null(d, "%s can be cut" % id)
		if d == null:
			continue
		var body: MeshInstance3D = d.body_mesh()
		assert_true(body.mesh.get_surface_count() > 1, "%s has a second surface" % id)
		var parent: Node = d.limb_parent()
		var had: Array[Node] = parent.get_children()
		assert_true(d.sever(DismemberRules.ARM_UP_L), "%s severs" % id)
		for child: Node in parent.get_children():
			var limb: SeveredLimb = child as SeveredLimb
			if limb == null or had.has(limb):
				continue
			var mesh: MeshInstance3D = limb.mesh_instance()
			if body.material_override == null:
				assert_eq(mesh.material_override, body.get_active_material(0), "%s: one material over the limb" % id)
				for s: int in range(mesh.mesh.get_surface_count()):
					assert_null(mesh.get_surface_override_material(s), "%s: no surface override" % id)
			else:
				assert_eq(mesh.material_override, body.material_override, "%s: the body's override" % id)
		a.free()
		DismemberGuard.clear()


## A hand-made blow is the arming sword's.
func _arm(blow: BladePlane.Blow) -> void:
	blow.wound = ExactCuts.tuning().class_for(&"wpn_sword", Content.weapon(&"wpn_sword").tags)
	blow.may_sever = true


class Cue extends RefCounted:
	var blow: BladePlane.Blow
	var info: HitInfo
	var result: HitResult


## An arm blow by hand through ExactBody, severing (no sword: the slice is left pending).
func _blow_at_arm(a: CombatActor) -> Cue:
	var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, DismemberRules.ARM_UP_L)
	var at: Vector3 = a.skeleton.global_transform * line[0].lerp(line[1], 0.5)
	var axis: Vector3 = (a.skeleton.global_transform.basis * (line[1] - line[0])).normalized()
	var blow: BladePlane.Blow = BladePlane.Blow.new()
	_arm(blow)
	blow.plane = Plane((axis + Vector3(0.0, 0.25, 0.2)).normalized(), at)
	blow.eye = _p.camera.global_position
	blow.along = axis.cross((at - blow.eye).normalized()).normalized()
	blow.contact = at
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.kind = Enums.MoveKind.HEAVY
	info.damage = 42.0
	info.tags = Enums.TAG_SLASH
	info.is_ire = true
	info.direction = Vector3.FORWARD
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = Enums.BodyPart.ARM_L
	result.killed = true
	result.wants_sever = true
	result.damage_dealt = 40.0
	var out: Cue = Cue.new()
	out.blow = blow
	out.info = info
	out.result = result
	return out


func test_no_mesh_is_read_back_at_a_blow() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.ARM_L])
	var warm: Node = a.get_node_or_null(ExactBody.WARM_NAME)
	assert_not_null(warm, "the shaders and a clot are drawn once at spawn")
	if warm != null:
		assert_eq(warm.find_children("*", "MeshInstance3D", false, false).size(), 4)
	var had: int = MeshSlicer.readbacks
	var e: ExactBody = ExactBody.of(a)
	var parts: Cue = _blow_at_arm(a)
	assert_true(e.on_hit(parts.blow, parts.info, parts.result))
	e.flush()
	assert_not_null(e.last_piece, "severed")
	MeshSlicer.read(_body(a).mesh as ArrayMesh)
	assert_eq(MeshSlicer.readbacks, had, "no surface_get_arrays at the hit, the cut or after it")


func test_the_prewarmed_skin_shader_stays_in_memory() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.ARM_L])
	assert_not_null(a.get_node_or_null(ExactBody.WARM_NAME), "drawn once at spawn")
	for i: int in range(120):
		if a.get_node_or_null(ExactBody.WARM_NAME) == null:
			break
		await _tree.process_frame
	assert_null(a.get_node_or_null(ExactBody.WARM_NAME), "the speck is gone")
	assert_null(a.get_node_or_null(ExactBody.NAME), "never wounded")
	assert_true(ResourceLoader.has_cached(ExactWounds.FILM_SHADER_PATH),       # the shader of the brigands' bodies
			"held: a freed shader is compiled again at the first wound, and the picture stops")


func test_a_slice_that_is_not_ready_is_not_waited_for() -> void:
	await _setup()
	ExactCuts.tuning().wait_ticks_max = 1
	var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.ARM_L])
	var e: ExactBody = ExactBody.of(a)
	var mesh: Mesh = _body(a).mesh
	var parts: Cue = _blow_at_arm(a)
	ExactBody.stats.clear()
	assert_true(e.on_hit(parts.blow, parts.info, parts.result))
	assert_false(e.finish(), "not ready at once, and no waiting for it")
	assert_true(e.pending())
	e._physics_process(DT)                       # the last tick allowed
	assert_false(e.pending(), "given up")
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	assert_true(d.severed_mask != 0 and d.exact_mask == 0, "cut at the joint instead (mask %x exact %x)" % [d.severed_mask, d.exact_mask])
	assert_eq(_body(a).mesh, mesh, "the mesh is not replaced")
	assert_true(ExactBody.stats.has("late_ticks"), "measured")


func test_with_steady_ticks_a_slice_shows_on_its_tick() -> void:
	await _setup()
	ExactCuts.tuning().steady_ticks = 3
	ExactCuts.tuning().wait_ticks_max = 1                       # (nothing is given up either)
	var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.ARM_L])
	var e: ExactBody = ExactBody.of(a)
	e.set_physics_process(false)
	var parts: Cue = _blow_at_arm(a)
	assert_true(e.on_hit(parts.blow, parts.info, parts.result))
	OS.delay_msec(500)                                          # the worker is long done: that must not show it sooner
	e._physics_process(DT)
	e._physics_process(DT)
	assert_true(e.pending(), "not before its tick")
	e._physics_process(DT)
	assert_false(e.pending(), "on its tick")
	assert_not_null(e.last_piece, "cut exactly, not at the joint")


func test_an_actor_freed_while_a_slice_is_pending() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.ARM_L])
	var e: ExactBody = ExactBody.of(a)
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	var parts: Cue = _blow_at_arm(a)
	assert_true(e.on_hit(parts.blow, parts.info, parts.result))
	assert_true(e.pending())
	var booked: int = d.severed_mask
	_arena.remove_child(a)
	assert_false(e.pending())
	assert_eq(d.exact_mask, 0, "nothing stays booked as cut exactly")
	assert_eq(d.physical_mask(), booked, "the joint mask hides it")
	var hidden: int = _body(a).get_instance_shader_parameter(&"severed_mask")
	assert_eq(hidden, booked)
	a.free()
	await _tree.physics_frame


func test_a_second_blow_while_a_slice_is_pending() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.ARM_L])
	var e: ExactBody = ExactBody.of(a)
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	var parts: Cue = _blow_at_arm(a)
	assert_true(e.on_hit(parts.blow, parts.info, parts.result))
	var booked: int = d.severed_mask
	var wounds: int = e.wounds.count()
	assert_true(e.on_hit(parts.blow, parts.info, parts.result), "taken: a gash")
	assert_eq(d.severed_mask, booked, "no second cut while the first is on its way")
	assert_true(e.wounds.count() >= wounds)
	await _applied(e)
	assert_not_null(e.last_piece, "the first cut is applied")
	assert_eq(d.limbs_made, 1, "one piece")


func test_only_the_players_blow_is_exact_and_only_once() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.ARM_L])
	var parts: Cue = _blow_at_arm(a)
	var info: HitInfo = parts.info
	info.attacker_id = &"en_brigand#1"
	var result: HitResult = parts.result
	result.killed = false
	result.wants_sever = false
	a.exact_blow = parts.blow
	a.apply_hit(info, result)
	assert_true(_exact(a) == null, "another attacker's blow is not the player's blade")
	# a blow that the target never takes leaves nothing behind for the next one
	a.hit_gate = func(_i: HitInfo) -> bool: return false
	var held: Array[StringName] = [InputActions.ATTACK]
	var left: bool = false
	for i: int in range(4):
		_p.stamina.value = 100.0
		_step(1, PlayerCommand.make(Vector2.ZERO, held, held))
		for k: int in range(45):
			_step(1)
			left = left or a.exact_blow != null
		await _tree.physics_frame
	assert_false(left, "no blow left on the actor after the sword's call")


func test_apparent_blade_keeps_the_reference_depth_scaled() -> void:
	var vm: Vector4 = Vector4(58.0, 0.7, 0.9, 0.9)
	var at: Vector3 = BladePlane.apparent(Transform3D.IDENTITY, 80.0, vm, Vector3(0.2, -0.1, -0.7))
	assert_true(at.distance_to(Vector3(0.18, -0.09, -0.7)) < 0.0001, "at the reference depth only the size factor: %s" % at)


func test_a_blow_leaves_a_gash_on_the_skin_along_the_plane() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.TORSO])
	assert_true(await _swing(a), "hit")
	var e: ExactBody = _exact(a)
	assert_not_null(e, "ExactBody made")
	assert_not_null(e.last_wound, "a gash")
	if e.last_wound == null:
		return
	var w: ExactWound = e.last_wound
	assert_true(w.points.size() >= 2 and w.points.size() <= 8 and w.normals.size() == w.points.size(), "points %d" % w.points.size())
	assert_true(w.half_width_m >= 0.004 and w.half_width_m <= 0.02, "half width %.3f" % w.half_width_m)
	assert_true(w.bone >= 0, "bone")
	var mesh: ArrayMesh = _body(a).mesh as ArrayMesh
	var src: MeshSlicer.Source = MeshSlicer.read(mesh)
	var posed: PackedVector3Array = MeshSlicer.skin(src, ExactBody.pose_of(a.skeleton, (a.get_node("Dismemberment") as Dismemberment).segment_map()))
	var off_plane: float = 0.0
	var off_skin: float = 0.0
	var off_rest: float = 0.0
	for i: int in range(w.points.size()):
		off_plane = maxf(off_plane, absf(e.last_plane.distance_to(e.last_posed[i])))
		off_skin = maxf(off_skin, _surface_distance(mesh, posed, e.last_posed[i]))
		off_rest = maxf(off_rest, _surface_distance(mesh, PackedVector3Array(), w.points[i]))
	print("[EXACT] gash %d points, %.3f m long, off plane %.4f, off skin %.4f, off rest skin %.4f" % [w.points.size(),
			e.last_posed[0].distance_to(e.last_posed[e.last_posed.size() - 1]), off_plane, off_skin, off_rest])
	assert_true(off_plane < 0.02, "on the plane %.4f" % off_plane)
	assert_true(off_skin < 0.012, "on the skin %.4f" % off_skin)
	assert_true(off_rest < 0.012, "stored in rest space, on the rest skin %.4f" % off_rest)
	assert_eq(e.wounds.count(), 1)
	# the arm bends: the stored gash does not move, the mesh carries it
	var before: PackedVector3Array = w.points.duplicate()
	var bone: int = a.skeleton.find_bone("upperarm_l")
	a.skeleton.set_bone_pose_rotation(bone, a.skeleton.get_bone_pose_rotation(bone) * Quaternion(Vector3.RIGHT, 1.2))
	await _tree.physics_frame
	assert_eq(w.points, before, "rest points are not touched by the pose")


func test_killing_limb_blow_severs_outside_ire() -> void:
	await _setup()
	# (on the plated body the blow at this spot runs along the arm: a stab, which never severs)
	var a: CombatActor = await _brigand(1.0, [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R], HATTED)
	assert_false(Soul.is_in_ire())
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	var whole: int = MeshSlicer.read(ExactBody.cut_mesh(d.body_mesh())).verts.size()     # the mesh that is cut, not the detailed one
	assert_true(await _swing(a), "hit")
	assert_true(a.is_dead(), "dead")
	var e: ExactBody = _exact(a)
	assert_not_null(e)
	assert_false(e.pending(), "applied within a few ticks")
	assert_true(d.severed_mask != 0, "a segment is booked (mask %x)" % d.severed_mask)
	assert_eq(d.exact_mask, d.severed_mask, "cut exactly")
	assert_eq(d.physical_mask(), 0, "nothing is hidden by the mask")
	assert_true(e.last_result != null and e.last_result.ok, "sliced")
	var limb: SeveredLimb = e.last_piece as SeveredLimb
	assert_not_null(limb, "a piece")
	if limb == null:
		return
	assert_eq(_body(a).mesh.get_surface_count(), 2, "skin and cut face")
	if (d.severed_mask & DismemberRules.bit(DismemberRules.HAND_L)) != 0 and a.torch_light != null:
		assert_true(limb.is_ancestor_of(a.torch_light), "the torch went with the hand")
	assert_eq(limb.mesh_instance().mesh.get_surface_count(), 2)
	# the piece wears the wounds on a material of its own, and its blood runs turn with it
	assert_not_null(e.piece_wounds)
	if e.piece_wounds != null:
		assert_true(limb.mesh_instance().get_surface_override_material(0) == e.piece_wounds.material(), "its own skin")
		assert_true(e.piece_wounds.material() != e.wounds.material(), "not the body's")
		assert_eq(e.piece_wounds.count(), e.wounds.count())
		var bone: int = e.piece_wounds.wounds()[0].bone
		limb.freeze = true
		var before: Vector3 = e.piece_wounds.rest_gravity(bone)
		var on_body: Vector3 = e.wounds.rest_gravity(bone)
		limb.global_transform.basis = Basis(Vector3.RIGHT, PI) * limb.global_transform.basis
		var after: Vector3 = e.piece_wounds.rest_gravity(bone)
		assert_true(before.distance_to(after) > 0.3, "turned with the piece: %s to %s" % [before, after])
		assert_true(e.wounds.rest_gravity(bone).is_equal_approx(on_body), "the body's runs stay")
	var body_n: int = (_body(a).mesh as ArrayMesh).surface_get_array_len(0)
	var piece_n: int = (limb.mesh_instance().mesh as ArrayMesh).surface_get_array_len(0)
	print("[EXACT] limb mask %x vertices body %d + piece %d of %d, gap %.3f" % [d.severed_mask, body_n, piece_n, whole, e.last_result.max_gap])
	assert_true(piece_n > 30 and body_n + piece_n >= whole and body_n + piece_n < whole + 900, "%d + %d of %d" % [body_n, piece_n, whole])


func test_a_light_blow_below_the_threshold_only_gashes() -> void:
	await _setup()
	ExactCuts.tuning().sever_min_damage = _was_min
	var a: CombatActor = await _brigand(1.0, [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R])
	assert_true(await _swing(a), "hit")
	assert_true(a.is_dead())
	assert_eq((a.get_node("Dismemberment") as Dismemberment).severed_mask, 0, "not severed")


func test_killing_torso_blow_outside_ire_is_a_deep_gash() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1.0, [Enums.BodyPart.TORSO])
	assert_true(await _swing(a), "hit")
	assert_true(a.is_dead())
	var e: ExactBody = _exact(a)
	assert_null(e.last_piece, "no piece")
	assert_null(e.last_result, "not sliced")
	assert_not_null(e.last_wound)
	if e.last_wound != null:
		assert_eq(e.last_wound.depth, 1.0, "to the bone")


func test_killing_torso_blow_in_ire_parts_the_body() -> void:
	await _setup()
	# (at 1.0 m the blade's plane crosses these bodies steeply and the halves fall in one heap: 0.66, 0.58 m after 15, 60 ticks)
	var a: CombatActor = await _brigand(1.0, [Enums.BodyPart.TORSO], PLATED, 1.1)
	_cede()
	assert_true(Soul.is_in_ire(), "Ire")
	assert_true(await _swing(a, 6, true), "hit")
	assert_true(a.is_dead())
	var e: ExactBody = _exact(a)
	assert_true(e.last_result != null and e.last_result.ok, "sliced")
	assert_not_null(e.last_piece, "the upper half")
	if e.last_piece == null:
		return
	for k: int in range(60):
		await _tree.physics_frame
	var upper: ActorRagdoll = e.last_piece.get_meta(&"ragdoll")
	var apart: float = upper.bones[0].global_position.distance_to(a.ragdoll.bones[0].global_position)
	print("[EXACT] torso: halves %.2f m apart after a second" % apart)
	assert_true(apart > APART_MIN_M, "thrown clear of each other: %.2f m" % apart)
	print("[EXACT] torso: upper bones %d, lower bones %d" % [upper.bones.size(), a.ragdoll.bones.size()])
	assert_true(upper.bones.size() >= 3, "the upper half is limp")
	assert_true(a.ragdoll != null and a.ragdoll.bones.size() >= 3 and a.ragdoll.bones.size() < ActorRagdoll.plan().size(),
			"the lower half keeps only its own bones")


## The material of every skin surface drawn under `node` with exact_skin; the dark inside is its next pass.
func _exact_skins(node: Node) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for found: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = found as MeshInstance3D
		if mi.mesh == null or mi.get_parent().name == ExactBody.WARM_NAME:      # the speck that warms the shaders is no skin
			continue
		var mat: ShaderMaterial = mi.get_active_material(0) as ShaderMaterial
		if mat != null and mat.shader != null and mat.shader.resource_path in [ExactWounds.SHADER_PATH, ExactWounds.FILM_SHADER_PATH]:
			out.append(mat)
	return out


func test_only_a_sliced_body_has_the_inside_pass() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.TORSO])
	assert_true(await _swing(a), "hit")
	var e: ExactBody = _exact(a)
	assert_true(e.wounds.count() > 0 and not a.is_dead(), "wounded, not cut")
	assert_null(e.wounds.material().next_pass, "a wounded body is not drawn twice")
	assert_null(e.last_piece)
	var b: CombatActor = await _brigand(1000.0, [])
	ExactCutProbe.sever_right_arm(b, ExactBody.of(b), _p.camera.global_position)
	await _applied(_exact(b))
	var cut: ExactBody = _exact(b)
	assert_not_null(cut.last_piece, "cut")
	if cut.last_piece == null:
		return
	var inside: Material = ExactWounds.inside_material()
	assert_eq(cut.wounds.material().next_pass, inside, "the cut body")
	assert_eq(cut.piece_wounds.material().next_pass, inside, "its piece")
	var worn: Array[ShaderMaterial] = _exact_skins(b)
	worn.append_array(_exact_skins(cut.last_piece))
	assert_true(worn.size() >= 2, "body and piece are drawn: %d" % worn.size())
	for mat: ShaderMaterial in worn:
		assert_eq(mat.next_pass, inside)
	assert_eq(cut.piece_wounds.material().shader, cut.wounds.material().shader, "the piece wears the skin of the body it came from")
	assert_null(e.wounds.material().next_pass, "the other body is left alone")


func test_a_killing_head_blow_takes_the_head() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1.0, [Enums.BodyPart.HEAD])
	_p.set_look(0.0, 0.12)
	var struck: bool = await _swing(a, 8)
	assert_true(struck, "the sword reaches the head")
	if not struck:
		return
	var e: ExactBody = _exact(a)
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	assert_not_null(e, "ExactBody made")
	assert_not_null(e.last_piece, "the head is a piece")
	print("[EXACT] head off, mask %x" % d.severed_mask)
	assert_eq(d.severed_mask, DismemberRules.bit(DismemberRules.HEAD))


func test_children_are_never_cut() -> void:
	var hit: HitInfo = HitInfo.new()
	hit.attacker_id = &"player"
	hit.tags = Enums.TAG_SLASH
	hit.kind = Enums.MoveKind.HEAVY
	assert_false(DismemberGuard.can_sever_trial(Enums.AgeGroup.CHILD, Enums.Faction.MICLET, hit, true))
	hit.is_ire = true
	assert_false(DismemberGuard.can_sever_kind(Enums.AgeGroup.CHILD, Enums.Faction.MICLET, hit))
	await _setup()
	var a: CombatActor = await _brigand(1.0, [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R])
	var def: ActorDef = a.actor_def.duplicate() as ActorDef
	def.age_group = Enums.AgeGroup.CHILD
	a.actor_def = def
	(a.get_node("Dismemberment") as Dismemberment).actor_def = def
	var was: bool = Settings.children_can_be_harmed
	Settings.children_can_be_harmed = true                  # off, the blow would meet nobody
	assert_true(await _swing(a), "hit")
	Settings.children_can_be_harmed = was
	assert_null(_exact(a), "no ExactBody for a child")
	assert_eq((a.get_node("Dismemberment") as Dismemberment).severed_mask, 0)


func test_the_path_outside_ire_is_narrow() -> void:
	var hit: HitInfo = HitInfo.new()
	hit.attacker_id = &"player"
	hit.tags = Enums.TAG_SLASH
	hit.kind = Enums.MoveKind.HEAVY
	var adult: Enums.AgeGroup = Enums.AgeGroup.ADULT
	var band: Enums.Faction = Enums.Faction.MICLET
	assert_false(DismemberGuard.can_sever_kind(adult, band, hit), "the old gate still wants Ire")
	assert_true(DismemberGuard.can_sever_trial(adult, band, hit, true))
	assert_false(DismemberGuard.can_sever_trial(adult, band, hit, false), "only a killing blow")
	ExactCuts.enabled = false
	assert_false(DismemberGuard.can_sever_trial(adult, band, hit, true), "only with the trial on")
	ExactCuts.enabled = true
	hit.attacker_id = &"en_brigand#1"
	assert_false(DismemberGuard.can_sever_trial(adult, band, hit, true), "only the player")
	hit.attacker_id = &"player"
	hit.tags = Enums.TAG_BLUNT
	assert_false(DismemberGuard.can_sever_trial(adult, band, hit, true), "only an edge")


## Thirty severing blows through ExactBody, one per fresh brigand: every slice succeeds; the stage times are printed.
func test_stage_timings_over_many_cuts() -> void:
	await _setup()
	ExactBody.stats.clear()
	var parts: Array[Enums.BodyPart] = [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R, Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R,
			Enums.BodyPart.HEAD, Enums.BodyPart.TORSO]
	var bones: Array[int] = [3, 7, 9, 12, 1, 0]
	var sliced: int = 0
	for i: int in range(30):
		var a: CombatActor = EnemySpawner.spawn(_arena, &"en_brigand", _p.global_position + Vector3(0.0, 0.0, -1.2), true,
				_p.global_position, i % 3)
		await _tree.physics_frame
		await _tree.physics_frame
		a.set_physics_process(false)
		var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, bones[i % 6])
		var at: Vector3 = a.skeleton.global_transform * line[0].lerp(line[1], 0.5)
		var axis: Vector3 = (a.skeleton.global_transform.basis * (line[1] - line[0])).normalized()
		var blow: BladePlane.Blow = BladePlane.Blow.new()
		_arm(blow)
		blow.plane = Plane((axis + Vector3(0.1 * float(i % 3), 0.25, 0.2)).normalized(), at)
		blow.eye = _p.camera.global_position
		blow.along = axis.cross((at - blow.eye).normalized()).normalized()
		blow.contact = at
		var info: HitInfo = HitInfo.new()
		info.attacker_id = &"player"
		info.kind = Enums.MoveKind.HEAVY
		info.damage = 42.0
		info.tags = Enums.TAG_SLASH
		info.is_ire = true
		info.direction = Vector3.FORWARD
		var result: HitResult = HitResult.new()
		result.outcome = Enums.HitOutcome.HIT
		result.part = parts[i % 6]
		result.killed = true
		result.wants_sever = true
		result.damage_dealt = 40.0
		var e: ExactBody = ExactBody.of(a)
		e.on_hit(blow, info, result)
		e.flush()
		if e.last_result != null and e.last_result.ok:
			sliced += 1
		a.queue_free()
		DismemberGuard.clear()
		await _tree.physics_frame
	var line_out: String = ""
	for stage: String in ExactBody.stats:
		var list: PackedInt32Array = ExactBody.stats[stage]
		list.sort()
		line_out += " %s %.2f/%.2f" % [stage, list[floori(list.size() * 0.5)] / 1000.0, list[floori(list.size() * 0.95)] / 1000.0]
	print("[EXACT] sliced %d of 30; ms median/p95:%s" % [sliced, line_out])
	assert_eq(sliced, 30, "every cut slices")


## The triangle of the rest mesh nearest `point`: [its segment, 1 when it is gear].
func _under(src: MeshSlicer.Source, point: Vector3) -> Vector2i:
	var best: float = INF
	var out: Vector2i = Vector2i(-1, -1)
	for t: int in range(src.tri_seg.size()):
		var a: Vector3 = src.verts[src.indices[t * 3]]
		var b: Vector3 = src.verts[src.indices[t * 3 + 1]]
		var c: Vector3 = src.verts[src.indices[t * 3 + 2]]
		var normal: Vector3 = (c - a).cross(b - a)
		if normal.length_squared() < 1e-14:
			continue
		var on: Vector3 = Plane(normal.normalized(), a).project(point)
		var bary: Vector3 = Geometry3D.get_triangle_barycentric_coords(on, a, b, c)
		var d: float = point.distance_to(on)
		if minf(bary.x, minf(bary.y, bary.z)) < -0.001:
			d = INF
			for edge: PackedVector3Array in [PackedVector3Array([a, b]), PackedVector3Array([b, c]), PackedVector3Array([c, a])]:
				d = minf(d, point.distance_to(Geometry3D.get_closest_point_to_segment(point, edge[0], edge[1])))
		if d < best:
			best = d
			out = Vector2i(src.tri_seg[t], 1 if src.colors[src.indices[t * 3]].a < 0.5 else 0)
	return out


func test_a_torso_blow_marks_the_trunk_never_the_neck() -> void:
	await _setup()
	for pitch: float in [0.05, -0.12, -0.3]:
		var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.TORSO], BARE)     # (under a breastplate a low blow leaves none)
		_p.set_look(0.0, pitch)
		if await _swing(a):
			var e: ExactBody = _exact(a)
			assert_not_null(e.last_wound, "a gash at pitch %.2f" % pitch)
			if e.last_wound != null:
				var src: MeshSlicer.Source = MeshSlicer.read(_body(a).mesh as ArrayMesh)
				var neck: float = a.skeleton.get_bone_global_rest(a.skeleton.find_bone("neck_01")).origin.y
				var high: float = -INF
				for point: Vector3 in e.last_wound.points:
					var under: Vector2i = _under(src, point)
					assert_true(under.x == DismemberRules.TORSO or under.x == DismemberRules.PELVIS, "segment %d" % under.x)
					assert_true(under.y == 0, "not on gear")
					high = maxf(high, point.y)
				print("[EXACT] torso gash pitch %.2f: highest %.3f, neck joint %.3f" % [pitch, high, neck])
				assert_true(high < neck - 0.05, "below the neck: %.3f under %.3f" % [high, neck])
		a.free()


## A blow drawn across the hat: the gash goes to the skin under it, and hat and shield carry the gear mark.
func test_gear_takes_no_flesh_wound() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.HEAD], HATTED)
	var e: ExactBody = ExactBody.of(a)
	var src: MeshSlicer.Source = MeshSlicer.read(_body(a).mesh as ArrayMesh)
	var hat: int = 0
	var shield: int = 0
	var skin: int = 0
	var binds: PackedStringArray = (a.get_node("Dismemberment") as Dismemberment).segment_map().bind_names
	for t: int in range(src.tri_seg.size()):
		var v: int = src.indices[t * 3]
		var gear: bool = src.colors[v].a < 0.5
		if gear and src.verts[v].y > 1.78:
			hat += 1
		if gear and src.tri_seg[t] == DismemberRules.ARM_LO_L and binds[src.bones[v * src.stride]] == "lowerarm_l":
			shield += 1
		if not gear:
			skin += 1
	print("[EXACT] gear triangles: hat %d, shield %d; skin and cloth %d" % [hat, shield, skin])
	assert_true(hat > 100 and shield > 60 and skin > 1500, "hat %d shield %d skin %d" % [hat, shield, skin])
	var top: Vector3 = a.global_position + Vector3(0.0, 1.8, 0.0)
	var blow: BladePlane.Blow = BladePlane.make(
			PackedVector3Array([top + Vector3(-0.4, 0.12, 0.3), top + Vector3(-0.3, 0.1, -0.3)]),
			PackedVector3Array([top + Vector3(0.0, 0.0, 0.3), top + Vector3(0.1, -0.02, -0.3)]),
			a.global_position + Vector3(0.0, 1.62, 1.1), Vector3.UP)
	blow.contact = top
	_arm(blow)
	var info: HitInfo = HitInfo.new()
	info.kind = Enums.MoveKind.LIGHT
	info.damage = 20.0
	info.tags = Content.weapon(&"wpn_sword").tags
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = Enums.BodyPart.HEAD
	result.damage_dealt = 20.0
	assert_true(e.on_hit(blow, info, result), "taken exactly")
	assert_not_null(e.last_wound)
	if e.last_wound != null:
		for point: Vector3 in e.last_wound.points:
			var under: Vector2i = _under(src, point)
			assert_eq(under.x, DismemberRules.HEAD)
			assert_true(under.y == 0, "on skin, not gear: %s" % point)


## A blow that lands wholly under a pauldron, a shield, chains or a stole marks skin or cloth in the clear at most
## gear_move_max_m away, or nothing; and the looking for it stays cheap (counted in triangles tried, not in time).
func test_a_wound_under_gear_moves_into_sight() -> void:
	await _setup()
	var tuning: ExactCuts = ExactCuts.tuning()
	var arm: int = DismemberRules.ARM_UP_L
	# [actor, variant, segment, part, turned by]
	var cases: Array[Array] = [[&"en_brigand", PLATED, arm, Enums.BodyPart.ARM_L, 90.0],
			[&"en_brigand", PLATED, arm, Enums.BodyPart.ARM_L, -90.0],
			[&"en_elite_brigand", 0, arm, Enums.BodyPart.ARM_L, 90.0],
			[&"en_elite_brigand", 0, arm, Enums.BodyPart.ARM_L, -90.0]]
	for leg: int in [DismemberRules.LEG_UP_L, DismemberRules.LEG_UP_R]:
		cases.append([&"en_elite_revived", 0, leg, Enums.BodyPart.LEG_L if leg == DismemberRules.LEG_UP_L else Enums.BodyPart.LEG_R, 0.0])
	var hidden_of: Dictionary[StringName, int] = {}
	var moved: int = 0
	var dropped: int = 0
	var most_tests: int = 0
	var most_moved: float = 0.0
	for c: Array in cases:
		var id: StringName = c[0]
		var variant: int = c[1]
		var segment: int = c[2]
		var yaw: float = c[4]
		for share: float in [0.05, 0.2, 0.35, 0.5, 0.65, 0.8, 0.95]:
			var a: CombatActor = EnemySpawner.spawn(_arena, id, _p.global_position + Vector3(0.0, 0.0, -1.2), true,
					_p.global_position, variant)
			await _tree.physics_frame
			await _tree.physics_frame
			a.set_physics_process(false)
			a.rotate_y(deg_to_rad(yaw))
			await _tree.physics_frame
			var e: ExactBody = ExactBody.of(a)
			var cue: Cue = _blow_at_arm(a)
			var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, segment)
			cue.blow.contact = a.skeleton.global_transform * line[0].lerp(line[1], share)
			cue.blow.wound = tuning.class_for(&"wpn_handaxe", Content.weapon(&"wpn_handaxe").tags)
			cue.blow.may_sever = false
			cue.info.damage = 20.0
			cue.result.part = c[3]
			cue.result.killed = false
			cue.result.wants_sever = false
			var taken: bool = e.on_hit(cue.blow, cue.info, cue.result)
			most_tests = maxi(most_tests, e.cover_tests)
			if e.under_gear > 0:
				hidden_of[id] = hidden_of.get(id, 0) + 1
				assert_eq(taken, e.last_wound != null, "no wound: left to the old burst and stain")
				if e.last_wound == null:
					dropped += 1
				else:
					moved += 1
					most_moved = maxf(most_moved, e.moved_m)
					assert_true(e.moved_m <= tuning.gear_move_max_m + 0.001, "moved %.3f m" % e.moved_m)
					var from_blow: float = cue.blow.struck_at.distance_to(cue.blow.contact)
					assert_true(from_blow < 0.22, "%s %.2f: %.3f m from the blow on the bone" % [id, share, from_blow])
			if e.last_wound != null:
				assert_false(e.is_covered(e.last_wound, DismemberRules.candidates(cue.result.part), cue.blow.eye),
						"%s seen, at share %s" % [id, share])
			a.queue_free()
			await _tree.physics_frame
	var brigands: int = hidden_of.get(&"en_brigand", 0)
	var captains: int = hidden_of.get(&"en_elite_brigand", 0)
	print("[EXACT] under gear %s: %d moved (most %.3f m), %d not made; most triangles tried %d" % [hidden_of, moved, most_moved,
			dropped, most_tests])
	assert_true(brigands > 0 and captains > 0, "both fell under gear: %s" % hidden_of)
	assert_true(moved > 0, "one moved into sight")
	assert_true(dropped > 0, "one was too far from anything bare")
	assert_true(most_tests <= 12000, "the search is bounded: %d triangles" % most_tests)


## Of several punctures the hidden ones are left out and the rest stay; a shot's hidden wound is not made and never moves.
func test_hidden_punctures_and_shots_are_left_out_not_moved() -> void:
	await _setup()
	var a: CombatActor = EnemySpawner.spawn(_arena, &"en_brigand", _p.global_position + Vector3(0.0, 0.0, -1.2), true,
			_p.global_position, 1)
	await _tree.physics_frame
	await _tree.physics_frame
	a.set_physics_process(false)
	var e: ExactBody = ExactBody.of(a)
	var src: MeshSlicer.Source = MeshSlicer.read(_body(a).mesh as ArrayMesh)
	var posed: PackedVector3Array = MeshSlicer.skin(src, e._pose())
	var cue: Cue = _blow_at_arm(a)
	var to_skel: Transform3D = a.skeleton.global_transform.affine_inverse()
	var eye: Vector3 = to_skel * cue.blow.eye
	var struck: Array[int] = DismemberRules.candidates(Enums.BodyPart.ARM_L)
	var axes: Array[PackedVector3Array] = []
	for s: int in struck:
		axes.append(ExactBody.bone_line(a.skeleton, s))
	var gear: PackedVector3Array = e._near(src, posed, src.gear(), Vector3.ZERO, 100.0)
	var hidden: Vector3 = Vector3.INF
	var bare: Vector3 = Vector3.INF
	for t: int in range(src.tri_seg.size()):
		if not struck.has(src.tri_seg[t]) or src.colors[src.indices[t * 3]].a < 0.5:
			continue
		var i0: int = src.indices[t * 3]
		var centre: Vector3 = (posed[i0] + posed[src.indices[t * 3 + 1]] + posed[src.indices[t * 3 + 2]]) / 3.0
		if e._covered(gear, PackedVector3Array([centre]), axes, eye):
			hidden = centre if hidden == Vector3.INF else hidden
		elif bare == Vector3.INF:
			bare = centre
	assert_true(hidden != Vector3.INF and bare != Vector3.INF, "a hidden and a bare place on the arm")
	var made: ExactWound = ExactWound.new()
	made.kind = ExactWound.Kind.STAB
	made.points = PackedVector3Array([Vector3.ONE, Vector3.ZERO])
	made.normals = PackedVector3Array([Vector3.UP, Vector3.BACK])
	e.last_posed = PackedVector3Array([bare, hidden])
	var out: ExactWound = e._uncovered(made, src, posed, Plane(), struck, DismemberRules.ARM_UP_L, to_skel, cue.blow, cue.info,
			cue.result)
	assert_not_null(out)
	if out != null:
		assert_eq(out.points, PackedVector3Array([Vector3.ONE]), "the bare puncture stays where it is")
		assert_eq(e.last_posed, PackedVector3Array([bare]))
	assert_eq(e.under_gear, 0)
	cue.blow.ray = true
	# a shot from the eye: a place with gear close in front of it, as a shot reaches through gear
	hidden = Vector3.INF
	for t: int in range(src.tri_seg.size()):
		var i0: int = src.indices[t * 3]
		if struck.has(src.tri_seg[t]) and src.colors[i0].a >= 0.5:
			var centre: Vector3 = (posed[i0] + posed[src.indices[t * 3 + 1]] + posed[src.indices[t * 3 + 2]]) / 3.0
			var toward: Vector3 = (eye - centre).normalized()
			if e._crosses(gear, centre + toward * 0.002, centre + toward * ExactCuts.tuning().gear_reach_m):
				hidden = centre
				break
	assert_true(hidden != Vector3.INF, "a place gear is close in front of")
	cue.blow.along = a.skeleton.global_transform.basis * (hidden - eye).normalized()
	e.last_posed = PackedVector3Array([hidden])
	out = e._uncovered(made, src, posed, Plane(), struck, DismemberRules.ARM_UP_L, to_skel, cue.blow, cue.info, cue.result)
	assert_null(out, "a hidden shot wound is not made")
	assert_eq(e.under_gear, 1)
