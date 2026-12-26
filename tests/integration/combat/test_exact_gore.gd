extends ExactCase
## The gore levels: looks only. Normal is as before, reduced gore beats every level, the same blows do the same at all three,
## pieces of flesh come only from the player's blows on adults, and a killing club blow can take a head apart without any
## rule seeing it.

const LEVELS: Array[DismemberGuard.Gore] = [DismemberGuard.Gore.NORMAL, DismemberGuard.Gore.HIGH, DismemberGuard.Gore.EXTREME]

var _was_wait: int = 0


func before_each() -> void:
	super.before_each()
	_was_wait = ExactCuts.tuning().wait_ticks_max
	ExactCuts.tuning().wait_ticks_max = 100000
	DismemberGuard.gore_level = DismemberGuard.Gore.NORMAL


func after_each() -> void:
	DismemberGuard.gore_level = DismemberGuard.Gore.NORMAL
	DismemberGuard.reduced_gore = false
	ExactCuts.tuning().wait_ticks_max = _was_wait
	ExactCuts.tuning().steady_ticks = 0
	super.after_each()


func _yard(slot: int) -> void:
	await _setup(slot)
	if BloodFx.instance() != null:
		BloodFx.instance().free()                     # (one left by an earlier test, with its pieces)
	BloodFx.ensure(_arena)


func _thrown() -> int:
	return FleshPieces.instance().thrown if FleshPieces.instance() != null else 0


func test_the_factors_of_each_level() -> void:
	var normal: GoreTuning = GoreTuning.current()
	for name_: String in ["wound_width", "wound_length", "crush_width", "soak", "run_length", "dent_depth", "dent_radius", "drops",
			"mist", "drop_size", "drop_speed", "decal_size", "decal_ring", "jet", "spray_time", "pool", "pool_speed", "crush_sheet", "drips"]:
		var at_normal: float = normal.get(name_)
		var high: float = GoreTuning.of(DismemberGuard.Gore.HIGH).get(name_)
		var extreme: float = GoreTuning.of(DismemberGuard.Gore.EXTREME).get(name_)
		assert_eq(at_normal, 1.0, "normal %s" % name_)
		assert_true(high >= 1.0 and extreme >= high, "%s rises: %.2f %.2f" % [name_, high, extreme])
	assert_eq(normal.pieces_kill, Vector2i.ZERO)
	assert_eq(GoreTuning.of(DismemberGuard.Gore.HIGH).pieces_kill, Vector2i.ZERO)
	assert_eq(GoreTuning.of(DismemberGuard.Gore.EXTREME).pieces_kill, Vector2i(14, 24))
	assert_false(normal.head_burst)
	DismemberGuard.gore_level = DismemberGuard.Gore.EXTREME
	DismemberGuard.reduced_gore = true
	assert_eq(GoreTuning.current(), GoreTuning.of(DismemberGuard.Gore.NORMAL), "reduced gore goes before Extreme")


func test_a_level_changed_in_play_holds_more_drops_and_reduced_gore_none() -> void:
	await _yard(SWORD)
	var fx: BloodFx = BloodFx.instance()
	var spurt: Callable = func() -> int:
		var burst: Node = fx._bursts[0]
		return (burst.get_node("Spurt") as GPUParticles3D).amount
	assert_eq(spurt.call(), BloodFx.SPURT_NODE_AMOUNT)
	DismemberGuard.gore_level = DismemberGuard.Gore.EXTREME
	BloodFx.spawn_hit(Vector3(0.0, 1.0, 0.0), Vector3.UP, 0.5)
	assert_eq(spurt.call(), roundi(BloodFx.SPURT_NODE_AMOUNT * GoreTuning.of(DismemberGuard.Gore.EXTREME).drops))
	DismemberGuard.reduced_gore = true
	BloodFx.spawn_hit(Vector3(0.0, 1.0, 0.0), Vector3.UP, 0.5)
	assert_eq(spurt.call(), BloodFx.SPURT_NODE_AMOUNT)


## Three blows with the weapon of `slot` on a brigand in Ire, at `level`: all that the rules made of them.
func _play_blows(slot: int, level: DismemberGuard.Gore) -> Dictionary:
	DismemberGuard.gore_level = level
	await _yard(slot)
	var parts: Array[Enums.BodyPart] = [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R]
	if slot >= BOW:
		parts = [Enums.BodyPart.TORSO]
	if slot == CLUB:
		parts = [Enums.BodyPart.HEAD]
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
	var exact: ExactBody = _exact(a)
	for i: int in range(120):
		if exact == null or not exact.pending():
			break
		_step(1)
		await _tree.physics_frame
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	return {"damage": damage, "health": a.health, "dead": a.is_dead(), "beheaded": a.is_beheaded(), "mask": d.severed_mask,
			"limbs": d.limbs_made, "sever": Rng.stream(d.tuning.rng_stream).state,
			"break": Rng.stream(Projectile.BREAK_STREAM).state, "stuck": ProjectilePool.ensure(a).stuck_count()}


func test_the_same_blows_do_the_same_at_every_level() -> void:
	for slot: int in [SWORD, AXE, CLUB, FORK, BOW]:
		var normal: Dictionary = await _play_blows(slot, DismemberGuard.Gore.NORMAL)
		var hits: Array = normal["damage"]
		assert_true(hits.size() > 0, "%s: blows landed" % NAMES[slot])
		for level: DismemberGuard.Gore in [DismemberGuard.Gore.HIGH, DismemberGuard.Gore.EXTREME]:
			var other: Dictionary = await _play_blows(slot, level)
			assert_eq(other, normal, "%s at level %d" % [NAMES[slot], level])


## One blow by hand on the torso, as ExactBody and the actor get it.
func _hand_blow(a: CombatActor, attacker: StringName) -> void:
	var at: Vector3 = a.global_position + Vector3(0.0, 1.2, 0.0)
	var eye: Vector3 = _p.camera.global_position
	a.exact_blow = BladePlane.point(eye, at - eye, at, ExactCuts.tuning().class_for(&"wpn_bow", Enums.TAG_PIERCE))
	var info: HitInfo = HitInfo.new()
	info.attacker_id = attacker
	info.damage = 12.0
	info.tags = Enums.TAG_PIERCE
	info.point = at
	info.direction = at - eye
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = Enums.BodyPart.TORSO
	result.damage_dealt = 12.0
	a.apply_hit(info, result)


func test_pieces_only_from_the_players_blows_on_adults_at_extreme() -> void:
	for level: DismemberGuard.Gore in LEVELS:
		DismemberGuard.gore_level = level
		await _yard(SWORD)
		var a: CombatActor = await _foe(&"en_villager", 1.2, [])
		_hand_blow(a, &"npc_someone")
		assert_eq(_thrown(), 0, "an enemy's blow, level %d" % level)
		var child: ActorDef = a.actor_def.duplicate() as ActorDef
		child.age_group = Enums.AgeGroup.CHILD
		var grown: ActorDef = a.actor_def
		a.actor_def = child
		var was: bool = Settings.children_can_be_harmed
		Settings.children_can_be_harmed = true              # off, the blow would not land at all
		_hand_blow(a, &"player")
		Settings.children_can_be_harmed = was
		assert_eq(_thrown(), 0, "a child, level %d" % level)
		a.actor_def = grown
		_hand_blow(a, &"player")
		if level == DismemberGuard.Gore.EXTREME:
			assert_true(_thrown() >= 5 and _thrown() <= 8, "a light blow throws 5 to 8: %d" % _thrown())
		else:
			assert_eq(_thrown(), 0, "no pieces at level %d" % level)


func test_pieces_are_capped_used_again_and_lie_still() -> void:
	DismemberGuard.gore_level = DismemberGuard.Gore.EXTREME
	await _yard(SWORD)
	var at: Vector3 = _p.global_position + Vector3(0.0, 1.2, -1.5)
	for i: int in range(8):
		FleshPieces.burst(at, Vector3.FORWARD, Vector2i(24, 24), true)
	var pieces: FleshPieces = FleshPieces.instance()
	assert_eq(pieces.thrown, 192)
	assert_eq(pieces.nodes(), FleshPieces.CAP)
	assert_eq(pieces.alive(), FleshPieces.CAP, "the oldest are used again")
	assert_eq(pieces.get_child_count(), FleshPieces.CAP, "none made beyond the pool")
	for i: int in range(420):
		pieces._physics_process(DT)
	assert_eq(pieces.flying(), 0, "all have landed or are gone")
	assert_true(pieces.alive() > FleshPieces.CAP * 3 / 4, "they stay: %d" % pieces.alive())
	for i: int in range(roundi((FleshPieces.LIE_S + FleshPieces.SHRINK_S + 1.0) / 0.1)):
		pieces._physics_process(0.1)
	assert_eq(pieces.alive(), 0, "and go in the end")
	DismemberGuard.reduced_gore = true
	FleshPieces.burst(at, Vector3.FORWARD, Vector2i(6, 6), false)
	assert_eq(pieces.thrown, 192, "none under reduced gore")


func test_the_pieces_cost() -> void:
	DismemberGuard.gore_level = DismemberGuard.Gore.EXTREME
	await _yard(SWORD)
	var at: Vector3 = _p.global_position + Vector3(0.0, 1.2, -1.5)
	FleshPieces.burst(at, Vector3.FORWARD, Vector2i(90, 90), true)
	var pieces: FleshPieces = FleshPieces.instance()
	for i: int in range(360):
		pieces._physics_process(DT)
	FleshPieces.burst(at, Vector3.FORWARD, Vector2i(24, 24), true)
	var ticks: int = 20
	var start: int = Time.get_ticks_usec()
	for i: int in range(ticks):
		pieces._physics_process(DT)
	var usec: float = float(Time.get_ticks_usec() - start) / float(ticks)
	print("[GORE] %d lying, %d flying: %.0f usec a tick" % [pieces.alive() - pieces.flying(), pieces.flying(), usec])
	assert_true(usec < 2000.0, "a tick of the pieces: %.0f usec" % usec)


## A killing heavy club blow to the head at Extreme, its cut not yet applied.
func _club_kill() -> CombatActor:
	DismemberGuard.gore_level = DismemberGuard.Gore.EXTREME
	await _yard(CLUB)
	var a: CombatActor = await _foe(&"en_villager", AT_M[CLUB], [Enums.BodyPart.HEAD])
	a.health = 1.0
	var had: int = a.hits_taken
	_p.stamina.value = 100.0
	var attack: Array[StringName] = [InputActions.ATTACK]
	_step(1, attack, attack)
	_step(34, attack)
	for i: int in range(150):
		if a.hits_taken > had:
			break
		_step(1)
		await _tree.physics_frame
	assert_true(a.is_dead(), "the blow kills")
	var e: ExactBody = _exact(a)
	assert_not_null(e)
	e._finish_crushes()
	assert_true(e.pending(), "the head is being cut off")
	return a


func _head_triangles(a: CombatActor) -> int:
	var src: MeshSlicer.Source = MeshSlicer.read((a.get_node("Dismemberment") as Dismemberment).body_mesh().mesh as ArrayMesh)
	var out: int = 0
	for t: int in range(src.tri_seg.size()):
		if src.tri_seg[t] == DismemberRules.HEAD and src.tri_cap[t] < 0:
			out += 1
	return out


func test_a_killing_club_blow_bursts_the_head_and_no_rule_sees_it() -> void:
	var a: CombatActor = await _club_kill()
	var e: ExactBody = _exact(a)
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	var before: int = _head_triangles(a)
	var thrown: int = _thrown()
	e.flush()
	assert_true(e.last_result.ok, "the neck is cut")
	assert_true(_head_triangles(a) < before / 2, "the head is gone: %d of %d" % [_head_triangles(a), before])
	assert_eq(d.severed_mask, 0, "nothing is marked severed")
	assert_eq(d.limbs_made, 0, "no head flies")
	assert_false(a.is_beheaded())
	assert_true(_thrown() >= thrown + 14, "it flies apart: %d" % (_thrown() - thrown))


## A measured fight must not depend on the machine (ExactCuts.steady_ticks): the head goes on its tick, not when the worker is done.
func test_with_steady_ticks_the_head_bursts_on_its_tick() -> void:
	ExactCuts.tuning().steady_ticks = 5
	var a: CombatActor = await _club_kill()
	var e: ExactBody = _exact(a)
	var job: ExactBody.Job = e._job
	WorkerThreadPool.wait_for_task_completion(job.task)      # long done: that must not show it sooner
	job.task = WorkerThreadPool.add_task(func() -> void: pass)
	for i: int in range(12):
		await _tree.physics_frame
		if e._job == null:
			break
		assert_true(job.ticks < 5, "not yet: %d" % job.ticks)
	assert_true(e._job == null, "it has burst")
	assert_eq(job.ticks, 5, "on the fifth tick")
	assert_eq(e._burst_rest.size(), 2, "the clots and the spray each wait for a tick of their own")
	for i: int in range(3):
		await _tree.physics_frame
	assert_true(e._burst_rest.is_empty(), "and have been thrown")


func test_a_head_that_cannot_be_cut_is_dented_as_before() -> void:
	var a: CombatActor = await _club_kill()
	var e: ExactBody = _exact(a)
	var job: ExactBody.Job = e._job
	WorkerThreadPool.wait_for_task_completion(job.task)
	e._job = null
	var wounds: int = e.wounds.count()
	var dents: int = e.dents
	e._fall_back(job)
	assert_eq(e.wounds.count(), wounds + 1, "the skull's wound")
	assert_eq(e.dents, dents + 1, "and its dent")
	assert_eq((a.get_node("Dismemberment") as Dismemberment).severed_mask, 0)


func test_no_head_bursts_below_extreme() -> void:
	DismemberGuard.gore_level = DismemberGuard.Gore.HIGH
	assert_false(GoreTuning.current().head_burst)


func test_spatter_on_the_struck_man_from_high_up_and_none_under_reduced_gore() -> void:
	for level: DismemberGuard.Gore in LEVELS:
		DismemberGuard.gore_level = level
		await _yard(SWORD)
		var a: CombatActor = await _foe(&"en_villager", 1.2, [])
		_hand_blow(a, &"player")
		var e: ExactBody = _exact(a)
		assert_not_null(e)
		for i: int in range(120):                       # (a fork's or a club's wound is shown later)
			if not e.pending() and e.wounds.count() > 0:
				break
			_step(1)
			await _tree.physics_frame
		assert_true(e.wounds.count() > 0, "a wound at level %d" % level)
		if level == DismemberGuard.Gore.NORMAL:
			assert_eq(e.wounds.blots(), 0, "none at Normal")
			assert_true(e.wounds.material().get_shader_parameter(&"ew_blot_count") == null)
			continue
		assert_true(e.wounds.blots() > 0, "spatter at level %d" % level)
		var shown: int = e.wounds.material().get_shader_parameter(&"ew_blot_count")
		assert_eq(shown, e.wounds.blots())
		for i: int in range(20):
			e.wounds.add_blot(Vector3(float(i), 0.0, 0.0), 0.2, Vector3.BACK, Vector3.DOWN, 0.2, 0.3)
		assert_eq(e.wounds.blots(), ExactWounds.MAX_BLOTS)
		DismemberGuard.reduced_gore = true
		ExactWounds.gore_changed()
		shown = e.wounds.material().get_shader_parameter(&"ew_blot_count")
		assert_eq(shown, 0, "reduced gore goes before the level")
		DismemberGuard.reduced_gore = false


func test_the_standing_wounded_drip_more_and_the_pieces_are_ready_with_the_level() -> void:
	assert_eq(GoreTuning.of(DismemberGuard.Gore.NORMAL).drips, 1.0)
	assert_true(GoreTuning.of(DismemberGuard.Gore.HIGH).drips > 1.0)
	assert_true(GoreTuning.of(DismemberGuard.Gore.EXTREME).drips > GoreTuning.of(DismemberGuard.Gore.HIGH).drips)
	await _yard(SWORD)
	assert_null(FleshPieces.instance(), "no pieces node at Normal")
	DismemberGuard.gore_level = DismemberGuard.Gore.EXTREME
	BloodFx.instance()._process(DT)                    # the level changed in play: no blow yet
	assert_not_null(FleshPieces.instance())
	assert_eq(FleshPieces.instance().nodes(), FleshPieces.CAP)
	assert_eq(FleshPieces.instance().thrown, 0)
