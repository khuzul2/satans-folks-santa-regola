extends TestCase
## M2-R: gore in the real game. The villager and watchman scenes carry a Dismemberment node; it binds to the body that is
## worn after the yard swapped it; a sword blow in Ire at an arm severs it through the real swing, the actor disarms; an
## execution decapitates a staggered watchman.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const SWORD_SLOT: int = 4

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree


func _setup() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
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


func after_each() -> void:
	if _root != null:
		DismemberGuard.clear()
		_root.queue_free()
		_root = null
	# a test here cedes to Ire: the surge lives in the Soul autoload and would greet the next test's red edge
	Game.new_game(1)
	Soul.update_effects()


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		Clock.advance(DT)
		Soul.update_effects()
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(DT)


func _hold(action: StringName, frames: int = 30) -> void:
	var held: Array[StringName] = [action]
	_step(frames, PlayerCommand.make(Vector2.ZERO, held, [] as Array[StringName]))
	_step(1)


func _press(action: StringName) -> void:
	var held: Array[StringName] = [action]
	_step(1, PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], held))
	_step(1)


func _cede() -> void:
	_p.wounds._set_points(5)
	_p.wounds.note_combat()
	_step(2)
	_hold(InputActions.CEDE)


func _cutter(a: CombatActor) -> Dismemberment:
	return a.get_node_or_null("Dismemberment") as Dismemberment


func _limbs() -> int:
	var n: int = 0
	for c: Node in _arena.get_children():
		if c is SeveredLimb:
			n += 1
	return n


func test_every_yard_body_binds_its_dismemberment_to_the_worn_mesh() -> void:
	await _setup()
	for v: int in range(YardFights.VILLAGER_BODIES.size()):
		var a: CombatActor = YardFights.spawn_one(_arena, YardFights.VILLAGER, _p.global_position + Vector3(float(v) * 3.0, 0.0, -9.0),
				_p.global_position, v)
		await _tree.physics_frame
		var d: Dismemberment = _cutter(a)
		assert_not_null(d, "villager body %d has a Dismemberment" % v)
		assert_true(d.is_bound(), "body %d bound" % v)
		assert_true(a.skeleton != null and d.get_parent() == a)
		var mi: MeshInstance3D = a.skeleton.get_child(0) as MeshInstance3D
		assert_true(mi != null and mi.is_inside_tree(), "worn mesh alive")
		assert_true(d.segment_map().present_mask != 0, "segments present on body %d" % v)
	var w: CombatActor = YardFights.spawn_one(_arena, YardFights.WATCHMAN, _p.global_position + Vector3(0.0, 0.0, -12.0), _p.global_position)
	await _tree.physics_frame
	assert_true(_cutter(w).is_bound(), "watchman bound")
	var wolf: CombatActor = YardFights.spawn_one(_arena, &"en_wolf", _p.global_position + Vector3(5.0, 0.0, -12.0), _p.global_position)
	assert_null(_cutter(wolf), "wolves carry none")


func _only_arms(a: CombatActor) -> void:
	for z: HitZone in a.zones:
		if z.part != Enums.BodyPart.ARM_L and z.part != Enums.BodyPart.ARM_R:
			z.collision_layer = 0


## Both ways of taking an arm off: at the joint (the switch off) and along the drawn blade (exact cuts).
func test_sword_in_ire_severs_a_villager_arm_through_the_real_swing() -> void:
	var was: bool = ExactCuts.enabled
	var was_wait: int = ExactCuts.tuning().wait_ticks_max
	ExactCuts.tuning().wait_ticks_max = 100000           # a slow runner must not fall back to the joint cut
	for exact: bool in [false, true]:
		ExactCuts.enabled = exact
		await _arm_comes_off(exact)
		after_each()
	ExactCuts.enabled = was
	ExactCuts.tuning().wait_ticks_max = was_wait


func _arm_comes_off(exact: bool) -> void:
	await _setup()
	for v: int in [0, 4]:
		var a: CombatActor = YardFights.spawn_one(_arena, YardFights.VILLAGER, _p.global_position + Vector3(0.0, 0.0, -1.0),
				_p.global_position, v)
		await _tree.physics_frame
		await _tree.physics_frame
		a.set_physics_process(false)
		a.health = 100000.0
		_only_arms(a)
		_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
		a.global_position = _p.global_position + Vector3(0.0, 0.0, -1.0)
		await _tree.physics_frame
		if not Soul.is_in_ire():
			_cede()
		assert_true(Soul.is_in_ire(), "Ire")
		var d: Dismemberment = _cutter(a)
		var swings: int = 0
		while d.severed_mask == 0 and swings < 8:
			_p.stamina.value = 100.0
			_p.stamina.winded_left = 0.0
			_step(1, PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
			_step(45)
			swings += 1
			if not Soul.is_in_ire():
				_cede()
		assert_true(d.severed_mask != 0, "an arm came off after %d swings (body %d, exact %s)" % [swings, v, exact])
		var body: ExactBody = a.get_node_or_null(ExactBody.NAME) as ExactBody
		if body != null:
			body.flush()                                 # the exact piece is made on a worker
		assert_true(_limbs() >= 1, "a SeveredLimb lies in the yard (exact %s)" % exact)
		assert_true(a.disarmed or a.arms_lost > 0, "the actor lost the arm: arms_lost %d disarmed %s" % [a.arms_lost, str(a.disarmed)])
		if exact:
			assert_eq(d.exact_mask, d.severed_mask, "cut along the blade, nothing hidden at a joint")
		else:
			assert_true(body == null and d.exact_mask == 0 and d.physical_mask() == d.severed_mask, "cut at the joint")
		print("[GORE] exact %s body %d mask %x swings %d disarmed %s" % [exact, v, d.severed_mask, swings, str(a.disarmed)])
		a.queue_free()
		DismemberGuard.clear()
		_step(5)


func test_execution_decapitates_a_staggered_watchman() -> void:
	await _setup()
	var w: CombatActor = YardFights.spawn_one(_arena, YardFights.WATCHMAN, _p.global_position + Vector3(0.0, 0.0, -1.9), _p.global_position)
	await _tree.physics_frame
	await _tree.physics_frame
	w.set_physics_process(false)
	w.apply_stagger(30.0)
	_cede()
	_step(3)
	assert_eq(_p.execution.candidate, w, "the staggered watchman is the candidate")
	_press(PlayerExecution.ACTION)
	_step(90)
	var d: Dismemberment = _cutter(w)
	assert_true((d.severed_mask & (1 << DismemberRules.HEAD)) != 0, "head severed (mask %x)" % d.severed_mask)
	assert_true(w.is_dead(), "dead")
	assert_true(_limbs() >= 1, "a head lies in the yard")
