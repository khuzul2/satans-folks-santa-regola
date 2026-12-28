extends TestCase
## Trial "exact cuts": what a club leaves (no line on it, a real dent, a broken limb), a thrust's slit across the blade, a
## hood over the chest, reduced gore, and the switch off.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const INCLUDE: String = "res://shaders/inc/exact_wound.gdshaderinc"
const DT: float = 1.0 / 60.0
const CLUB: int = 2
const KNIFE: int = 0

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree
var _was_enabled: bool = false
var _was_reduced: bool = false
var _was_late: float = 0.0


func before_each() -> void:
	_was_enabled = ExactCuts.enabled
	_was_reduced = DismemberGuard.reduced_gore
	_was_late = ExactCuts.tuning().dent_late_s
	ExactCuts.tuning().dent_late_s = 60.0                      # (a loaded test machine must not drop the dents looked for)
	ExactCuts.enabled = true
	DismemberGuard.reduced_gore = false


func after_each() -> void:
	ExactCuts.enabled = _was_enabled
	DismemberGuard.reduced_gore = _was_reduced
	ExactCuts.tuning().dent_late_s = _was_late
	ExactCuts.tuning().steady_ticks = 0
	if _root != null:
		DismemberGuard.clear()
		_root.free()
		_root = null
	Game.new_game(1)
	Soul.update_effects()


func _setup(slot: int) -> void:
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
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	for i: int in range(3):
		await _tree.physics_frame
	_step(40)


func _step(n: int, held: Array[StringName] = [], pressed: Array[StringName] = []) -> void:
	var none: Array[StringName] = []
	for i: int in range(n):
		Clock.advance(DT)
		Soul.update_effects()
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, pressed if i == 0 else none))
		_p._physics_process(DT)


func _foe(id: StringName, parts: Array[Enums.BodyPart]) -> CombatActor:
	var a: CombatActor = YardFights.spawn_one(_arena, id, _p.global_position + Vector3(0.0, 0.0, -0.95), _p.global_position, 0)
	await _tree.physics_frame
	await _tree.physics_frame
	a.set_physics_process(false)
	a.health = 1000.0
	for z: HitZone in a.zones:
		if not parts.has(z.part):
			z.collision_layer = 0
	await _tree.physics_frame
	return a


func _attack(a: CombatActor, heavy: bool) -> bool:
	var had: int = a.hits_taken
	for i: int in range(5):
		_p.stamina.value = 100.0
		_p.stamina.winded_left = 0.0
		var attack: Array[StringName] = [InputActions.ATTACK]
		_step(1, attack, attack)
		if heavy:
			_step(34, attack)
		for k: int in range(90):
			_step(1)
			await _tree.physics_frame
			if a.hits_taken > had:
				var exact: ExactBody = a.get_node_or_null(ExactBody.NAME) as ExactBody
				if exact != null:
					exact.flush()                      # a club's blow is shown a few ticks later: not waited for by the clock
				return true
		_step(120)
	return false


func _body(a: CombatActor) -> MeshInstance3D:
	return (a.get_node("Dismemberment") as Dismemberment).body_mesh()


## The length of the mesh's open edges, by the places of their ends: a crack made by splitting one side only adds to it.
static func _open_length(src: MeshSlicer.Source) -> float:
	var seen: Dictionary[String, int] = {}
	var long: Dictionary[String, float] = {}
	for t: int in range(floori(float(src.indices.size()) / 3.0)):
		for e: int in range(3):
			var a: Vector3 = src.verts[src.indices[t * 3 + e]]
			var b: Vector3 = src.verts[src.indices[t * 3 + (e + 1) % 3]]
			var ka: String = str(a.snappedf(0.0001))
			var kb: String = str(b.snappedf(0.0001))
			var key: String = ka + kb if ka < kb else kb + ka
			seen[key] = seen.get(key, 0) + 1
			long[key] = a.distance_to(b)
	var out: float = 0.0
	for key: String in seen:
		if seen[key] == 1:
			out += long[key]
	return out


func test_nothing_on_a_club_wound_is_a_cut_line() -> void:
	var text: String = FileAccess.get_file_as_string(INCLUDE)
	var from: int = text.find("// a crush: a swollen")
	var crush: String = text.substr(from, text.find("// an axe's chop") - from)
	assert_true(from > 0 and crush.length() > 1000, "the crush branch was read")
	assert_eq(crush.find("abs(al)"), -1, "no slit drawn along a line")
	assert_eq(crush.find("splits: thin"), -1)
	var club: ExactWoundClass = ExactCuts.tuning().class_for(&"wpn_club", Content.weapon(&"wpn_club").tags)
	assert_eq(club.kind, ExactWound.Kind.CRUSH)
	assert_eq(club.slit_m, 0.0, "a club never thrusts a slit")
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.TORSO])
	assert_true(await _attack(a, false), "the club lands")
	var e: ExactBody = a.get_node_or_null(ExactBody.NAME) as ExactBody
	var w: ExactWound = e.wounds.wounds()[0]
	assert_eq(w.kind, ExactWound.Kind.CRUSH)
	assert_eq(w.shape, ExactWound.Shape.TORN)
	assert_false(w.mark, "a light blow splits nothing")
	assert_true(w.force < ExactCuts.tuning().crush_split_force, "force %.2f" % w.force)
	assert_true(w.points.size() >= 3, "the middle and the spikes' punctures: %d" % w.points.size())
	assert_true(w.half_width_m * 2.0 > 0.08 and w.half_width_m * 2.0 < 0.14, "as wide as the club's head: %.3f" % (w.half_width_m * 2.0))


func test_a_dent_moves_vertices_without_a_crack_and_only_where_struck() -> void:
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_brigand", [Enums.BodyPart.TORSO])
	ExactBody.of(a)
	var src: MeshSlicer.Source = MeshSlicer.read(_body(a).mesh as ArrayMesh)
	var d: ExactDent.Dent = ExactDent.Dent.new()
	d.centre = Vector3(0.0, 1.3, 0.12)
	d.out = Vector3.BACK
	d.radius = 0.09
	d.depth = 0.05
	var split: MeshSlicer.Source = ExactDent._copy(src)
	var welds: Dictionary[Vector3i, int] = {}
	for i: int in range(ExactDent.LEVELS):
		ExactDent._split(split, d.centre, d.radius, welds)
	assert_true(split.indices.size() > src.indices.size(), "the coarse triangles round the hit are split")
	assert_almost(_open_length(split), _open_length(src), 0.001, "no crack opens")
	var dented: MeshSlicer.Source = ExactDent.dented(src, d)
	var moved: int = 0
	var most: float = 0.0
	for v: int in range(split.verts.size()):
		var off: float = dented.verts[v].distance_to(split.verts[v])
		if off > 0.001:
			moved += 1
			most = maxf(most, off)
			assert_true(split.verts[v].distance_to(d.centre) < 0.2, "only round the hit")
	assert_true(moved > 20, "vertices moved: %d" % moved)
	assert_true(most > 0.03 and most < 0.07, "about 5 cm in: %.3f" % most)
	assert_eq(dented.rest.size(), dented.verts.size() * 3)
	assert_eq(dented.weld.size(), dented.verts.size(), "still sliceable")
	assert_eq(dented.tri_seg.size() * 3, dented.indices.size())
	assert_eq(src.verts.size(), MeshSlicer.read(_body(a).mesh as ArrayMesh).verts.size(), "the given mesh is left as it was")


func test_a_club_blow_dents_the_body_and_a_light_one_breaks_nothing() -> void:
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R])
	var light: Mesh = ExactBody.light_mesh(_body(a))             # a detailed body is wounded on its lighter sibling
	var before: int = MeshSlicer.read(MeshSlicer.with_rest(_body(a).mesh if light == null else light)).verts.size()
	assert_true(await _attack(a, false))
	var e: ExactBody = a.get_node_or_null(ExactBody.NAME) as ExactBody
	assert_eq(e.dents, 1)
	var src: MeshSlicer.Source = MeshSlicer.read(_body(a).mesh as ArrayMesh)
	assert_true(src.verts.size() >= before, "nothing of the body is lost: %d of %d" % [src.verts.size(), before])
	var pushed: int = 0
	for v: int in range(src.verts.size()):
		if src.verts[v].distance_to(ExactBody._rest(src, v)) > 0.002:
			pushed += 1
	assert_true(pushed > 3, "pushed in: %d" % pushed)
	assert_eq(_body(a).get_active_material(0), e.wounds.material(), "the wounds are still worn")
	assert_eq(e.broken.size(), 0, "a light blow to a sound arm breaks nothing")
	assert_true(_smeared(), "the club head takes blood on its wood")


## Whether the held weapon's model has been told to take blood on its wood.
func _smeared() -> bool:
	for n: Node in _p.combat.rig.model.find_children("*", "MeshInstance3D", true, false):
		var zone: Variant = (n as MeshInstance3D).get_instance_shader_parameter(&"blood_zone")
		var at: Vector2 = zone if typeof(zone) == TYPE_VECTOR2 else Vector2.ZERO
		if at.y >= BloodFx.BLUNT_FLAG:
			return true
	return false


func test_a_blow_past_the_limbs_threshold_breaks_it_for_looks() -> void:
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R])
	a.part_damage[Enums.BodyPart.ARM_L] = 100.0
	a.part_damage[Enums.BodyPart.ARM_R] = 100.0
	assert_true(await _attack(a, true))
	var e: ExactBody = a.get_node_or_null(ExactBody.NAME) as ExactBody
	assert_eq(e.broken.size(), 1)
	if e.broken.is_empty():
		return
	var limb: ExactBrokenLimb = e.broken[0]
	var angle: float = limb.get_meta(&"angle_deg")
	assert_true(angle >= 15.0 and angle <= 45.0, "bent %.0f degrees" % angle)
	var held: Dictionary = a.get_meta(ExactBody.BROKEN_META)
	assert_eq(held.size(), 1, "the hook a fall reads")
	var at_rest: Vector3 = a.skeleton.get_bone_global_pose(limb.child).origin
	var shown: Array[Vector3] = [at_rest]
	a.skeleton.skeleton_updated.connect(func() -> void: shown[0] = a.skeleton.get_bone_global_pose(limb.child).origin)
	for i: int in range(3):
		a.skeleton.set_bone_pose_position(0, a.skeleton.get_bone_pose_position(0) + Vector3(0.00001, 0.0, 0.0))
		await _tree.process_frame
	var off: float = shown[0].distance_to(a.skeleton.get_bone_global_pose(limb.child).origin)
	assert_true(off > 0.02, "the joint past the break is drawn elsewhere: %.3f m" % off)


## A club's blow walks the whole mesh: the call that takes the hit only books it, and it is shown by a later tick.
func test_a_club_blow_is_worked_out_off_the_main_thread() -> void:
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.TORSO])
	var e: ExactBody = ExactBody.of(a)
	var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, DismemberRules.TORSO)
	var at: Vector3 = a.skeleton.global_transform * line[0].lerp(line[1], 0.5)
	var blow: BladePlane.Blow = BladePlane.Blow.new()
	blow.wound = ExactCuts.tuning().class_for(&"wpn_club", Content.weapon(&"wpn_club").tags)
	blow.eye = _p.camera.global_position
	blow.contact = at
	blow.drawn = [PackedVector3Array([at - Vector3(0.3, 0.0, 0.0), at + Vector3(0.1, 0.0, 0.0)])]
	var info: HitInfo = HitInfo.new()
	info.kind = Enums.MoveKind.HEAVY
	info.damage = 30.0
	info.tags = Enums.TAG_BLUNT
	info.direction = Vector3.FORWARD
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = Enums.BodyPart.TORSO
	result.damage_dealt = 30.0
	var mesh: Mesh = _body(a).mesh
	assert_true(e.on_hit(blow, info, result), "taken")
	assert_true(e.pending() and e.dents == 0 and e.wounds.count() == 0 and _body(a).mesh == mesh, "nothing is done yet")
	var deadline: int = Time.get_ticks_msec() + 20000
	while e.pending() and Time.get_ticks_msec() < deadline:
		await _tree.physics_frame
	assert_true(not e.pending() and e.dents == 1 and e.wounds.count() == 1 and _body(a).mesh != mesh, "shown by a later tick")


func test_reduced_gore_draws_no_dent_and_breaks_nothing() -> void:
	await _setup(CLUB)
	DismemberGuard.reduced_gore = true
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R])
	a.part_damage[Enums.BodyPart.ARM_L] = 100.0
	a.part_damage[Enums.BodyPart.ARM_R] = 100.0
	assert_true(await _attack(a, true))
	var e: ExactBody = a.get_node_or_null(ExactBody.NAME) as ExactBody
	assert_eq(e.dents, 0)
	assert_eq(e.broken.size(), 0)
	assert_eq(e.wounds.material().get_shader_parameter(&"ew_reduced"), true)


func test_the_switch_off_leaves_the_body_as_it_was() -> void:
	ExactCuts.enabled = false
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R])
	a.part_damage[Enums.BodyPart.ARM_L] = 100.0
	a.part_damage[Enums.BodyPart.ARM_R] = 100.0
	var mesh: Mesh = _body(a).mesh
	var modifiers: int = a.skeleton.get_child_count()
	assert_true(await _attack(a, true))
	assert_null(a.get_node_or_null(ExactBody.NAME))
	assert_eq(_body(a).mesh, mesh)
	assert_false(a.has_meta(ExactBody.BROKEN_META))
	for child: Node in a.skeleton.get_children():
		assert_false(child is ExactBrokenLimb)
	assert_true(a.skeleton.get_child_count() >= modifiers)
	assert_false(_smeared(), "no smear on the club with the switch off")


func test_a_thrusts_slit_lies_across_the_way_the_blade_is_held() -> void:
	await _setup(KNIFE)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.TORSO])
	assert_true(await _attack(a, false))
	var e: ExactBody = a.get_node_or_null(ExactBody.NAME) as ExactBody
	var w: ExactWound = e.wounds.wounds()[0]
	assert_eq(w.shape, ExactWound.Shape.SLIT)
	var chest: int = a.skeleton.find_bone(&"spine_03")           # the wound lies on the body as it was made; the villager stoops
	var stoop: Basis = (a.skeleton.get_bone_global_pose(chest) * a.skeleton.get_bone_global_rest(chest).affine_inverse()).basis.orthonormalized()
	var to_world: Basis = a.skeleton.global_transform.basis * stoop
	var along: Vector3 = (to_world * (w.points[w.points.size() - 1] - w.points[0])).normalized()
	var flat: Vector3 = _p.combat.rig.weapon_frame().basis.x.normalized()
	var normal: Vector3 = (to_world * w.normals[0]).normalized()
	flat = (flat - normal * flat.dot(normal)).normalized()
	assert_true(absf(along.dot(flat)) > 0.8, "along the blade's flat: %.2f" % along.dot(flat))


## Arrows and bolts: a mantle or a hood over the chest wears the head's segment, so the point leaves the head's small ring
## round its shaft there, not the belly's wider puncture.
func test_a_point_through_a_hood_or_mantle_keeps_its_small_ring() -> void:
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_struck", [Enums.BodyPart.TORSO])           # what hangs from its head lies on the chest
	var e: ExactBody = ExactBody.of(a)
	var src: MeshSlicer.Source = MeshSlicer.read(_body(a).mesh as ArrayMesh)
	var posed: PackedVector3Array = MeshSlicer.skin(src, e._pose())
	var to_world: Transform3D = a.skeleton.global_transform
	var neck: float = (to_world * ExactBody.bone_line(a.skeleton, DismemberRules.HEAD)[0]).y
	var pierce: ExactWoundClass = ExactCuts.tuning().class_for(&"wpn_bow", Content.weapon(&"wpn_bow").tags)
	var full: float = lerpf(pierce.half_width_m.x, pierce.half_width_m.y, clampf(20.0 / ExactCuts.tuning().gash_damage_full, 0.0, 1.0))
	var tried: int = 0
	for t: int in range(src.tri_seg.size()):
		if src.tri_seg[t] != DismemberRules.HEAD or src.colors[src.indices[t * 3]].a < 0.5 or tried >= 40:
			continue
		var centre: Vector3 = to_world * ((posed[src.indices[t * 3]] + posed[src.indices[t * 3 + 1]] + posed[src.indices[t * 3 + 2]]) / 3.0)
		if centre.y > neck - 0.04:
			continue
		tried += 1
		var from: Vector3 = Vector3(centre.x, centre.y, _p.global_position.z)
		var blow: BladePlane.Blow = BladePlane.point(from, centre - from, centre, pierce)
		var info: HitInfo = HitInfo.new()
		info.kind = Enums.MoveKind.LIGHT
		info.damage = 20.0
		var result: HitResult = HitResult.new()
		result.outcome = Enums.HitOutcome.HIT
		result.part = Enums.BodyPart.TORSO
		result.damage_dealt = 20.0
		if not e.on_hit(blow, info, result):
			continue
		assert_almost(e.last_wound.half_width_m, full * ExactCuts.tuning().head_width, 0.0002, "a small ring: %.4f" % e.last_wound.half_width_m)
		assert_eq(e.last_wound.soak_scale, ExactCuts.tuning().head_soak)
		return
	assert_true(false, "a place of the mantle below the neck was struck (%d tried)" % tried)


# --- blows made by hand ----------------------------------------------------------------------------------------

## A club's blow on `a` at `at`, handed straight to its ExactBody.
func _strike(a: CombatActor, at: Vector3, part: Enums.BodyPart, heavy: bool, killed: bool = false, disabled: bool = false) -> void:
	var blow: BladePlane.Blow = BladePlane.Blow.new()
	blow.wound = ExactCuts.tuning().class_for(&"wpn_club", Content.weapon(&"wpn_club").tags)
	blow.eye = _p.camera.global_position
	blow.contact = at
	blow.drawn = [PackedVector3Array([at - Vector3(0.2, 0.0, 0.0), at + Vector3(0.1, 0.0, 0.0)])]
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.kind = Enums.MoveKind.HEAVY if heavy else Enums.MoveKind.LIGHT
	info.damage = 30.0 if heavy else 8.0
	info.tags = Enums.TAG_BLUNT
	info.direction = Vector3.FORWARD
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = part
	result.damage_dealt = info.damage
	result.killed = killed
	result.part_disabled = disabled
	assert_true(ExactBody.of(a).on_hit(blow, info, result), "taken")


func _on_segment(a: CombatActor, segment: int) -> Vector3:
	var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, segment)
	return a.skeleton.global_transform * line[0].lerp(line[1], 0.5)


func _shown(e: ExactBody) -> void:
	var deadline: int = Time.get_ticks_msec() + 20000
	while e.pending() and Time.get_ticks_msec() < deadline:
		await _tree.physics_frame


## How far the farthest vertex of the drawn body lies from where it was made.
func _most_pushed(a: CombatActor) -> float:
	var src: MeshSlicer.Source = MeshSlicer.read(_body(a).mesh as ArrayMesh)
	var out: float = 0.0
	for v: int in range(src.verts.size()):
		out = maxf(out, src.verts[v].distance_to(ExactBody._rest(src, v)))
	return out


## A fight that is measured must not depend on the machine: with steady ticks the break shows on its tick, not when the worker is done.
func test_with_steady_ticks_a_break_shows_on_its_tick() -> void:
	await _setup(CLUB)
	ExactCuts.tuning().dent_late_s = -1.0                       # (the clock has no say either)
	ExactCuts.tuning().steady_ticks = 5
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.ARM_L])
	var e: ExactBody = ExactBody.of(a)
	_strike(a, _on_segment(a, DismemberRules.ARM_LO_L), Enums.BodyPart.ARM_L, true, false, true)
	var struck: int = Engine.get_physics_frames()
	var shown_at: int = -1
	for i: int in range(12):
		OS.delay_msec(60)                                        # the worker is long done: that must not show it sooner
		await _tree.physics_frame
		if shown_at < 0 and e.broken.size() == 1:
			shown_at = Engine.get_physics_frames() - struck
	assert_eq(e.dents, 1, "the dent is shown, whatever the clock says")
	# (the frame signal comes before the actors' own tick: what a tick shows is seen on the next)
	assert_eq(shown_at, 6, "shown on the fifth tick after the blow")


func test_two_blows_before_the_first_is_shown_break_a_limb_once() -> void:
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.ARM_L])
	var at: Vector3 = _on_segment(a, DismemberRules.ARM_LO_L)
	_strike(a, at, Enums.BodyPart.ARM_L, true, false, true)
	_strike(a, at, Enums.BodyPart.ARM_L, true, false, true)
	var e: ExactBody = ExactBody.of(a)
	await _shown(e)
	assert_eq(e.wounds.count(), 2, "both blows are shown")
	assert_eq(e.broken.size(), 1, "one break")
	var limbs: int = 0
	for child: Node in a.skeleton.get_children():
		limbs += 1 if child is ExactBrokenLimb else 0
	assert_eq(limbs, 1)


## The game goes on while a worker works a wound out: it is waited for only after `wound_wait_ticks`.
func test_a_wound_still_being_worked_out_holds_nothing_up() -> void:
	await _setup(CLUB)
	var was: int = ExactCuts.tuning().wound_wait_ticks
	for most: int in [100000, 3]:
		ExactCuts.tuning().wound_wait_ticks = most
		var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.TORSO])
		var e: ExactBody = ExactBody.of(a)
		_strike(a, _on_segment(a, DismemberRules.TORSO), Enums.BodyPart.TORSO, true)
		var crush: ExactBody.Crush = e._crushes[0]
		WorkerThreadPool.wait_for_task_completion(crush.task)
		var hold: Array[bool] = [true]                          # a worker that is not done until it is told so (or 2 s have gone by)
		crush.task = WorkerThreadPool.add_task(func() -> void:
			var from: int = Time.get_ticks_msec()
			while hold[0] and Time.get_ticks_msec() - from < 2000:
				OS.delay_msec(1), true)
		for i: int in range(3):
			await _tree.physics_frame
		assert_false(crush.shown, "not shown yet, and nothing waits (at most %d ticks)" % most)
		if most > 3:
			hold[0] = false
			WorkerThreadPool.wait_for_task_completion(WorkerThreadPool.add_task(func() -> void: pass))
			OS.delay_msec(20)
		await _tree.physics_frame
		await _tree.physics_frame
		assert_eq(e.wounds.count(), 1, "there when it is done, or its ticks are up")
		hold[0] = false
		await _shown(e)
		a.free()
	ExactCuts.tuning().wound_wait_ticks = was


func test_a_late_dent_is_not_shown() -> void:
	await _setup(CLUB)
	ExactCuts.tuning().dent_late_s = -1.0                       # every dent is late
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.TORSO])
	var e: ExactBody = ExactBody.of(a)
	_strike(a, _on_segment(a, DismemberRules.TORSO), Enums.BodyPart.TORSO, true)
	for i: int in range(ExactCuts.tuning().wound_wait_ticks + 1):
		await _tree.physics_frame
	assert_eq(e.wounds.count(), 1, "the wound is there within its ticks, whatever the dent takes")
	await _shown(e)
	assert_false(e.pending())
	assert_eq(e.dents, 0, "the late dent is left out")
	# a limb still breaks, without its dent
	var b: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.ARM_L])
	_strike(b, _on_segment(b, DismemberRules.ARM_LO_L), Enums.BodyPart.ARM_L, true, false, true)
	var other: ExactBody = ExactBody.of(b)
	await _shown(other)
	assert_eq(other.broken.size(), 1, "a late break is still a break")
	assert_eq(other.dents, 0)


func test_an_actor_gone_while_its_blow_is_worked_out_waits_for_the_worker() -> void:
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.TORSO])
	var e: ExactBody = ExactBody.of(a)
	_strike(a, _on_segment(a, DismemberRules.TORSO), Enums.BodyPart.TORSO, true)
	var booked: ExactBody.Crush = e._crushes[0]
	a.get_parent().remove_child(a)
	assert_true(booked.usec > 0, "the task had ended when the actor left")
	a.free()


func test_a_killing_blow_to_the_body_dents_deeper_than_any_other() -> void:
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.TORSO])
	_strike(a, _on_segment(a, DismemberRules.TORSO), Enums.BodyPart.TORSO, true, true)
	await _shown(ExactBody.of(a))
	var tuning: ExactCuts = ExactCuts.tuning()
	var most: float = _most_pushed(a)
	assert_true(most > (tuning.dent_heavy_m + tuning.dent_kill_m) * 0.5, "pushed %.3f m" % most)


func test_a_killing_blow_breaks_the_limb_it_lands_on() -> void:
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.ARM_L])
	_strike(a, _on_segment(a, DismemberRules.ARM_LO_L), Enums.BodyPart.ARM_L, true, true)
	var e: ExactBody = ExactBody.of(a)
	await _shown(e)
	assert_eq(e.broken.size(), 1)
	# the skin beyond the break is bent with it, far past what a dent moves
	var most: float = _most_pushed(a)
	assert_true(most > ExactCuts.tuning().dent_limb_max_m * 2.0, "the skin past the break: %.3f m" % most)


## Told by their mesh: while one is still flying the engine gives the next another name.
func _clots() -> Array[Node]:
	return _tree.root.find_children("*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool:
		return (n as MeshInstance3D).mesh == BloodFx._clot_mesh())


func test_a_club_blow_throws_clots_and_wears_its_own_look() -> void:
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.TORSO])
	var had: Array[Node] = _clots()                 # of blows before, still flying
	_strike(a, _on_segment(a, DismemberRules.TORSO), Enums.BodyPart.TORSO, true)
	var e: ExactBody = ExactBody.of(a)
	var flying: int = 0                             # (the most seen at a time: they land before a detailed body shows its dent)
	var deadline: int = Time.get_ticks_msec() + 20000
	while true:
		var now: int = _clots().filter(func(clot: Node) -> bool: return not had.has(clot)).size()
		flying = maxi(flying, now)
		if not e.pending() or Time.get_ticks_msec() > deadline:
			break
		await _tree.physics_frame
	assert_true(flying > 0, "clots fly")
	var handed: Variant = e.wounds.material().get_shader_parameter(&"ew_style")
	assert_true(handed is PackedVector4Array, "the wound's look is handed to the shader")
	if not handed is PackedVector4Array:
		return
	var style: PackedVector4Array = handed
	var w: ExactWound = e.wounds.wounds()[0]
	assert_almost(style[0].x, w.force, 0.001)
	assert_eq(int(style[0].w), int(w.shape), "a crush is torn")


func test_a_second_blow_on_the_spot_hits_harder() -> void:
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.TORSO])
	var e: ExactBody = ExactBody.of(a)
	var at: Vector3 = _on_segment(a, DismemberRules.TORSO)
	_strike(a, at, Enums.BodyPart.TORSO, false)
	await _shown(e)
	var first: float = e.last_wound.force
	_strike(a, at, Enums.BodyPart.TORSO, false)
	await _shown(e)
	assert_true(e.last_wound.force > first + ExactCuts.tuning().crush_again_force * 0.5, "%.2f after %.2f" % [e.last_wound.force, first])


## The body a blow may meet is made ready while the club is drawn back: at the blow that is work in the tick that has the most to do.
func test_a_foe_in_reach_is_ready_before_the_blow() -> void:
	await _setup(CLUB)
	var a: CombatActor = await _foe(&"en_villager", [Enums.BodyPart.TORSO])
	assert_true(a.get_node_or_null(ExactBody.NAME) == null, "nothing is made for a foe nobody strikes at")
	var attack: Array[StringName] = [InputActions.ATTACK]
	_step(1, attack, attack)
	_step(10, attack)
	assert_eq(a.hits_taken, 0, "not struck yet")
	assert_true(a.get_node_or_null(ExactBody.NAME) != null, "but ready")
	assert_false(a.ready_exact(), "once")
