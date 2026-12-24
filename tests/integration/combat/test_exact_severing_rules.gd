extends TestCase
## Exact cuts, the rules of severing on every human body and variant, through ExactBody: nothing comes off a living enemy
## outside Ire, a torso is never parted outside Ire or without a kill, and the axe cuts as the sword does. The axe through
## the player's own swing.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const AXE_SLOT: int = 3
const WEAPONS: Array[StringName] = [&"wpn_sword", &"wpn_handaxe"]
const PARTS: Array[Enums.BodyPart] = [Enums.BodyPart.TORSO, Enums.BodyPart.HEAD, Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R,
		Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R]
const SEGMENT_OF: Array[int] = [0, 1, 3, 6, 9, 11]

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree
var _was_enabled: bool = false
var _was_wait: int = 0

const CLUB: StringName = &"wpn_club"


func before_each() -> void:
	_was_enabled = ExactCuts.enabled
	_was_wait = ExactCuts.tuning().wait_ticks_max
	ExactCuts.tuning().wait_ticks_max = 100000
	ExactCuts.enabled = true


func after_each() -> void:
	ExactCuts.enabled = _was_enabled
	ExactCuts.tuning().wait_ticks_max = _was_wait
	ExactCuts.tuning().chop_parts_torso = true
	ExactCuts.tuning().behead_revived_outside_ire = true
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
	_p.set_look(0.0, -0.12)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(AXE_SLOT)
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


## [actor id, variant] for every body of every listed enemy.
func _every_body() -> Array[Array]:
	var out: Array[Array] = []
	for id: StringName in ExactCuts.tuning().actor_ids:
		var actor: CombatActor = Content.actor(id).scene.instantiate() as CombatActor
		var arch: ArchetypeDef = Content.get_def(actor.archetype_id) as ArchetypeDef
		var count: int = 0
		for path: String in arch.model_candidates:
			count += 1 if ResourceLoader.exists(path) else 0
		count = count if count > 0 else arch.models.size()
		if id == YardFights.VILLAGER:
			count = YardFights.VILLAGER_BODIES.size()
		actor.free()
		for v: int in range(maxi(count, 1)):
			out.append([id, v])
	return out


## One hand-made blow at the middle of `segment` with `weapon`; true when it booked an exact cut.
func _blow(a: CombatActor, weapon: StringName, part: int, ire: bool, killed: bool) -> bool:
	var e: ExactBody = ExactBody.of(a)
	var made: Array = _made(a, weapon, part, ire, killed)
	var blow: BladePlane.Blow = made[0]
	var info: HitInfo = made[1]
	var result: HitResult = made[2]
	e.on_hit(blow, info, result)
	var booked: bool = e.booked_cut
	e.flush()
	return booked


## [BladePlane.Blow, HitInfo, HitResult] of one hand-made blow.
func _made(a: CombatActor, weapon: StringName, part: int, ire: bool, killed: bool) -> Array:
	var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, maxi(SEGMENT_OF[part], 0))
	var at: Vector3 = a.skeleton.global_transform * line[0].lerp(line[1], 0.5)
	var axis: Vector3 = (a.skeleton.global_transform.basis * (line[1] - line[0])).normalized()
	var blow: BladePlane.Blow = BladePlane.Blow.new()
	var def: WeaponDef = Content.weapon(weapon)
	blow.wound = ExactCuts.tuning().class_for(weapon, def.tags)
	blow.may_sever = true
	blow.may_part = not ExactCuts.tuning().chop_weapon_ids.has(weapon) or ExactCuts.tuning().chop_parts_torso
	blow.plane = Plane((axis + Vector3(0.0, 0.25, 0.2)).normalized(), at)
	blow.eye = at + a.forward() * 1.2 + Vector3(0.0, 0.3, 0.0)
	blow.along = axis.cross((at - blow.eye).normalized()).normalized()
	blow.contact = at
	blow.drawn = [PackedVector3Array([at - blow.along * 0.3, at + blow.along * 0.3])]
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.kind = Enums.MoveKind.HEAVY
	info.damage = 42.0
	info.tags = def.tags
	info.is_ire = ire
	info.direction = -a.forward()
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = PARTS[part]
	result.killed = killed
	result.wants_sever = ire                       # CombatRules asks for a sever only in Ire
	result.damage_dealt = 40.0
	return [blow, info, result]


func test_the_rules_of_severing_on_every_body() -> void:
	await _setup()
	var bodies: Array[Array] = _every_body()
	assert_true(bodies.size() >= 22, "%d actor bodies" % bodies.size())
	var booked_ire: Dictionary[String, int] = {}
	for n: int in range(bodies.size()):
		var id: StringName = bodies[n][0]
		var variant: int = bodies[n][1]
		var label: String = "%s/%d" % [id, variant]
		var a: CombatActor = YardFights.spawn_one(_arena, id, _p.global_position + Vector3(0.0, 0.0, -2.0), _p.global_position, variant)
		await _tree.physics_frame
		a.set_physics_process(false)
		var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
		# outside Ire: nothing from a living enemy, and the torso not even from a killing blow
		for weapon: StringName in WEAPONS:
			for part: int in range(PARTS.size()):
				assert_false(_blow(a, weapon, part, false, false), "%s %s: living, no Ire, part %d" % [label, weapon, part])
			assert_false(_blow(a, weapon, 0, false, true), "%s %s: torso, a kill outside Ire" % [label, weapon])
			assert_false(_blow(a, weapon, 0, true, false), "%s %s: torso, Ire without a kill" % [label, weapon])
		assert_eq(d.severed_mask, 0, "%s: whole" % label)
		# the chosen weapon of this body: a limb and the neck in Ire on the living, then the torso in Ire on a kill
		var weapon_in: StringName = WEAPONS[n % 2]
		for part: int in [2 + n % 4]:
			assert_true(_blow(a, weapon_in, part, true, false), "%s %s: a limb comes off in Ire" % [label, weapon_in])
		assert_false(_blow(a, weapon_in, 1, true, false), "%s %s: the head only with the kill" % [label, weapon_in])
		a.revives_used = 99                          # one that can get up again parts only when it really dies
		assert_true(_blow(a, weapon_in, 0, true, true), "%s %s: the torso parts in Ire" % [label, weapon_in])
		booked_ire[weapon_in] = booked_ire.get(weapon_in, 0) + 1
		a.free()
		DismemberGuard.clear()
	print("[SEVER] rules on %d actor bodies, parted by weapon %s" % [bodies.size(), booked_ire])


func test_the_axe_parts_no_torso_when_told_not_to() -> void:
	await _setup()
	ExactCuts.tuning().chop_parts_torso = false
	var a: CombatActor = YardFights.spawn_one(_arena, &"en_brigand", _p.global_position + Vector3(0.0, 0.0, -2.0), _p.global_position, 0)
	await _tree.physics_frame
	a.set_physics_process(false)
	assert_false(_blow(a, &"wpn_handaxe", 0, true, true), "the axe does not")
	assert_true(_blow(a, &"wpn_sword", 0, true, true), "the sword still does")


func _brigand(health: float, parts: Array[Enums.BodyPart]) -> CombatActor:
	var a: CombatActor = EnemySpawner.spawn(_arena, &"en_brigand", _p.global_position + Vector3(0.0, 0.0, -0.95), true,
			_p.global_position, 0)
	await _tree.physics_frame
	await _tree.physics_frame
	a.set_physics_process(false)
	a.health = health
	for z: HitZone in a.zones:
		if not parts.has(z.part):
			z.collision_layer = 0
	await _tree.physics_frame
	return a


func _swing(a: CombatActor, heavy: bool) -> bool:
	var had: int = a.hits_taken
	for i: int in range(6):
		_p.stamina.value = 100.0
		_p.stamina.winded_left = 0.0
		var attack: Array[StringName] = [InputActions.ATTACK]
		_step(1, attack, attack)
		if heavy:
			_step(34, attack)
		_step(60)
		if a.hits_taken > had:
			for k: int in range(8):
				await _tree.physics_frame
			var e: ExactBody = a.get_node_or_null(ExactBody.NAME) as ExactBody
			if e != null:
				e.flush()
			return true
		await _tree.physics_frame
	return false


func _cede() -> void:
	_p.wounds._set_points(5)
	_p.wounds.note_combat()
	_step(2)
	var held: Array[StringName] = [InputActions.CEDE]
	_step(30, held)
	_step(1)


func test_the_axes_heavy_kill_takes_a_limb_outside_ire() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1.0, [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R])
	assert_true(await _swing(a, true), "hit")
	assert_true(a.is_dead())
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	var e: ExactBody = a.get_node_or_null(ExactBody.NAME) as ExactBody
	assert_true(d.severed_mask != 0 and d.exact_mask == d.severed_mask, "cut exactly (mask %x exact %x)" % [d.severed_mask, d.exact_mask])
	assert_true(e != null and e.last_piece is SeveredLimb and d.limbs_made <= 1, "one piece")
	print("[SEVER] axe swing: mask %x" % d.severed_mask)


func test_the_axe_on_a_living_brigand_only_gashes() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R])
	assert_true(await _swing(a, true), "hit")
	assert_eq((a.get_node("Dismemberment") as Dismemberment).severed_mask, 0)
	assert_eq((a.get_node(ExactBody.NAME) as ExactBody).wounds.count(), 1)


func test_the_axes_kill_in_ire_parts_the_trunk() -> void:
	await _setup()
	var a: CombatActor = await _brigand(1.0, [Enums.BodyPart.TORSO])
	_cede()
	assert_true(Soul.is_in_ire(), "Ire")
	assert_true(await _swing(a, true), "hit")
	assert_true(a.is_dead())
	var e: ExactBody = a.get_node(ExactBody.NAME) as ExactBody
	assert_true(e.last_piece != null and e.last_piece.has_meta(&"ragdoll"), "the upper half")


## A thrust is never an exact cut: in Ire the joint rules still take what they took before the trial.
func test_in_ire_a_blow_the_blade_cannot_cut_exactly_still_severs() -> void:
	await _setup()
	var thrust: float = ExactCuts.tuning().stab_dot
	ExactCuts.tuning().stab_dot = -1.0             # every motion counts as along the blade
	var a: CombatActor = await _brigand(1000.0, [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R])
	_cede()
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	for i: int in range(5):
		if d.severed_mask == 0:
			await _swing(a, true)
	ExactCuts.tuning().stab_dot = thrust
	assert_true(d.severed_mask != 0 and d.exact_mask == 0, "cut at the joint (mask %x exact %x)" % [d.severed_mask, d.exact_mask])


## The same blow by the game's own path: CombatActor.apply_hit, which books the cut and only then kills.
func _strike(a: CombatActor, part: int, ire: bool, killed: bool, weapon: StringName = &"wpn_sword") -> void:
	var made: Array = _made(a, weapon, part, ire, killed)
	var blow: BladePlane.Blow = made[0]
	blow.may_sever = weapon != CLUB
	a.exact_blow = blow
	var info: HitInfo = made[1]
	var result: HitResult = made[2]
	info.damage = 60.0
	info.point = blow.contact
	a.apply_hit(info, result)
	var e: ExactBody = a.get_node_or_null(ExactBody.NAME) as ExactBody
	assert_not_null(e, "the blow went the exact way")
	e.flush()


func _revived(id: StringName = &"en_revived") -> CombatActor:
	var a: CombatActor = YardFights.spawn_one(_arena, id, _p.global_position + Vector3(0.0, 0.0, -2.0),
			_p.global_position, 0)
	await _tree.physics_frame
	a.set_physics_process(false)
	if a.is_rising():
		a._finish_rise()
	return a


func _rise_again(a: CombatActor) -> void:
	a._get_up_again()
	a._finish_rise()
	await _tree.physics_frame


func test_a_revived_that_only_goes_down_keeps_its_arm() -> void:
	await _setup()
	var a: CombatActor = await _revived()
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	_strike(a, 3, false, true)
	assert_true(a.body == CombatActor.Body.DOWNED, "down, not dead")
	assert_eq(d.severed_mask, 0, "with both arms")
	await _rise_again(a)
	assert_eq(d.severed_mask, 0, "and gets up with both")


func test_a_revived_beheaded_outside_ire_stays_dead() -> void:
	await _setup()
	var a: CombatActor = await _revived()
	_strike(a, 1, false, true)
	assert_true(a.is_beheaded(), "the head is off")
	assert_true(a.is_dead(), "and that is the end of it")


func test_what_cannot_die_keeps_its_head() -> void:
	await _setup()
	var a: CombatActor = await _revived()
	var arch: ArchetypeDef = a.archetype.duplicate() as ArchetypeDef
	arch.immortal = true
	a.archetype = arch
	for ire: bool in [false, true]:
		assert_false(_blow(a, &"wpn_handaxe", 1, ire, true), "no cut, ire %s" % ire)
	assert_false(a.is_beheaded(), "the head stays on")


## Owner's rule P3-61: a strong killing blow to the head ends a Revived whether or not the head comes off.
func test_with_beheading_off_a_revived_keeps_its_head_and_stays_dead() -> void:
	await _setup()
	ExactCuts.tuning().behead_revived_outside_ire = false
	var a: CombatActor = await _revived()
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	_strike(a, 1, false, true)
	assert_false(a.is_beheaded(), "the head stays on")
	assert_eq(d.severed_mask, 0, "whole")
	assert_true(a.is_dead() and a.ended_by_head_blow, "and that is the end of it")
	assert_true((a.get_node(ExactBody.NAME) as ExactBody).wounds.count() > 0, "marked")


## The club: the head stays on, the Revived stays dead.
func test_a_strong_club_blow_to_the_head_ends_a_revived_and_leaves_the_head_on() -> void:
	await _setup()
	var a: CombatActor = await _revived()
	_strike(a, 1, false, true, CLUB)
	assert_false(a.is_beheaded(), "no edge: the head stays on")
	assert_true(a.is_dead() and a.ended_by_head_blow, "and it stays dead")


func test_a_blow_on_a_lying_revived_only_wounds() -> void:
	await _setup()
	var a: CombatActor = await _revived()
	_strike(a, 3, false, true)
	var wounds: int = (a.get_node(ExactBody.NAME) as ExactBody).wounds.count()
	# it has no health left, so the rules never call a blow on it a kill
	_strike(a, 1, false, false)
	assert_true(a.body == CombatActor.Body.DOWNED, "still lying")
	assert_eq((a.get_node("Dismemberment") as Dismemberment).severed_mask, 0, "whole")
	assert_true((a.get_node(ExactBody.NAME) as ExactBody).wounds.count() > wounds, "marked")


## The elite: the plain Revived has no limp body (ArchetypeDef.ragdoll false), so its trunk is only ever gashed.
func test_a_revived_downed_in_ire_is_parted_only_by_a_real_kill() -> void:
	await _setup()
	var a: CombatActor = await _revived(&"en_elite_revived")
	_strike(a, 0, true, true)
	var e: ExactBody = a.get_node(ExactBody.NAME) as ExactBody
	assert_true(a.body == CombatActor.Body.DOWNED, "down")
	assert_null(e.last_piece, "in one piece")
	await _rise_again(a)
	_strike(a, 0, true, true)
	assert_true(a.is_dead(), "dead")
	assert_not_null(e.last_piece, "parted")


## P3-49: a hand that leaves alone is a lost arm; the torch and the weapon leave with it; the arm above it later is the same one.
func test_a_hand_cut_off_alone_counts_as_a_lost_arm() -> void:
	await _setup()
	var a: CombatActor = YardFights.spawn_one(_arena, &"en_brigand", _p.global_position + Vector3(0.0, 0.0, -2.0),
			_p.global_position, 0)
	await _tree.physics_frame
	a.set_physics_process(false)
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.tags = Content.weapon(&"wpn_sword").tags
	info.is_ire = true
	var cutting: Array[int] = [0]
	d.cutting.connect(func() -> void: cutting[0] += 1)
	var torch: bool = a.torch_light != null
	assert_true(torch and a.weapon_node != null, "a torch in one hand, a weapon in the other")
	assert_true(d.mark_exact(DismemberRules.HAND_L, info, false) != 0, "the left hand")
	assert_eq(a.arms_lost, 1, "counted")
	assert_eq(cutting[0], 1, "the pose is written before it is read")
	assert_null(a.torch_light, "the torch fell")
	assert_not_null(a.weapon_node, "the weapon is in the other hand")
	assert_true(d.mark_exact(DismemberRules.ARM_LO_L, info, false) != 0, "then the forearm above it")
	assert_eq(a.arms_lost, 1, "one arm")
	assert_true(d.mark_exact(DismemberRules.HAND_R, info, false) != 0, "the right hand")
	assert_eq(a.arms_lost, 2, "both")
	assert_null(a.weapon_node, "disarmed")
