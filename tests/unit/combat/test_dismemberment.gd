extends TestCase
## M2-H: dismemberment (architecture.md 6.4, game-design.md 8.2). Rules, masks per segment and chain, the severed limb as a
## keep_only instance, the guard (24-limb cap, children refused, Ire only, the only writer of severed_mask), head sever kills,
## executions, determinism with a seed.

const GLB: String = "res://assets/forged/characters/en_villager/en_villager.glb"
const ALL_BITS: int = 0x1FFF

var _tree: SceneTree
var _root: Node3D
var _rules: CombatTuning = load("res://content/rules/combat.tres") as CombatTuning


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_root = Node3D.new()
	_tree.root.add_child(_root)
	DismemberGuard.clear()
	DismemberGuard.reduced_gore = false
	Rng.configure(1234, 1)
	BloodFx.ensure(_root)   # blood lives under this test's root, not under the runner


func after_each() -> void:
	DismemberGuard.clear()
	DismemberGuard.reduced_gore = false
	_root.free()


func _find_skeleton(n: Node) -> Skeleton3D:
	var sk: Skeleton3D = n as Skeleton3D
	if sk != null:
		return sk
	for c: Node in n.get_children():
		var f: Skeleton3D = _find_skeleton(c)
		if f != null:
			return f
	return null


func _actor(def: ActorDef = null) -> Dismemberment:
	var actor: Node3D = Node3D.new()
	_root.add_child(actor)
	var body: Node = (load(GLB) as PackedScene).instantiate()
	actor.add_child(body)
	var sk: Skeleton3D = _find_skeleton(body)
	var mi: MeshInstance3D = sk.get_child(0) as MeshInstance3D
	mi.material_override = SkinMaterial.make({})
	var d: Dismemberment = Dismemberment.new()
	d.name = "Dismemberment"
	d.actor_def = def
	actor.add_child(d)
	return d


func _body_mask(d: Dismemberment) -> int:
	var skeleton_mesh: MeshInstance3D = _find_skeleton(d.get_parent()).get_child(0) as MeshInstance3D
	var v: Variant = skeleton_mesh.get_instance_shader_parameter(&"severed_mask")
	return 0 if v == null else JsonUtil.to_int(v)


func _limb_keep(limb: SeveredLimb) -> int:
	var v: Variant = limb.mesh_instance().get_instance_shader_parameter(&"keep_only")
	return 0 if v == null else JsonUtil.to_int(v)


func _def(age: Enums.AgeGroup, faction: Enums.Faction = Enums.Faction.VILLAGE) -> ActorDef:
	var def: ActorDef = ActorDef.new()
	def.id = &"npc_test"
	def.age_group = age
	def.faction = faction
	return def


func _ire_hit(part: Enums.BodyPart, tags: int = Enums.TAG_SLASH) -> HitInfo:
	var h: HitInfo = HitInfo.new()
	h.is_ire = true
	h.damage = 26.0
	h.tags = tags
	h.part = part
	h.kind = Enums.MoveKind.HEAVY
	h.direction = Vector3(1.0, 0.0, 0.0)
	return h


func _result(part: Enums.BodyPart, wants: bool, killed: bool = false) -> HitResult:
	var r: HitResult = HitResult.new()
	r.part = part
	r.wants_sever = wants
	r.killed = killed
	r.damage_dealt = 52.0
	return r


# ------------------------------------------------------------------------------------------------ rules
func test_chain_masks_follow_the_joints() -> void:
	assert_eq(DismemberRules.chain_mask(DismemberRules.ARM_UP_L), 0b111 << 3)
	assert_eq(DismemberRules.chain_mask(DismemberRules.ARM_LO_R), 0b11 << 7)
	assert_eq(DismemberRules.chain_mask(DismemberRules.HAND_L), 1 << 5)
	assert_eq(DismemberRules.chain_mask(DismemberRules.LEG_UP_R), 0b11 << 11)
	assert_eq(DismemberRules.chain_mask(DismemberRules.PELVIS), (1 << 2) | (0b11 << 9) | (0b11 << 11))
	assert_eq(DismemberRules.chain_mask(DismemberRules.TORSO), ALL_BITS)
	for j: Vector2i in SkinTestBody.JOINTS:
		assert_eq(DismemberRules.PARENT[j.y], j.x, "parent of %d" % j.y)


func test_rules_decide_table() -> void:
	var arm: HitResult = _result(Enums.BodyPart.ARM_L, true)
	assert_eq(DismemberRules.decide(_ire_hit(Enums.BodyPart.ARM_L), arm), DismemberRules.ARM_UP_L, "Ire edge limb threshold: severs, nearest the body")
	var calm: HitInfo = _ire_hit(Enums.BodyPart.ARM_L)
	calm.is_ire = false
	assert_eq(DismemberRules.decide(calm, arm), DismemberRules.NONE, "outside Ire strikes only maim")
	assert_eq(DismemberRules.decide(_ire_hit(Enums.BodyPart.ARM_L, Enums.TAG_BLUNT), arm), DismemberRules.NONE, "blunt maims")
	assert_eq(DismemberRules.decide(_ire_hit(Enums.BodyPart.ARM_L, Enums.TAG_PIERCE), arm), DismemberRules.NONE, "a pierce does not cut")
	assert_eq(DismemberRules.decide(_ire_hit(Enums.BodyPart.ARM_L), _result(Enums.BodyPart.ARM_L, false)), DismemberRules.NONE, "below the limb threshold")
	assert_eq(DismemberRules.decide(_ire_hit(Enums.BodyPart.HEAD), _result(Enums.BodyPart.HEAD, false, false)), DismemberRules.NONE, "a head hit that does not kill stays on")
	assert_eq(DismemberRules.decide(_ire_hit(Enums.BodyPart.HEAD), _result(Enums.BodyPart.HEAD, false, true)), DismemberRules.HEAD)
	assert_eq(DismemberRules.decide(_ire_hit(Enums.BodyPart.TORSO), _result(Enums.BodyPart.TORSO, true, true)), DismemberRules.NONE, "the torso stays")
	var shot: HitInfo = _ire_hit(Enums.BodyPart.ARM_L)
	shot.kind = Enums.MoveKind.SHOT
	assert_eq(DismemberRules.decide(shot, arm), DismemberRules.NONE, "bolts do not cut")
	# nearest segment wins; segments already gone are skipped
	var d: Array[float] = [0.6, 0.2, 0.4]
	assert_eq(DismemberRules.decide(_ire_hit(Enums.BodyPart.ARM_L), arm, 0, d), DismemberRules.ARM_LO_L)
	assert_eq(DismemberRules.decide(_ire_hit(Enums.BodyPart.ARM_L), arm, 1 << 4, d), DismemberRules.HAND_L)


func test_rules_with_the_real_combat_rules() -> void:
	var def: DefenderState = DefenderState.new()
	def.health = 1000.0
	def.health_max = 1000.0
	def.part_damage[Enums.BodyPart.ARM_R] = 20.0
	var h: HitInfo = _ire_hit(Enums.BodyPart.ARM_R)
	h.damage = 26.0
	var r: HitResult = CombatRules.resolve(h, def, _rules)
	assert_true(r.wants_sever, "20 + 52 >= 40")
	assert_eq(DismemberRules.decide(h, r), DismemberRules.ARM_UP_R)
	h.is_ire = false
	r = CombatRules.resolve(h, def, _rules)
	assert_eq(DismemberRules.decide(h, r), DismemberRules.NONE)


func test_actor_allows_adults_and_hostile_beasts_only() -> void:
	assert_true(DismemberRules.actor_allows(Enums.AgeGroup.ADULT, Enums.Faction.VILLAGE))
	assert_false(DismemberRules.actor_allows(Enums.AgeGroup.CHILD, Enums.Faction.VILLAGE))
	assert_false(DismemberRules.actor_allows(Enums.AgeGroup.CHILD, Enums.Faction.WILD))
	assert_true(DismemberRules.actor_allows(Enums.AgeGroup.NOT_HUMAN, Enums.Faction.WILD))
	assert_true(DismemberRules.actor_allows(Enums.AgeGroup.NOT_HUMAN, Enums.Faction.PLAGUE))
	assert_false(DismemberRules.actor_allows(Enums.AgeGroup.NOT_HUMAN, Enums.Faction.VILLAGE), "village livestock")


# ------------------------------------------------------------------------------------------------ the body and the limb
func test_the_villager_binds() -> void:
	var d: Dismemberment = _actor()
	assert_true(d.is_bound())
	assert_eq(d.segment_map().present_mask, ALL_BITS, "13 segments")
	assert_true(d.segment_map().is_segmented())


func test_each_segment_cut_sets_the_right_bits() -> void:
	for seg: int in range(DismemberRules.SEGMENTS):
		var d: Dismemberment = _actor()
		var ok: bool = d.sever(seg)
		if seg == DismemberRules.TORSO:
			assert_false(ok, "the torso cannot be cut off")
			assert_eq(_body_mask(d), 0)
			continue
		assert_true(ok, "segment %d" % seg)
		var want: int = DismemberRules.chain_mask(seg)
		assert_eq(_body_mask(d), want, "body mask of segment %d" % seg)
		assert_eq(d.severed_mask, want)
		var limbs: Array[SeveredLimb] = DismemberGuard.live_limbs()
		assert_eq(limbs.size(), 1, "one limb for segment %d" % seg)
		assert_eq(_limb_keep(limbs[0]), want, "keep_only of segment %d" % seg)
		assert_eq(limbs[0].segment, seg)
		DismemberGuard.clear()


func test_a_chain_cut_after_a_part_only_takes_what_is_left() -> void:
	var d: Dismemberment = _actor()
	assert_true(d.sever(DismemberRules.ARM_LO_L))
	assert_eq(_body_mask(d), 0b11 << 4)
	assert_true(d.sever(DismemberRules.ARM_UP_L))
	assert_eq(_body_mask(d), 0b111 << 3)
	var limbs: Array[SeveredLimb] = DismemberGuard.live_limbs()
	assert_eq(limbs.size(), 2)
	assert_eq(_limb_keep(limbs[1]), 1 << 3, "the second limb is the upper arm only")
	assert_false(d.sever(DismemberRules.HAND_L), "already gone")
	assert_eq(DismemberGuard.live_count(), 2)


func test_body_and_limb_show_every_surface_exactly_once() -> void:
	var d: Dismemberment = _actor()
	assert_true(d.sever(DismemberRules.LEG_UP_L))
	var mesh: ArrayMesh = (_find_skeleton(d.get_parent()).get_child(0) as MeshInstance3D).mesh as ArrayMesh
	var uv: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var limb: SeveredLimb = DismemberGuard.live_limbs()[0]
	var body_mask: int = _body_mask(d)
	var keep: int = _limb_keep(limb)
	var body_shown: int = 0
	var limb_shown: int = 0
	for v: Vector2 in uv:
		if v.y > 0.95:
			continue
		var on_body: bool = not SkinTestBody.is_hidden(v, body_mask, 0)
		var on_limb: bool = not SkinTestBody.is_hidden(v, 0, keep)
		assert_true(on_body != on_limb, "each skin vertex is on the body or on the limb")
		body_shown += 1 if on_body else 0
		limb_shown += 1 if on_limb else 0
	assert_true(body_shown > 0 and limb_shown > 0)
	# the stump caps: one set on the body facing the cut, one on the limb facing the body
	var cap_body: bool = false
	var cap_limb: bool = false
	for v: Vector2 in uv:
		if v.y <= 0.95:
			continue
		if not SkinTestBody.is_hidden(v, body_mask, 0):
			cap_body = true
		if not SkinTestBody.is_hidden(v, 0, keep):
			cap_limb = true
	assert_true(cap_body and cap_limb, "stump caps on both sides of the cut")


func test_the_limb_is_a_rigid_body_with_a_collision_box() -> void:
	var d: Dismemberment = _actor()
	assert_true(d.sever(DismemberRules.ARM_UP_R))
	var limb: SeveredLimb = DismemberGuard.live_limbs()[0]
	assert_true(limb is RigidBody3D)
	assert_true(limb.mass > 1.0)
	var box: BoxShape3D = (limb.get_child(0) as CollisionShape3D).shape as BoxShape3D
	assert_not_null(box)
	assert_true(box.size.x >= 0.07 and box.size.y >= 0.07 and box.size.z >= 0.07)
	assert_true(box.size.length() < 1.2, "an arm is not bigger than a person: %s" % str(box.size))


# ------------------------------------------------------------------------------------------------ the guard
func test_the_cap_is_24_and_the_oldest_retire_first() -> void:
	var first: SeveredLimb = null
	for i: int in range(40):
		var d: Dismemberment = _actor()
		assert_true(d.sever(DismemberRules.HEAD))
		if i == 0:
			first = DismemberGuard.live_limbs()[0]
	assert_eq(DismemberGuard.live_count(), 24)
	assert_true(first.retiring, "the oldest is retiring")
	assert_false(DismemberGuard.live_limbs().has(first))


func test_children_are_never_cut() -> void:
	var d: Dismemberment = _actor(_def(Enums.AgeGroup.CHILD))
	for seg: int in range(1, DismemberRules.SEGMENTS):
		assert_false(d.sever(seg), "child segment %d" % seg)
	assert_eq(_body_mask(d), 0)
	assert_eq(DismemberGuard.live_count(), 0)
	assert_false(d.execute(DismemberRules.EXECUTE_DECAPITATE))
	d.on_hit(_ire_hit(Enums.BodyPart.HEAD), _result(Enums.BodyPart.HEAD, false, true))
	assert_eq(DismemberGuard.live_count(), 0)
	assert_false(DismemberGuard.can_sever(_def(Enums.AgeGroup.CHILD), _ire_hit(Enums.BodyPart.ARM_L)))
	assert_true(DismemberGuard.can_sever(_def(Enums.AgeGroup.ADULT), _ire_hit(Enums.BodyPart.ARM_L)))
	assert_false(DismemberGuard.can_sever(null, _ire_hit(Enums.BodyPart.ARM_L)))


func test_village_livestock_is_not_cut_but_a_wild_beast_is() -> void:
	var cow: Dismemberment = _actor(_def(Enums.AgeGroup.NOT_HUMAN, Enums.Faction.VILLAGE))
	assert_false(cow.sever(DismemberRules.ARM_UP_L))
	var wolf: Dismemberment = _actor(_def(Enums.AgeGroup.NOT_HUMAN, Enums.Faction.WILD))
	assert_true(wolf.sever(DismemberRules.ARM_UP_L))


func test_without_ire_nothing_is_cut() -> void:
	var d: Dismemberment = _actor()
	var h: HitInfo = _ire_hit(Enums.BodyPart.ARM_L)
	h.is_ire = false
	d.on_hit(h, _result(Enums.BodyPart.ARM_L, true))
	assert_eq(_body_mask(d), 0)
	assert_false(DismemberGuard.can_sever_kind(Enums.AgeGroup.ADULT, Enums.Faction.VILLAGE, h))


func test_on_hit_cuts_the_arm_nearest_the_hit() -> void:
	var d: Dismemberment = _actor()
	var seg_hand: Vector3 = d._segment_world_centre(DismemberRules.HAND_R)
	var h: HitInfo = _ire_hit(Enums.BodyPart.ARM_R)
	h.point = seg_hand
	d.on_hit(h, _result(Enums.BodyPart.ARM_R, true))
	assert_eq(_body_mask(d), 1 << 8, "a hit on the hand takes the hand")
	var d2: Dismemberment = _actor()
	var h2: HitInfo = _ire_hit(Enums.BodyPart.ARM_R)
	h2.point = d2._segment_world_centre(DismemberRules.ARM_UP_R)
	d2.on_hit(h2, _result(Enums.BodyPart.ARM_R, true))
	assert_eq(_body_mask(d2), 0b111 << 6, "a hit on the upper arm takes the whole arm")


func test_only_the_guard_writes_severed_mask() -> void:
	var offenders: Array[String] = []
	_scan("res://src", offenders)
	assert_eq(offenders, ["res://src/combat/dismemberment/dismember_guard.gd"], "writers of severed_mask")


func _scan(path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_scan(path.path_join(sub), out)
	for f: String in dir.get_files():
		if not f.ends_with(".gd"):
			continue
		var text: String = FileAccess.get_file_as_string(path.path_join(f))
		if text.contains("set_instance_shader_parameter(&\"severed_mask\"") or text.contains("set_instance_shader_parameter(\"severed_mask\""):
			out.append(path.path_join(f))


# ------------------------------------------------------------------------------------------------ signals, executions, determinism
func test_the_head_coming_off_kills() -> void:
	var d: Dismemberment = _actor()
	var cuts: Array[int] = []
	var kills: Array[int] = []
	d.severed.connect(func(s: int) -> void: cuts.append(s))
	d.killed_by_sever.connect(func() -> void: kills.append(1))
	d.on_hit(_ire_hit(Enums.BodyPart.HEAD), _result(Enums.BodyPart.HEAD, false, true))
	assert_eq(cuts, [1])
	assert_eq(kills.size(), 1)
	assert_eq(_body_mask(d), 1 << 1)
	# a hand does not kill
	var d2: Dismemberment = _actor()
	var kills2: Array[int] = []
	d2.killed_by_sever.connect(func() -> void: kills2.append(1))
	assert_true(d2.sever(DismemberRules.HAND_L))
	assert_eq(kills2.size(), 0)


func test_executions() -> void:
	var d: Dismemberment = _actor()
	var kills: Array[int] = []
	d.killed_by_sever.connect(func() -> void: kills.append(1))
	assert_true(d.execute(DismemberRules.EXECUTE_DECAPITATE, Vector3(0.0, 0.0, 1.0)))
	assert_eq(kills.size(), 1)
	assert_false(d.execute(DismemberRules.EXECUTE_DECAPITATE), "the head is gone already")
	assert_false(d.execute(&"nonsense"))
	var d2: Dismemberment = _actor()
	assert_true(d2.execute(DismemberRules.EXECUTE_LIMBS))
	assert_eq(_body_mask(d2), (0b111 << 3) | (0b111 << 6) | (0b11 << 9) | (0b11 << 11))
	assert_eq(DismemberGuard.live_count(), 5, "the head from before and four limbs")
	var d3: Dismemberment = _actor()
	assert_true(d3.execute(DismemberRules.EXECUTE_BISECT))
	assert_true(d3.dead_by_sever)


func test_determinism_with_a_seed() -> void:
	var runs: Array[Array] = []
	for run: int in range(2):
		DismemberGuard.clear()
		Rng.configure(99, 1)
		var d: Dismemberment = _actor()
		d.sever(DismemberRules.ARM_UP_L, _ire_hit(Enums.BodyPart.ARM_L), 40.0)
		d.sever(DismemberRules.LEG_UP_R, _ire_hit(Enums.BodyPart.LEG_R), 40.0)
		var out: Array = []
		for limb: SeveredLimb in DismemberGuard.live_limbs():
			out.append(limb.linear_velocity)
			out.append(limb.angular_velocity)
			out.append(limb.mass)
		runs.append(out)
	assert_eq(runs[0], runs[1])
	Rng.configure(100, 1)
	var other: Dismemberment = _actor()
	other.sever(DismemberRules.ARM_UP_L, _ire_hit(Enums.BodyPart.ARM_L), 40.0)
	assert_ne(DismemberGuard.live_limbs().back().linear_velocity, runs[0][0], "another seed, another throw")


func test_reduced_gore_still_cuts() -> void:
	DismemberGuard.reduced_gore = true
	var d: Dismemberment = _actor()
	assert_true(d.sever(DismemberRules.ARM_UP_L))
	assert_eq(_body_mask(d), 0b111 << 3)


func test_an_execution_plays_one_bone_crack_and_one_splash() -> void:
	var d: Dismemberment = _actor()
	var before: int = Audio.combat.plays
	assert_true(d.execute(DismemberRules.EXECUTE_LIMBS))
	assert_true(d.limbs_made >= 3, "several limbs came off (%d)" % d.limbs_made)
	assert_eq(Audio.combat.plays - before, 2, "hit_bone and blood_splat once, not once per limb")
