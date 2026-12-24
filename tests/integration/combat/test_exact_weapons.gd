extends TestCase
## Exact wounds through the game's own combat code: every player weapon on a brigand, every adult human enemy, no wound
## from a blow that did nothing, and the switch off changing nothing for any weapon.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const KNIFE: int = 0
const FORK: int = 1
const CLUB: int = 2
const AXE: int = 3
const SWORD: int = 4
const BOW: int = 5
const CROSSBOW: int = 6
const THROWN: int = 7
const AT_M: Array[float] = [0.8, 1.5, 0.95, 0.95, 1.0, 4.0, 4.0, 4.0]
const NAMES: Array[String] = ["knife", "pitchfork", "club", "handaxe", "sword", "bow", "crossbow", "throwing knife"]

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree
var _was_enabled: bool = false


func before_each() -> void:
	_was_enabled = ExactCuts.enabled
	ExactCuts.enabled = true


func after_each() -> void:
	ExactCuts.enabled = _was_enabled
	_end()
	Game.new_game(1)
	Soul.update_effects()


func _end() -> void:
	ProjectilePool.reset()
	if _root != null:
		DismemberGuard.clear()
		_root.free()
		_root = null


func _setup(slot: int) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_end()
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
		var now: Array[StringName] = pressed if i == 0 else none
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, now))
		_p._physics_process(DT)


func _foe(id: StringName, distance: float, parts: Array[Enums.BodyPart], variant: int = 0) -> CombatActor:
	var a: CombatActor = YardFights.spawn_one(_arena, id, _p.global_position + Vector3(0.0, 0.0, -distance), _p.global_position, variant)
	await _tree.physics_frame
	await _tree.physics_frame
	a.set_physics_process(false)
	a.health = 1000.0
	if not parts.is_empty():
		for z: HitZone in a.zones:
			if not parts.has(z.part):
				z.collision_layer = 0
	await _tree.physics_frame
	return a


## One attack with the weapon in hand, by the player's own commands; true when `a` took a blow.
func _attack(slot: int, a: CombatActor) -> bool:
	var had: int = a.hits_taken
	for i: int in range(6):
		_p.stamina.value = 100.0
		_p.stamina.winded_left = 0.0
		var attack: Array[StringName] = [InputActions.ATTACK]
		if slot < BOW:
			_step(1, attack, attack)
			_step(45)
		else:
			var aim: Array[StringName] = [InputActions.BLOCK]
			var both: Array[StringName] = [InputActions.BLOCK, InputActions.ATTACK]
			_step(20, aim, aim)
			_step(1, both, attack)
			_step(80 if slot == BOW else 30, both)
			_step(5, aim)
		for k: int in range(40):
			await _tree.physics_frame
			if a.hits_taken > had:
				break
		if a.hits_taken > had:
			var exact: ExactBody = _exact(a)
			if exact != null and slot == CLUB:
				exact.flush()                          # a club's blow is shown a few ticks later: not waited for by the clock
			return true
		_step(150)
	return false


func _exact(a: CombatActor) -> ExactBody:
	return a.get_node_or_null(ExactBody.NAME) as ExactBody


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
		var a: CombatActor = await _foe(&"en_brigand", AT_M[slot], [Enums.BodyPart.TORSO])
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
				var spacing: float = drawn[drawn.size() - 1].length()
				assert_eq(w.points.size(), 3, "one puncture per tine")
				# where they went in, on the posed body: across the look they are as far apart as the tines
				var to_world: Transform3D = (a.get_node("Dismemberment") as Dismemberment).skeleton().global_transform
				var look: Vector3 = (to_world * e.last_posed[floori(float(e.last_posed.size()) / 2.0)] - _p.camera.global_position).normalized()
				for i: int in range(1, mini(e.last_posed.size(), 3)):
					var step: Vector3 = to_world * e.last_posed[i] - to_world * e.last_posed[i - 1]
					var gap: float = (step - look * step.dot(look)).length()
					print("[EXACT] tine gap %.3f" % gap)
					assert_true(absf(gap - spacing) < 0.01, "the drawn tines' own spacing (%.3f m): %.3f" % [spacing, gap])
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
	var a: CombatActor = await _foe(&"en_brigand", 1.2, [])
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
	_blow(child, Enums.HitOutcome.HIT, 20.0)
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


## A bare point keeps its small ring round the shaft where a mantle or a hood (the head's segment) lies over the chest: it
## is not the torso's full-sized puncture, as it is not the head's.
func test_a_point_through_a_mantle_over_the_chest_stays_a_small_ring() -> void:
	await _setup(BOW)
	var a: CombatActor = await _foe(&"en_villager", 2.0, [])
	a.set_physics_process(false)
	var body: ExactBody = ExactBody.of(a)
	var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, DismemberRules.TORSO)
	for missile: StringName in [&"proj_arrow", &"proj_bolt"]:
		var wound_class: ExactWoundClass = ExactCuts.tuning().class_for(missile, Enums.TAG_PIERCE)
		var full: float = lerpf(wound_class.half_width_m.x, wound_class.half_width_m.y,
				clampf(20.0 / ExactCuts.tuning().gash_damage_full, 0.0, 1.0))
		var widths: Array[float] = []
		for height: float in [0.35, 0.75]:                      # the belly, then the chest the mantle hangs over
			var at: Vector3 = a.skeleton.global_transform * line[0].lerp(line[1], height)
			var blow: BladePlane.Blow = BladePlane.point(at + a.forward() * 2.0, -a.forward(), at, wound_class)
			var info: HitInfo = HitInfo.new()
			info.attacker_id = &"player"
			info.kind = Enums.MoveKind.SHOT
			info.damage = 20.0
			info.tags = Enums.TAG_PIERCE
			info.direction = -a.forward()
			var result: HitResult = HitResult.new()
			result.outcome = Enums.HitOutcome.HIT
			result.part = Enums.BodyPart.TORSO
			result.damage_dealt = 20.0
			assert_true(body.on_hit(blow, info, result), "%s wounds at %.2f" % [missile, height])
			widths.append(body.last_wound.half_width_m)
		assert_almost(widths[0], full, 0.0002, "%s on the belly: the torso's puncture, %.4f" % [missile, widths[0]])
		assert_almost(widths[1], full * ExactCuts.tuning().head_width, 0.0002,
				"%s through the mantle: the small ring, %.4f" % [missile, widths[1]])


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


## 16 wounded enemies: the wounds' own work per tick (budget 0.3 ms on the build machine; twice that fails here).
func test_the_wounds_of_sixteen_cost_little_per_tick() -> void:
	await _setup(SWORD)
	var bodies: Array[ExactWounds] = []
	var ids: Array[StringName] = ExactCuts.tuning().actor_ids
	for i: int in range(16):
		var a: CombatActor = await _foe(ids[i % ids.size()], 1.5 + 0.3 * float(i), [])
		ExactCutProbe.six(a)
		bodies.append(_exact(a).wounds)
	ExactWounds.tick_usec = 0
	var pushes: int = 0
	for e: ExactWounds in bodies:
		pushes -= e.pushes
	var worst: int = 0
	for k: int in range(120):
		var before: int = 0
		for e: ExactWounds in bodies:
			before += e.pushes
		for e: ExactWounds in bodies:
			e.tick(DT)
		var after: int = 0
		for e: ExactWounds in bodies:
			after += e.pushes
		worst = maxi(worst, after - before)
	for e: ExactWounds in bodies:
		pushes += e.pushes
	var per_tick_ms: float = float(ExactWounds.tick_usec) / 120.0 / 1000.0
	print("[EXACT] 16 wounded: %.3f ms per tick, %d writes, most in one tick %d" % [per_tick_ms, pushes, worst])
	assert_true(pushes > 0, "the runs were written")
	assert_true(worst <= 8, "the bodies do not all write in the same tick: %d" % worst)
	assert_true(per_tick_ms < 0.6, "%.3f ms per tick" % per_tick_ms)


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
	return {"damage": damage, "health": a.health, "mask": d.severed_mask, "limbs": d.limbs_made,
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
		assert_eq(off["shader"], SkinMaterial.SHADER_PATH, "%s: master_skin" % NAMES[slot])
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
