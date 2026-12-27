extends ExactCase
## Exact wounds through the game's own combat code: every player weapon on a brigand, every adult human enemy, no wound
## from a blow that did nothing, and the switch off changing nothing for any weapon.

# en_brigand's body and place per weapon (slots of ExactCase): arrows and a thrown knife need the bare chest of the hooded one
# (2: the plated one's breastplate takes none); the hand axe the hatted one (1), a step back, where its wedge lies on the skin
const BODY_OF: Array[int] = [0, 0, 0, 1, 0, 2, 2, 2]
const AXE_AT_M: float = 1.0
const BARE: int = 2

## Distance of a rest point from the body's rest surface, and whether the nearest triangle is gear.
static func _under(a: CombatActor, point: Vector3) -> Vector2:
	var src: MeshSlicer.Source = MeshSlicer.read((a.get_node("Dismemberment") as Dismemberment).body_mesh().mesh as ArrayMesh)
	var best: float = INF
	var gear: float = 0.0
	for t: int in range(src.tri_seg.size()):
		var x: Vector3 = ExactBody._rest(src, src.indices[t * 3])
		var y: Vector3 = ExactBody._rest(src, src.indices[t * 3 + 1])
		var z: Vector3 = ExactBody._rest(src, src.indices[t * 3 + 2])
		var n: Vector3 = (y - x).cross(z - x)
		if n.length_squared() < 1e-14:
			continue
		var on: Vector3 = Plane(n.normalized(), x).project(point)
		var bary: Vector3 = Geometry3D.get_triangle_barycentric_coords(on, x, y, z)
		var d: float = point.distance_to(on)
		if minf(bary.x, minf(bary.y, bary.z)) < -0.001:
			d = INF
			for edge: PackedVector3Array in [PackedVector3Array([x, y]), PackedVector3Array([y, z]), PackedVector3Array([z, x])]:
				d = minf(d, point.distance_to(Geometry3D.get_closest_point_to_segment(point, edge[0], edge[1])))
		if d < best:
			best = d
			gear = 1.0 if src.colors[src.indices[t * 3]].a < 0.5 else 0.0
	return Vector2(best, gear)


func test_every_weapon_leaves_the_wound_of_its_class() -> void:
	var kinds: Array[ExactWound.Kind] = [ExactWound.Kind.GASH, ExactWound.Kind.STAB, ExactWound.Kind.CRUSH, ExactWound.Kind.GASH,
			ExactWound.Kind.GASH, ExactWound.Kind.STAB, ExactWound.Kind.STAB, ExactWound.Kind.GASH]
	for slot: int in range(8):
		await _setup(slot)
		var a: CombatActor = await _foe(&"en_brigand", AXE_AT_M if slot == AXE else AT_M[slot], [Enums.BodyPart.TORSO], BODY_OF[slot])
		assert_true(await _attack(slot, a), "%s lands" % NAMES[slot])
		if slot == FORK:                              # its holes are read a few ticks after, as the drawn fork goes in
			for i: int in range(8):
				_step(1)
				await _tree.physics_frame
		var e: ExactBody = _exact(a)
		assert_not_null(e, "%s: an exact body" % NAMES[slot])
		if e == null:
			continue
		assert_eq(e.wounds.count(), 1, "%s: one wound" % NAMES[slot])
		if e.wounds.count() == 0:
			continue
		var w: ExactWound = e.wounds.wounds()[0]
		assert_eq(w.kind, kinds[slot], "%s: its kind" % NAMES[slot])
		var line: float = w.points[0].distance_to(w.points[w.points.size() - 1])
		print("[EXACT] %s: kind %d, %d points, ends %.3f apart, half width %.3f, depth %.2f" % [NAMES[slot], w.kind,
				w.points.size(), line, w.half_width_m, w.depth])
		for point: Vector3 in w.points:
			var under: Vector2 = _under(a, point)
			assert_true(under.x < 0.01 or w.shape == ExactWound.Shape.SLIT, "%s: on the skin (%.3f off)" % [NAMES[slot], under.x])
			if not w.on_gear:                       # a tine's hole may be in a strap that lies on the body
				assert_eq(under.y, 0.0, "%s: not on gear" % NAMES[slot])
		match slot:
			SWORD:
				assert_true(line > 0.09 and w.half_width_m <= 0.016, "a long gash: %.3f" % line)
			AXE:
				assert_true(line < 0.11 and w.half_width_m >= 0.007 and w.depth >= 0.8, "short, deep, wide: %.3f %.3f %.2f" % [line, w.half_width_m, w.depth])
				assert_eq(w.shape, ExactWound.Shape.WEDGE, "a chop's wedge")
			KNIFE:
				assert_eq(w.shape, ExactWound.Shape.SLIT, "a thrust of a blade: a slit")
				assert_true(absf(line - 0.036) < 0.004 and w.half_width_m < 0.0065, "as wide as the blade: %.3f" % line)
			FORK:
				var frame: Transform3D = _p.combat.rig.weapon_frame()
				var drawn: PackedVector3Array = BladePlane.tines(_p.combat.rig.model, frame)
				assert_eq(drawn.size(), 3, "three tines on the drawn model")
				# a hole for each tine that goes in and none for one that misses; a blow the drawn fork passes by lands all three
				# (where they lie against the drawn tines: test_exact_fork.gd)
				print("[EXACT] fork: %d tines touching, %d holes" % [e.tines_touching, w.points.size()])
				assert_eq(w.points.size(), e.tines_touching if e.tines_touching > 0 else 3, "one puncture per tine that goes in")
			CLUB:
				assert_true(w.points.size() >= 3 and w.half_width_m > 0.03, "a crushed patch and the spikes' punctures")
			BOW, CROSSBOW, THROWN:
				if slot == THROWN:
					assert_eq(w.shape, ExactWound.Shape.SLIT, "a thrown blade: a slit")
					assert_true(absf(line - 0.036) < 0.004 and w.half_width_m < 0.0065, "as wide as the blade: %.3f" % line)
				else:
					assert_eq(w.points.size(), 1, "one puncture")
				var stuck: Array[Projectile] = ProjectilePool.ensure(a).stuck_list()
				assert_eq(stuck.size(), 1, "%s stays in the body" % NAMES[slot])
				if stuck.size() == 1:
					# the shaft passes through the wound
					var at: Vector3 = e.wounds.wounds()[0].points[floori(float(w.points.size()) / 2.0)]
					var src_point: Vector3 = _posed_of(a, at)
					var tip: Vector3 = stuck[0].global_position
					var back: Vector3 = stuck[0].global_transform.basis.z.normalized()
					var off: float = src_point.distance_to(Geometry3D.get_closest_point_to_segment(src_point, tip - back * 0.02, tip + back * 0.4))
					assert_true(off < 0.04, "%s: the shaft stands in its wound (%.3f off)" % [NAMES[slot], off])


## Where the rest point `rest` of the skin is now (world): from the triangle it lies on. (The nearest vertex can be some
## centimetres off on the forged bodies.)
static func _posed_of(a: CombatActor, rest: Vector3) -> Vector3:
	var cutter: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	var src: MeshSlicer.Source = MeshSlicer.read(cutter.body_mesh().mesh as ArrayMesh)
	var posed: PackedVector3Array = MeshSlicer.skin(src, ExactBody.pose_of(cutter.skeleton(), cutter.segment_map()))
	var best: int = -1
	var best_d: float = INF
	var best_w: Vector3 = Vector3.ZERO
	for t: int in range(0, src.indices.size(), 3):
		var x: Vector3 = src.verts[src.indices[t]]
		var y: Vector3 = src.verts[src.indices[t + 1]]
		var z: Vector3 = src.verts[src.indices[t + 2]]
		var face: Plane = Plane(x, y, z)
		if face.normal.length_squared() < 0.5:
			continue
		var on: Vector3 = face.project(rest)
		var w: Vector3 = Geometry3D.get_triangle_barycentric_coords(on, x, y, z)
		if w.x >= -0.01 and w.y >= -0.01 and w.z >= -0.01 and on.distance_to(rest) < best_d:
			best = t
			best_d = on.distance_to(rest)
			best_w = w
	if best < 0:
		return Vector3.INF
	var at: Vector3 = posed[src.indices[best]] * best_w.x + posed[src.indices[best + 1]] * best_w.y \
			+ posed[src.indices[best + 2]] * best_w.z
	return cutter.skeleton().global_transform * at


## A blow by hand, as ExactBody and the actor get it.
func _blow(a: CombatActor, outcome: Enums.HitOutcome, damage: float, height: float = 1.25) -> void:
	var at: Vector3 = a.global_position + Vector3(0.0, height, 0.0)
	var eye: Vector3 = _p.camera.global_position
	a.exact_blow = BladePlane.point(eye, at - eye, at, ExactCuts.tuning().class_for(&"wpn_bow", Enums.TAG_PIERCE))
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.damage = damage
	info.tags = Enums.TAG_PIERCE
	info.point = at
	info.direction = at - eye
	var result: HitResult = HitResult.new()
	result.outcome = outcome
	result.part = Enums.BodyPart.TORSO
	result.damage_dealt = damage
	a.apply_hit(info, result)


func _wounds_of(a: CombatActor) -> int:
	return _exact(a).wounds.count() if _exact(a) != null else 0


func test_blows_that_do_nothing_leave_no_wound() -> void:
	await _setup(SWORD)
	var a: CombatActor = await _foe(&"en_brigand", 1.2, [], BARE)      # (a shot at a breastplate leaves no wound at all)
	for quiet: Enums.HitOutcome in [Enums.HitOutcome.BLOCKED, Enums.HitOutcome.PARRIED, Enums.HitOutcome.EVADED, Enums.HitOutcome.HIT]:
		_blow(a, quiet, 0.0)
		print("[EXACT] quiet %d: %d wounds" % [quiet, _wounds_of(a)])
	a.hit_gate = func(_i: HitInfo) -> bool: return false
	_blow(a, Enums.HitOutcome.HIT, 20.0)
	print("[EXACT] warded: %d wounds" % _wounds_of(a))
	assert_eq(_wounds_of(a), 0, "blocked, parried, evaded, harmless and warded blows leave nothing")
	a.hit_gate = Callable()
	_blow(a, Enums.HitOutcome.HIT, 20.0)
	assert_eq(_wounds_of(a), 1, "the same blow that lands does")


func test_every_adult_human_enemy_takes_wounds_and_nothing_else_does() -> void:
	await _setup(SWORD)
	var wounded: Array[StringName] = []
	for def: Resource in Content.all_of(ActorDef):
		var id: StringName = (def as ActorDef).id
		if (def as ActorDef).scene == null or not String(id).begins_with("en_"):
			continue
		var a: CombatActor = await _foe(id, 1.5, [])
		if a == null:
			continue
		# a shot that sticks in a strap or a plate leaves no wound: a few places on the chest and belly, until one does
		for height: float in [1.25, 1.1, 1.4, 0.95]:
			_blow(a, Enums.HitOutcome.HIT, 20.0, height)
			if _wounds_of(a) > 0:
				break
		if _wounds_of(a) > 0:
			wounded.append(id)
		var listed: bool = ExactCuts.tuning().actor_ids.has(id)
		assert_eq(_wounds_of(a) > 0, listed, "%s: wounded only when listed" % id)
		a.free()
		DismemberGuard.clear()
	for id: StringName in [&"en_straw_man", &"en_shade", &"en_demon", &"en_wolf_timber", &"en_dummy"]:
		assert_false(wounded.has(id), "%s stays as before" % id)
	assert_eq(wounded.size(), ExactCuts.tuning().actor_ids.size(), "every listed id is an enemy that was wounded: %s" % str(wounded))
	# a child, listed or not, is never wounded
	var child: CombatActor = await _foe(&"en_villager", 1.5, [])
	var def: ActorDef = child.actor_def.duplicate() as ActorDef
	def.age_group = Enums.AgeGroup.CHILD
	child.actor_def = def
	var was: bool = Settings.children_can_be_harmed
	Settings.children_can_be_harmed = true                  # off, the blow would not land at all
	_blow(child, Enums.HitOutcome.HIT, 20.0)
	Settings.children_can_be_harmed = was
	assert_eq(_wounds_of(child), 0, "never a child")


func test_every_body_has_its_gear_listed_and_every_count_matches() -> void:
	var tuning: ExactCuts = ExactCuts.tuning()
	var bodies: Array[String] = []
	bodies.append_array(YardFights.VILLAGER_BODIES)
	for id: StringName in tuning.actor_ids:
		var def: ActorDef = Content.actor(id)
		var actor: CombatActor = def.scene.instantiate() as CombatActor
		var arch: ArchetypeDef = Content.get_def(actor.archetype_id) as ArchetypeDef
		for path: String in arch.model_candidates:
			if ResourceLoader.exists(path):
				bodies.append(path)
		for scene: PackedScene in arch.models:
			bodies.append(scene.resource_path)
		actor.free()
	var seen: Dictionary[StringName, bool] = {}
	for path: String in bodies:
		var name: StringName = StringName(path.get_file().get_basename())
		if seen.has(name) or not path.begins_with("res://assets/forged/"):
			continue
		seen[name] = true
		# the gear is listed for the mesh that is cut: the light sibling's, where the body has one (ExactBody.cut_mesh)
		var light: String = path.get_basename() + ExactBody.LIGHT + ".glb"
		if ResourceLoader.exists(light):
			name = StringName(light.get_file().get_basename())
			path = light
		assert_true(tuning.gear_tris.has(name), "%s has no gear entry in ExactCuts.gear_tris" % name)
		if not tuning.gear_tris.has(name):
			continue
		var model: Node = (load(path) as PackedScene).instantiate()
		var mesh: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var src: MeshSlicer.Source = MeshSlicer.read(MeshSlicer.with_rest(mesh.mesh))
		var counts: PackedInt32Array = PackedInt32Array()
		counts.resize(src.comp_kind.size())
		for t: int in range(src.tri_comp.size()):
			counts[src.tri_comp[t]] += 1
		for want: int in tuning.gear_tris[name]:
			assert_true(counts.has(want), "%s: no piece of %d triangles: rebuilt? check ExactCuts.gear_tris" % [name, want])
		model.free()
	assert_true(seen.size() >= 22, "%d bodies checked" % seen.size())


func test_a_robe_hung_from_the_head_takes_the_chests_gash() -> void:
	await _setup(SWORD)
	var a: CombatActor = await _foe(&"en_sister", 1.5, [])
	assert_eq(ExactCutProbe.six(a), 6, "six blows land on her")
	var src: MeshSlicer.Source = MeshSlicer.read((a.get_node("Dismemberment") as Dismemberment).body_mesh().mesh as ArrayMesh)
	var w: ExactWound = _exact(a).wounds.wounds()[0]          # the chest gash
	var on_robe: int = 0
	for point: Vector3 in w.points:
		var best: float = INF
		var seg: int = -1
		for t: int in range(src.tri_seg.size()):
			var x: Vector3 = src.verts[src.indices[t * 3]]
			var y: Vector3 = src.verts[src.indices[t * 3 + 1]]
			var z: Vector3 = src.verts[src.indices[t * 3 + 2]]
			var n: Vector3 = (y - x).cross(z - x)
			if n.length_squared() < 1e-14:
				continue
			var on: Vector3 = Plane(n.normalized(), x).project(point)
			var bary: Vector3 = Geometry3D.get_triangle_barycentric_coords(on, x, y, z)
			if minf(bary.x, minf(bary.y, bary.z)) >= -0.001 and point.distance_to(on) < best:
				best = point.distance_to(on)
				seg = src.tri_seg[t]
		if seg == DismemberRules.HEAD and best < 0.002:
			on_robe += 1
	assert_true(on_robe >= w.points.size() - 1, "the gash lies on the robe, not under it: %d of %d" % [on_robe, w.points.size()])


func test_a_wound_on_the_head_is_small() -> void:
	await _setup(SWORD)
	var a: CombatActor = await _foe(&"en_villager", 1.5, [])
	ExactCutProbe.six(a)
	var e: ExactBody = _exact(a)
	var chest: float = ExactWounds.size_of(e.wounds.wounds()[0])
	var head: PackedVector3Array = ExactCutProbe.line(a.skeleton, DismemberRules.HEAD)
	var face: Vector3 = head[0].lerp(head[1], 0.5)
	assert_true(ExactCutProbe.cut(e, face + a.forward() * 1.1, face, Vector3.UP, a.forward().cross(Vector3.UP).normalized(), Enums.BodyPart.HEAD))
	var w: ExactWound = e.last_wound
	var length: float = 0.0
	for i: int in range(1, w.points.size()):
		length += w.points[i].distance_to(w.points[i - 1])
	print("[EXACT] head gash %.3f long, half width %.4f, depth %.2f" % [length, w.half_width_m, w.depth])
	assert_true(length > 0.02 and length < 0.11, "shorter than the face is wide: %.3f" % length)
	assert_true(w.half_width_m < 0.008 and w.depth <= ExactCuts.tuning().head_depth + 0.001, "narrow and shallow: %.4f %.2f" % [w.half_width_m, w.depth])
	assert_true(ExactWounds.size_of(w) < chest * 0.5, "far smaller than the chest's")


## The sword's severing on every listed body: the arm comes off, at the cut or at its joint, and nothing breaks.
func test_the_sword_takes_an_arm_off_every_listed_body() -> void:
	await _setup(SWORD)
	for id: StringName in ExactCuts.tuning().actor_ids:
		var a: CombatActor = await _foe(id, 1.5, [])
		var e: ExactBody = ExactBody.of(a)
		assert_not_null(e, "%s: an exact body" % id)
		if e != null:
			ExactCutProbe.sever_right_arm(a, e, _p.camera.global_position)
			e.flush()
			var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
			print("[EXACT] %s: severed mask %x, at the drawn cut %x" % [id, d.severed_mask, d.exact_mask])
			assert_true(d.severed_mask != 0, "%s: the arm is off" % id)
		a.free()
		DismemberGuard.clear()


## A fixed piece of work of the same kind as writing wounds, over as much memory (16 bodies' wounds and materials, nine of
## them a turn): what this machine makes of it now is the yardstick for the wounds' own time, in microseconds. A piece of work
## that fitted the cache stood 1.6 x too well on a PC under load. Changing it changes WOUNDS_LIMIT.
class Yard extends RefCounted:
	const ROWS: Array[StringName] = [&"ew_run", &"ew_down", &"ew_info", &"ew_extra"]
	var _wounds: Array[ExactWound] = []
	var _materials: Array[ShaderMaterial] = []
	var _at: int = 0

	func _init() -> void:
		for i: int in range(16):
			var material: ShaderMaterial = ShaderMaterial.new()
			material.shader = load(ExactWounds.SHADER_PATH) as Shader
			_materials.append(material)
			for k: int in range(6):
				var w: ExactWound = ExactWound.new()
				for j: int in range(8):
					w.points.append(Vector3(0.01 * float(j), 1.0 + 0.1 * float(k), 0.12))
					w.normals.append(Vector3(0.1 * float(k), 0.1, 1.0).normalized())
				_wounds.append(w)

	func turn() -> int:
		var start: int = Time.get_ticks_usec()
		for n: int in range(9):
			_at = (_at + 1) % 16
			var rows: Array[PackedVector4Array] = []
			for r: int in range(4):
				var row: PackedVector4Array = PackedVector4Array()
				row.resize(18)
				rows.append(row)
			for k: int in range(6):
				var w: ExactWound = _wounds[_at * 6 + k]
				for j: int in range(3):
					var normal: Vector3 = w.normals[j]
					var flat: Vector3 = Vector3.DOWN - normal * Vector3.DOWN.dot(normal)
					var share: float = smoothstep(0.15, 0.55, flat.length())
					var length: float = (0.05 + 0.2 * w.depth) * (1.0 - exp(-float(j + k) * 0.1)) * share * w.soak_scale
					var from: Vector3 = w.points[j]
					rows[0][k * 3 + j] = Vector4(from.x, from.y, from.z, length)
					rows[1][k * 3 + j] = Vector4(flat.x, flat.y, flat.z, share)
				rows[2][k] = Vector4(float(w.points.size()), w.half_width_m, w.depth, w.age_s)
				rows[3][k] = Vector4(w.force, w.stretch, float(w.kind) * 2.0, float(w.shape))
			_materials[_at].set_shader_parameter(&"wound_count", 6)
			for r: int in range(4):
				_materials[_at].set_shader_parameter(ROWS[r], rows[r])
		return Time.get_ticks_usec() - start


## 16 wounded enemies: the wounds' own work per tick, against the yardstick timed right beside it. The same two seconds are
## played WOUNDS_PASSES times and each tick counts with its fastest pass: other programs on the machine only ever add time,
## and not to the same tick every pass; a slow core or a low clock slows both alike. A slowdown of the code is in every pass.
## (A cost paid only once, in the first pass, is not seen here.) The frame cost itself: tools/capture/exact_perf.tscn.
const WOUNDS_TICKS: int = 120
const WOUNDS_PASSES: int = 9
const WOUNDS_LIMIT: float = 2.4                 # x the yardstick; 1.4 when set, about 2.6 with the writing done twice

func test_the_wounds_of_sixteen_cost_little_per_tick() -> void:
	await _setup(SWORD)
	var bodies: Array[ExactWounds] = []
	var ids: Array[StringName] = ExactCuts.tuning().actor_ids
	for i: int in range(16):
		var a: CombatActor = await _foe(ids[i % ids.size()], 1.5 + 0.3 * float(i), [])
		ExactCutProbe.six(a)
		bodies.append(_exact(a).wounds)
	var phases: PackedFloat32Array = PackedFloat32Array()
	var ages: Array[PackedFloat32Array] = []
	for e: ExactWounds in bodies:
		phases.append(e._since_push)
		var of_body: PackedFloat32Array = PackedFloat32Array()
		for w: ExactWound in e.wounds():
			of_body.append(w.age_s)
		ages.append(of_body)
	var yardstick: Yard = Yard.new()
	var fastest: PackedInt64Array = PackedInt64Array()
	var yard: PackedInt64Array = PackedInt64Array()
	fastest.resize(WOUNDS_TICKS)
	yard.resize(WOUNDS_TICKS)
	fastest.fill(1 << 40)
	yard.fill(1 << 40)
	var first_writes: int = 0
	var worst: int = 0
	for turn: int in range(WOUNDS_PASSES):
		for i: int in range(bodies.size()):
			bodies[i]._since_push = phases[i]
			for k: int in range(ages[i].size()):
				bodies[i].wounds()[k].age_s = ages[i][k]
		var writes: int = 0
		for k: int in range(WOUNDS_TICKS):
			var before: int = _pushes(bodies)
			yard[k] = mini(yard[k], yardstick.turn())
			var start: int = Time.get_ticks_usec()
			for e: ExactWounds in bodies:
				e.tick(DT)
			fastest[k] = mini(fastest[k], Time.get_ticks_usec() - start)
			var wrote: int = _pushes(bodies) - before
			worst = maxi(worst, wrote)
			writes += wrote
		if turn == 0:
			first_writes = writes
		assert_eq(writes, first_writes, "every pass does the same work")
	var wounds_ms: float = 0.0
	var yard_ms: float = 0.0
	for k: int in range(WOUNDS_TICKS):
		wounds_ms += float(fastest[k]) / 1000.0 / float(WOUNDS_TICKS)
		yard_ms += float(yard[k]) / 1000.0 / float(WOUNDS_TICKS)
	var ratio: float = wounds_ms / maxf(yard_ms, 0.000001)
	print("[EXACT] 16 wounded: %.3f ms per tick, yardstick %.3f ms, ratio %.2f, %d writes, most in one tick %d" % [wounds_ms,
			yard_ms, ratio, first_writes, worst])
	assert_true(first_writes > 0, "the runs were written")
	assert_true(worst <= 8, "the bodies do not all write in the same tick: %d" % worst)
	assert_true(ratio < WOUNDS_LIMIT, "%.2f x the yardstick (%.3f ms per tick)" % [ratio, wounds_ms])


static func _pushes(bodies: Array[ExactWounds]) -> int:
	var out: int = 0
	for e: ExactWounds in bodies:
		out += e.pushes
	return out


## What a fight with the weapon books and draws from its dice.
func _fight(slot: int) -> Dictionary:
	await _setup(slot)
	var parts: Array[Enums.BodyPart] = [Enums.BodyPart.TORSO]
	if slot < BOW:
		parts = [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R]
	var a: CombatActor = await _foe(&"en_brigand", AT_M[slot], parts)
	a.health = 45.0
	_p.wounds._set_points(5)
	_p.wounds.note_combat()
	_step(2)
	var cede: Array[StringName] = [InputActions.CEDE]
	_step(30, cede)
	_step(1)
	var damage: Array[float] = []
	a.damaged.connect(func(_i: HitInfo, r: HitResult) -> void: damage.append(r.damage_dealt))
	var worn: String = ((a.get_node("Dismemberment") as Dismemberment).body_mesh().get_active_material(0) as ShaderMaterial).shader.resource_path
	for i: int in range(3):
		if not a.is_dead():
			await _attack(slot, a)
	# a slice is worked out on another thread: on a slow machine its pieces are not yet counted when the blow is over
	var exact: ExactBody = _exact(a)
	for i: int in range(120):
		if exact == null or not exact.pending():
			break
		_step(1)
		await _tree.physics_frame
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	var body: MeshInstance3D = d.body_mesh()
	return {"worn": worn, "damage": damage, "health": a.health, "mask": d.severed_mask, "limbs": d.limbs_made,
			"rng": Rng.stream(d.tuning.rng_stream).state, "break": Rng.stream(Projectile.BREAK_STREAM).state,
			"exact": _exact(a) != null, "shader": (body.get_active_material(0) as ShaderMaterial).shader.resource_path,
			"mesh": body.mesh.resource_path, "stuck": ProjectilePool.ensure(a).stuck_count()}


func test_switch_off_changes_nothing_for_any_weapon() -> void:
	var ids: Array[StringName] = ExactCuts.tuning().actor_ids
	var classes: Array[ExactWoundClass] = ExactCuts.tuning().classes
	for slot: int in range(8):
		ExactCuts.enabled = false
		var off: Dictionary = await _fight(slot)
		ExactCuts.tuning().actor_ids = [] as Array[StringName]
		ExactCuts.tuning().classes = [] as Array[ExactWoundClass]
		var without: Dictionary = await _fight(slot)
		ExactCuts.tuning().actor_ids = ids
		ExactCuts.tuning().classes = classes
		var hits: Array = off["damage"]
		assert_true(hits.size() > 0, "%s: blows landed" % NAMES[slot])
		var made: bool = off["exact"]
		assert_false(made, "%s: no ExactBody" % NAMES[slot])
		assert_eq(off["shader"], off["worn"], "%s: the skin it was spawned in" % NAMES[slot])
		var plain: bool = [SkinMaterial.SHADER_PATH, ExactWounds.FILM_SKIN_PATH].has(off["shader"])
		assert_true(plain, "%s: no wound shader (%s)" % [NAMES[slot], off["shader"]])
		assert_eq(off, without, "%s: the same as without the feature" % NAMES[slot])
		# and switched on, the same damage for the same blows: a wound is only drawn
		ExactCuts.enabled = true
		var on: Dictionary = await _fight(slot)
		var wounded: bool = on["exact"]
		assert_true(wounded, "%s: switched on, the body is wounded" % NAMES[slot])
		if slot != SWORD:
			for key: String in ["damage", "health", "mask", "limbs"]:
				if key == "mask" and slot == AXE:
					# the axe severs along its own edge, so the cut may sit elsewhere than at the joint
					var mask: int = on[key]
					assert_true(mask != 0, "handaxe: switched on, it still severs")
					continue
				assert_eq(on[key], off[key], "%s: %s unchanged by the switch" % [NAMES[slot], key])


## A stuck shaft lies as it flew, with the exact cuts as without them.
func test_a_stuck_shaft_keeps_its_flight() -> void:
	for slot: int in [BOW, THROWN]:
		var ways: Array[Vector3] = []
		for on: bool in [false, true]:
			ExactCuts.enabled = on
			await _setup(slot)
			var a: CombatActor = await _foe(&"en_brigand", AT_M[slot], [Enums.BodyPart.TORSO])
			assert_true(await _attack(slot, a), "%s lands" % NAMES[slot])
			var stuck: Array[Projectile] = ProjectilePool.ensure(a).stuck_list()
			assert_eq(stuck.size(), 1, "%s stays in the body" % NAMES[slot])
			if stuck.size() == 1:
				ways.append(-stuck[0].global_basis.z)
		if ways.size() == 2:
			var off: float = rad_to_deg(ways[0].angle_to(ways[1]))
			assert_true(off < 2.0, "%s: %.1f deg off its flight" % [NAMES[slot], off])


# --- what comes with the switch, and only with it ------------------------------------------------
const AXE_MAT: String = "mat_held_axe"


func _axe_heads() -> int:
	var out: int = 0
	for node: Node in _p.combat.rig.model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		for s: int in range(mi.mesh.get_surface_count()):
			var worn: ShaderMaterial = mi.get_active_material(s) as ShaderMaterial
			if worn != null and worn.resource_name == AXE_MAT:
				out += 1
	return out


func _gore_entry() -> bool:
	var menu: PauseMenu = PauseMenu.new()
	_root.add_child(menu)
	var found: bool = false
	for node: Node in menu.gameplay_page.find_children("*", "Button", true, false):
		found = found or (node as Button).text.begins_with(tr(&"UI_GORE"))
	menu.free()
	return found


func test_the_switch_off_keeps_the_game_as_it_was() -> void:
	for on: bool in [false, true]:
		ExactCuts.enabled = on
		await _setup(AXE)
		assert_eq(_axe_heads() > 0, on, "the hand axe's own head, switch %s" % on)
		assert_eq(_gore_entry(), on, "the gore row in the pause menu, switch %s" % on)
		var a: CombatActor = await _foe(&"en_brigand", 2.0, [])
		a._on_severed(DismemberRules.HAND_R)
		assert_eq(a.arms_lost, 1 if on else 0, "a severed hand, switch %s" % on)


## The hand axe high on the chest of the two bodies that wear nothing there: a horizontal chop at this height lies above the
## chest's top along its whole length unless it is taken a little lower; and the straight wedge stays on the curve of the chest.
func test_the_axe_wounds_a_bare_chest_wherever_it_lands() -> void:
	for variant: int in [1, BARE]:
		for dist: float in [0.85, 0.9, 0.95, 1.0, 1.05]:
			for pitch: float in [0.05, 0.0, -0.3]:
				await _setup(AXE)
				var a: CombatActor = await _foe(&"en_brigand", dist, [Enums.BodyPart.TORSO], variant)
				_p.set_look(0.0, pitch)
				_step(10)
				var where: String = "body %d, %.2f m, pitch %.2f" % [variant, dist, pitch]
				assert_true(await _attack(AXE, a), "%s: lands" % where)
				var e: ExactBody = _exact(a)
				assert_true(e != null and e.wounds.count() == 1, "%s: a wound" % where)
				if e == null or e.wounds.count() == 0:
					continue
				var w: ExactWound = e.wounds.wounds()[0]
				var neck: float = a.skeleton.get_bone_global_rest(a.skeleton.find_bone("neck_01")).origin.y
				var normal: Vector3 = w.normals[0]
				var from: Vector3 = w.points[0]
				var line: Vector3 = w.points[w.points.size() - 1] - from
				line = (line - normal * line.dot(normal)).normalized()
				for point: Vector3 in w.points:
					assert_true(point.y < neck - 0.05, "%s: below the neck (%.3f under %.3f)" % [where, point.y, neck])
					var under: Vector2 = _under(a, point)
					assert_true(under.x < 0.005, "%s: on the skin (%.3f off)" % [where, under.x])
					var seen: Vector3 = point - from - normal * (point - from).dot(normal)
					var aside: float = (seen - line * seen.dot(line)).length()
					assert_true(aside < 0.002, "%s: straight as seen from the front (%.4f aside)" % [where, aside])
