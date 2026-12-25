extends TestCase
## Exact cuts, blood that goes on moving: a deep wound and a stump keep running, a standing enemy drips from the lowest of
## it, a pool grows under the fallen and creeps downhill, and reduced gore has none of it.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree
var _was_enabled: bool = false
var _was_reduced: bool = false
var _was_wait: int = 0


func before_each() -> void:
	_was_enabled = ExactCuts.enabled
	_was_reduced = DismemberGuard.reduced_gore
	_was_wait = ExactCuts.tuning().wait_ticks_max
	ExactCuts.tuning().wait_ticks_max = 100000
	ExactCuts.enabled = true
	DismemberGuard.reduced_gore = false


func after_each() -> void:
	ExactCuts.enabled = _was_enabled
	DismemberGuard.reduced_gore = _was_reduced
	ExactCuts.tuning().wait_ticks_max = _was_wait
	if _root != null:
		DismemberGuard.clear()
		_root.free()
		_root = null
	var holder: Node = _tree.current_scene if _tree.current_scene != null else _tree.root
	for name_: String in [ExactPile.NAME, "BloodFx"]:
		var had: Node = holder.get_node_or_null(name_)
		if had != null:
			had.free()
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
	BloodFx.ensure(_arena)
	await _tree.physics_frame


## A brigand hit by six real blows through ExactBody (ExactCutProbe), standing still.
func _wounded() -> CombatActor:
	var a: CombatActor = EnemySpawner.spawn(_arena, &"en_brigand", _p.global_position + Vector3(0.0, 0.0, -2.0), true,
			_p.global_position, 0)
	await _tree.physics_frame
	await _tree.physics_frame
	a.set_physics_process(false)
	return a


func _deep(e: ExactBody) -> void:
	var w: ExactWound = e.wounds.wounds()[0]
	w.depth = 1.0


func _run_length(e: ExactWounds) -> float:
	var longest: float = 0.0
	for run: Vector4 in e._u_run:
		longest = maxf(longest, run.w)
	return longest


func test_a_deep_wound_keeps_running_and_a_scratch_does_not() -> void:
	await _setup()
	var a: CombatActor = await _wounded()
	assert_true(ExactCutProbe.six(a) > 0)
	var e: ExactBody = ExactBody.of(a)
	var w: ExactWound = e.wounds.wounds()[0]
	for depth: float in [0.4, 1.0]:
		w.depth = depth
		w.age_s = 8.0
		e.wounds._push()
		var early: float = e.wounds._trickle(w)
		w.age_s = 45.0
		var late: float = e.wounds._trickle(w)
		if depth < ExactCuts.tuning().trickle_from_depth:
			assert_eq(late, 0.0, "a shallow wound stops")
		else:
			assert_true(late > early + 0.05, "a deep one goes on: %.3f then %.3f" % [early, late])
	assert_true(_run_length(e.wounds) > 0.0)


func test_a_standing_enemy_drips_and_a_stump_seeps() -> void:
	await _setup()
	var a: CombatActor = await _wounded()
	var e: ExactBody = ExactBody.of(a)
	ExactCutProbe.sever_right_arm(a, e, _p.camera.global_position)
	e.flush()
	var seeps: int = 0
	for w: ExactWound in e.wounds.wounds():
		seeps += 1 if w.kind == ExactWound.Kind.SEEP else 0
	assert_eq(seeps, 1, "the stump runs")
	assert_not_null(e.piece_wounds)
	for i: int in range(200):
		await _tree.physics_frame
	var fx: BloodFx = BloodFx.instance()
	print("[BLOOD] test: %d drips, %d drops in BloodFx, lowest %s" % [e.drips, fx.drops_fallen, e.wounds.lowest_blood(0.6)])
	assert_true(e.drips >= 3 and fx.drops_fallen == e.drips, "drops: %d" % e.drips)
	var chest: float = a.global_position.y + 1.4
	assert_true(e.wounds.lowest_blood(0.6).y < chest, "from below the stump")


func test_a_pool_grows_under_the_fallen() -> void:
	await _setup()
	var a: CombatActor = await _wounded()
	a.set_physics_process(true)
	assert_true(ExactCutProbe.six(a) > 0)
	var e: ExactBody = ExactBody.of(a)
	var info: HitInfo = HitInfo.new()
	info.direction = Vector3(0.0, 0.0, -1.0)
	a.die(info)
	var fx: BloodFx = BloodFx.instance()
	for i: int in range(60):
		await _tree.physics_frame
	assert_false(e.pools_fed, "not before it has landed")
	for i: int in range(100):
		await _tree.physics_frame
	assert_true(e.pools_fed)
	var biggest: int = 0
	for k: int in range(fx.pool_filled()):
		if fx.decal_extent(k).x > fx.decal_extent(biggest).x:
			biggest = k
	var fed: int = fx.pool_filled() - 1
	var early: float = fx.decal_extent(fed).x
	fx._advance_pools(30.0)
	var late: float = fx.decal_extent(fed).x
	print("[BLOOD] test: pool under the body %.2f m then %.2f m" % [early, late])
	assert_true(late > early * 1.5 and late >= 0.6, "it grows: %.2f then %.2f" % [early, late])


func test_on_a_slope_the_pool_creeps_downhill() -> void:
	await _setup()
	var ramp: StaticBody3D = StaticBody3D.new()
	ramp.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(4.0, 0.2, 4.0)
	shape.shape = box
	ramp.add_child(shape)
	_arena.add_child(ramp)
	ramp.global_position = Vector3(20.0, 2.0, 0.0)
	ramp.rotation.x = 0.3
	await _tree.physics_frame
	await _tree.physics_frame
	var fx: BloodFx = BloodFx.instance()
	var at: Vector3 = ramp.global_position + Vector3(0.0, 0.5, 0.0)
	BloodFx.feed_pool(at, 0.5, 10.0)
	var i: int = fx.pool_filled() - 1
	var info: Dictionary = fx.decal_info(i)
	var start: Vector3 = info["pos"]
	fx._advance_pools(20.0)
	var size: Vector2 = fx.decal_extent(i)
	info = fx.decal_info(i)
	var end: Vector3 = info["pos"]
	var moved: Vector3 = end - start
	print("[BLOOD] test: on a slope %.2f x %.2f m, centre moved %s" % [size.x, size.y, moved])
	assert_true(size.x > size.y * 1.3, "longer downhill")
	assert_true(moved.y < -0.02, "its centre goes down: %s" % moved)


func test_reduced_gore_has_none_of_it() -> void:
	await _setup()
	DismemberGuard.reduced_gore = true
	var a: CombatActor = await _wounded()
	var e: ExactBody = ExactBody.of(a)
	ExactCutProbe.sever_right_arm(a, e, _p.camera.global_position)
	e.flush()
	assert_true(ExactCutProbe.six(a) > 0)
	for w: ExactWound in e.wounds.wounds():
		assert_true(w.kind != ExactWound.Kind.SEEP, "no stump runs")
	_deep(e)
	var fx: BloodFx = BloodFx.instance()
	for i: int in range(120):
		await _tree.physics_frame
	assert_eq(_run_length(e.wounds), 0.0, "no runs")
	assert_eq(e.drips, 0, "no drops")
	assert_eq(fx.drops_fallen, 0)
	a.set_physics_process(true)
	var info: HitInfo = HitInfo.new()
	a.die(info)
	for i: int in range(200):
		await _tree.physics_frame
	var decals: int = fx.pool_filled()
	BloodFx.feed_pool(a.global_position, 0.6, 5.0)
	BloodFx.drip(a.global_position + Vector3.UP)
	assert_eq(fx.pool_filled(), decals, "no pool is fed")
	var flat: bool = ExactWounds.cap_material(0).get_shader_parameter(&"reduced_gore")
	assert_true(flat, "flat cut faces")


func test_reduced_gore_switched_in_play_stops_fed_pools_and_sprays_at_once() -> void:
	await _setup()
	var fx: BloodFx = BloodFx.instance()
	BloodFx.feed_pool(_p.global_position + Vector3(0.0, 0.3, -2.0), 0.6, 10.0)
	var i: int = fx.pool_filled() - 1
	BloodFx.spray(_p, Vector3.UP, Vector3.FORWARD, 10.0)
	for k: int in range(10):
		await _tree.physics_frame
	await _tree.process_frame
	DismemberGuard.reduced_gore = true
	await _tree.process_frame
	await _tree.process_frame
	var size: float = fx.decal_extent(i).x
	fx._advance_pools(10.0)
	assert_eq(fx.decal_extent(i).x, size, "the pool stops where it is")
	assert_eq(fx._sprays.size(), 0, "no spray goes on")


## A plain fix of BloodFx: a pool still spreading in a ring slot lets go of it when the slot is used again.
func test_a_reused_decal_slot_is_not_moved_by_an_old_pool() -> void:
	await _setup()
	var fx: BloodFx = BloodFx.instance()
	fx.place_pool(_p.global_position + Vector3(0.0, 0.3, -2.0), 0.5)
	assert_eq(fx._growing.size(), 1, "a pool is spreading")
	var i: int = fx._growing[0]["i"]
	fx._head = i                                      # as after a full turn of the ring
	var at: Vector3 = _p.global_position + Vector3(1.0, 0.0, -2.0)
	assert_eq(fx.place_decal(at, Vector3.UP, 0.1), i)
	fx._advance_pools(1.0)
	assert_true(fx._extent[i].is_equal_approx(Vector2(0.1, 0.1)), "its own size: %s" % fx._extent[i])
	assert_true(fx._pos[i].is_equal_approx(at), "its own place")
	assert_eq(fx._growing.size(), 0)


func test_reduced_gore_switched_in_play_reaches_cuts_and_wounds_already_there() -> void:
	await _setup()
	var a: CombatActor = await _wounded()
	assert_true(ExactCutProbe.six(a) > 0)
	var e: ExactBody = ExactBody.of(a)
	var cap: ShaderMaterial = ExactWounds.cap_material(0)
	for on: bool in [true, false]:
		DismemberGuard.reduced_gore = on                # no tick in between
		var faces: bool = cap.get_shader_parameter(&"reduced_gore")
		assert_eq(faces, on, "cut faces")
		var skin: bool = e.wounds.material().get_shader_parameter(&"ew_reduced")
		assert_eq(skin, on, "wounds")
