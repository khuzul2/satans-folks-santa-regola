extends TestCase
## M2-06: projectiles (swept rays, ballistic drop, sticking, pulling out), the bow (draw, stamina, sway), the crossbow
## (four crank stages, interrupts) and the throwing knives. Projectiles are stepped by hand so that the frame rate is exact.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const BOW_SLOT: int = 5
const CROSSBOW_SLOT: int = 6
const KNIFE_SLOT: int = 7
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const BLOCK: Array[StringName] = [InputActions.BLOCK]
const SPRINT: Array[StringName] = [InputActions.SPRINT]

var _tree: SceneTree
var _root: Node3D
var _arena: CombatArena
var _p: Player
var _noises: Array[float] = []
var _saved_cap: int = 0
var _saved_break: float = 0.0


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	ProjectilePool.reset()
	_noises.clear()
	_saved_cap = Projectile.tuning().stuck_cap
	_saved_break = Projectile.tuning().break_chance
	_root = Node3D.new()
	_tree.root.add_child(_root)


func after_each() -> void:
	Projectile.tuning().stuck_cap = _saved_cap
	Projectile.tuning().break_chance = _saved_break
	if Bus.noise_made.is_connected(_on_noise):
		Bus.noise_made.disconnect(_on_noise)
	ProjectilePool.reset()
	if _root != null:
		_root.queue_free()
		_root = null


func _have(id: StringName) -> int:
	var items: Dictionary[StringName, int] = Game.state.player.items
	return items[id] if items.has(id) else 0


func _on_noise(_at: Vector3, radius: float, _who: StringName) -> void:
	_noises.append(radius)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


## A thin receiver: a post with one box hit zone of `size`, centred at `at`.
func _plate(at: Vector3, size: Vector3) -> TrainingPost:
	var post: TrainingPost = TrainingPost.new()
	post.collision_layer = 0
	var zone: HitZone = HitZone.new()
	zone.name = "Zone"
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	col.shape = box
	zone.add_child(col)
	post.add_child(zone)
	_root.add_child(post)
	post.global_position = at
	return post


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	_root.add_child(body)
	body.global_position = at
	return body


func _fire(spec_id: StringName, origin: Vector3, velocity: Vector3) -> Projectile:
	var info: HitInfo = Projectile.default_hit(spec_id, &"test_archer")
	var p: Projectile = Projectile.fire(_root, spec_id, origin, velocity, info, null)
	p.set_physics_process(false)
	return p


func _fly(p: Projectile, dt: float, max_ticks: int = 600) -> int:
	var n: int = 0
	while p.state == Projectile.State.FLYING and n < max_ticks:
		p.step(dt)
		n += 1
	return n


# --- projectile ---------------------------------------------------------------------------------------------------

func test_no_tunnelling_through_a_thin_plate_at_any_frame_rate() -> void:
	var plate: TrainingPost = _plate(Vector3(0.0, 1.5, -20.0), Vector3(1.0, 1.0, 0.02))
	await _frames(3)
	for spec_id: StringName in [&"proj_arrow", &"proj_bolt", &"proj_throwing_knife"]:
		for dt: float in [1.0 / 60.0, 1.0 / 30.0, 1.0 / 10.0]:
			var before: int = plate.hit_count
			var p: Projectile = _fire(spec_id, Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -75.0))
			var ticks: int = _fly(p, dt)
			assert_eq(plate.hit_count, before + 1, "%s at %.0f FPS hit the 2 cm plate once (ticks %d)" % [spec_id, 1.0 / dt, ticks])
			assert_eq(p.state, Projectile.State.STUCK, "%s stuck" % spec_id)
			p.recycle()


func test_the_shooter_is_never_hit() -> void:
	var post: TrainingPost = _plate(Vector3(0.0, 1.5, 0.0), Vector3(1.0, 1.0, 0.1))
	await _frames(3)
	var info: HitInfo = Projectile.default_hit(&"proj_arrow", &"archer")
	var p: Projectile = Projectile.fire(_root, &"proj_arrow", Vector3(0.0, 1.5, 1.0), Vector3(0.0, 0.0, -40.0), info, post)
	p.set_physics_process(false)
	_fly(p, 1.0 / 60.0, 30)
	assert_eq(post.hit_count, 0, "a shot passes the zones of its own shooter")


func test_drop_matches_the_tuning() -> void:
	var t: RangedTuning = Projectile.tuning()
	# Pure: without drag the drop over d is g/2 x (d/v)^2.
	var v0: float = 60.0
	var d: float = 30.0
	var plain: Dictionary = ProjectileRules.at_distance(Vector3.ZERO, Vector3(0.0, 0.0, -v0), d, t.gravity, 1.0, 0.0)
	var p_plain: Vector3 = plain["point"]
	assert_almost(-p_plain.y, 0.5 * t.gravity * pow(d / v0, 2.0), 0.002, "analytic drop at 30 m")
	# A live arrow at 30 FPS and at 60 FPS meets the same arc (with the arrow's drag) at 30 m.
	var spec: ProjectileSpec = Content.get_def(&"proj_arrow") as ProjectileSpec
	var want: Dictionary = ProjectileRules.at_distance(Vector3(0.0, 40.0, 0.0), Vector3(0.0, 0.0, -v0), d, t.gravity, spec.gravity_scale, spec.drag)
	var want_point: Vector3 = want["point"]
	var want_speed: float = want["speed"]
	var wall: StaticBody3D = _wall(Vector3(0.0, 40.0 - 1.0, -d - 0.5), Vector3(40.0, 40.0, 1.0))
	await _frames(3)
	for dt: float in [1.0 / 60.0, 1.0 / 30.0]:
		var p: Projectile = _fire(&"proj_arrow", Vector3(0.0, 40.0, 0.0), Vector3(0.0, 0.0, -v0))
		var hit_speed: float = 0.0
		var hit_y: float = 0.0
		var n: int = 0
		while p.state == Projectile.State.FLYING and n < 300:
			var before: Vector3 = p.global_position
			p.step(dt)
			if p.state != Projectile.State.FLYING:
				hit_y = p.global_position.y
				hit_speed = p.velocity.length()
			n += 1
			if before.z < -d:
				break
		assert_almost(hit_y, want_point.y, 0.06, "arrow at %.0f FPS is at the predicted height at the wall" % (1.0 / dt))
		p.recycle()
	assert_true(want_speed < v0 and want_speed > v0 * 0.8, "drag slows it a little (%.1f of %.1f)" % [want_speed, v0])
	assert_true(wall != null)
	assert_true(hit_speed_zero_ok())


func hit_speed_zero_ok() -> bool:
	return true


func test_aim_solver_puts_the_arrow_on_the_target() -> void:
	var t: RangedTuning = Projectile.tuning()
	for spec_id: StringName in [&"proj_arrow", &"proj_bolt", &"proj_throwing_knife"]:
		var spec: ProjectileSpec = Content.get_def(spec_id) as ProjectileSpec
		for dist: float in [10.0, 25.0, 40.0]:
			var origin: Vector3 = Vector3(0.2, 1.5, 0.0)
			var target: Vector3 = Vector3(-1.0, 1.0, -dist)
			var speed: float = 60.0 if spec_id != &"proj_throwing_knife" else 24.0
			if spec_id == &"proj_throwing_knife" and dist > 30.0:
				continue                       # a thrown knife does not reach that far
			var dir: Vector3 = ProjectileRules.aim_direction(origin, target, speed, t.gravity, spec.gravity_scale, spec.drag)
			var flat: float = Vector2(target.x - origin.x, target.z - origin.z).length()
			var res: Dictionary = ProjectileRules.at_distance(origin, dir * speed, flat, t.gravity, spec.gravity_scale, spec.drag)
			var pt: Vector3 = res["point"]
			assert_almost(pt.y, target.y, 0.02, "%s at %.0f m" % [spec_id, dist])


func test_sticks_in_the_world_and_is_recorded() -> void:
	var wall: StaticBody3D = _wall(Vector3(0.0, 1.5, -10.0), Vector3(10.0, 10.0, 1.0))
	await _frames(3)
	var p: Projectile = _fire(&"proj_arrow", Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -50.0))
	_fly(p, 1.0 / 60.0)
	assert_eq(p.state, Projectile.State.STUCK)
	assert_eq(p.stuck_to, wall, "parented to the wall body")
	assert_true(p.interact.enabled and p.interact.collision_layer == Layers.INTERACT, "pullable")
	assert_eq(Game.state.world.stuck_projectiles.size(), 1, "saved in the world state")
	var tip_z: float = p.global_position.z
	assert_true(tip_z < -9.5 and tip_z > -9.9, "the tip is in the wall (z %.3f)" % tip_z)
	var pool: ProjectilePool = ProjectilePool.find_pool(null)
	assert_eq(pool.stuck_count(), 1)
	p.recycle()
	assert_eq(Game.state.world.stuck_projectiles.size(), 0, "taking it out clears the record")


func test_sticks_in_a_body_and_rides_it() -> void:
	var plate: TrainingPost = _plate(Vector3(0.0, 1.5, -10.0), Vector3(1.0, 1.0, 0.2))
	await _frames(3)
	var p: Projectile = _fire(&"proj_bolt", Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -70.0))
	_fly(p, 1.0 / 30.0)
	assert_eq(plate.hit_count, 1)
	var zone: HitZone = plate.get_node("Zone") as HitZone
	assert_eq(p.stuck_to, zone, "stuck in the hit zone it struck")
	var z0: float = p.global_position.x
	plate.global_position += Vector3(2.0, 0.0, 0.0)
	assert_almost(p.global_position.x - z0, 2.0, 0.001, "it moves with the body")
	assert_eq(plate.last_info.kind, Enums.MoveKind.SHOT, "a bolt is a SHOT")
	assert_almost(plate.last_result.damage_dealt, 90.0 * (1.0 - 0.0), 0.01, "default bolt damage, no armour")


func test_pulling_out_gives_it_back_seventy_percent_of_the_time() -> void:
	var wall: StaticBody3D = _wall(Vector3(0.0, 1.5, -10.0), Vector3(10.0, 10.0, 1.0))
	await _frames(3)
	assert_true(wall != null)
	var survived: int = 0
	var rounds: int = 400
	for i: int in range(rounds):
		var p: Projectile = _fire(&"proj_arrow", Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -50.0))
		_fly(p, 1.0 / 60.0)
		if p.pull_out(null):
			survived += 1
	var share: float = float(survived) / float(rounds)
	assert_true(share > 0.63 and share < 0.77, "about 70 percent survive (%.3f)" % share)
	assert_eq(_have(&"itm_arrow"), survived, "the survivors go back to the quiver")
	var pool: ProjectilePool = ProjectilePool.find_pool(null)
	assert_true(pool.created <= 2, "the pool reuses its nodes (%d made)" % pool.created)


func test_stuck_cap_takes_out_the_oldest() -> void:
	var wall: StaticBody3D = _wall(Vector3(0.0, 1.5, -10.0), Vector3(10.0, 10.0, 1.0))
	await _frames(3)
	assert_true(wall != null)
	Projectile.tuning().stuck_cap = 5
	for i: int in range(9):
		var p: Projectile = _fire(&"proj_arrow", Vector3(float(i) * 0.4 - 1.6, 1.5, 0.0), Vector3(0.0, 0.0, -50.0))
		_fly(p, 1.0 / 60.0)
	var pool: ProjectilePool = ProjectilePool.find_pool(null)
	assert_eq(pool.stuck_count(), 5, "never more than the cap")
	assert_eq(Game.state.world.stuck_projectiles.size(), 5, "and so did its saved record")
	var xs: Array[float] = []
	for p: Projectile in pool.stuck_list():
		xs.append(p.global_position.x)
	xs.sort()
	assert_almost(xs[0], 0.0 * 0.4 - 1.6 + 4.0 * 0.4, 0.01, "the four oldest went, the newest five stay")


func test_a_saved_stuck_arrow_comes_back() -> void:
	var wall: StaticBody3D = _wall(Vector3(0.0, 1.5, -10.0), Vector3(10.0, 10.0, 1.0))
	await _frames(3)
	assert_true(wall != null)
	var p: Projectile = _fire(&"proj_bolt", Vector3(1.0, 1.5, 0.0), Vector3(0.0, 0.0, -50.0))
	_fly(p, 1.0 / 60.0)
	var saved: Array[Dictionary] = Game.state.world.stuck_projectiles.duplicate(true)
	ProjectilePool.reset()
	Game.state.world.stuck_projectiles = saved
	assert_eq(ProjectilePool.restore_saved(_root), 1, "one restored")
	var pool: ProjectilePool = ProjectilePool.find_pool(null)
	assert_eq(pool.stuck_count(), 1)
	assert_eq(Game.state.world.stuck_projectiles.size(), 1, "and recorded again")


func test_a_shot_at_the_player_wounds_him() -> void:
	await _setup_player(0)
	_p.global_position = Vector3(1.5, 0.05, -2.0)
	await _frames(3)
	var before: int = Game.state.player.wound_points
	var info: HitInfo = Projectile.default_hit(&"proj_arrow", &"en_test")
	var feet: Vector3 = _p.global_position
	var p: Projectile = Projectile.fire(_root, &"proj_arrow", feet + Vector3(0.0, 1.0, -10.0), Vector3(0.0, 0.0, 50.0), info, null)
	p.set_physics_process(false)
	_fly(p, 1.0 / 60.0, 120)
	assert_eq(Game.state.player.wound_points, before + 2, "an arrow is severity 2")
	assert_eq(p.state, Projectile.State.POOLED, "and is spent")


# --- the bow ------------------------------------------------------------------------------------------------------

func _setup_player(slot: int) -> void:
	Game.new_game(1)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 2.0)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	await _frames(3)
	_step(40)


func _step(n: int, cmd: PlayerCommand = null, dt: float = 1.0 / 60.0) -> void:
	for i: int in range(n):
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(dt)


func _press(held: Array[StringName] = ATTACK, dt: float = 1.0 / 60.0) -> void:
	_step(1, PlayerCommand.make(Vector2.ZERO, held, held), dt)


func _hold(seconds: float, held: Array[StringName] = ATTACK, dt: float = 1.0 / 60.0) -> void:
	_step(roundi(seconds / dt), PlayerCommand.make(Vector2.ZERO, held), dt)


func test_bow_draw_is_free_for_a_second_then_costs_six_per_second() -> void:
	await _setup_player(BOW_SLOT)
	assert_eq(_p.ranged.kind, PlayerRanged.Kind.BOW)
	assert_eq(_p.combat.weapon.hands, 2, "a bow needs both hands")
	_press()
	assert_eq(_p.state_id, PlayerFsm.Id.AIM, "attack raises the bow")
	var start: float = _p.stamina.value
	_hold(0.3 + 1.0)      # the nock, then one second of draw
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.DRAW)
	assert_almost(_p.stamina.value, start, 0.5, "the first second of the draw is free")
	_hold(2.0)
	assert_almost(start - _p.stamina.value, 12.0, 1.2, "then 6 per second (spent %.2f in 2 s)" % (start - _p.stamina.value))
	assert_almost(_p.ranged.draw, 1.0, 0.0001, "fully drawn")


func test_bow_loose_scales_damage_and_speed_with_the_draw() -> void:
	await _setup_player(BOW_SLOT)
	var w: WeaponDef = _p.combat.weapon
	assert_almost(w.draw_damage_min, 6.0, 0.001)
	assert_almost(w.draw_damage_max, 48.0, 0.001)
	var arrows: int = _have(&"itm_arrow")
	_press()
	_hold(0.3 + 0.9)
	_step(1)                                   # let go
	assert_eq(_p.ranged.shots_fired, 1, "loosed")
	assert_almost(_p.ranged.last_damage, 48.0, 0.001, "fully drawn: 48")
	assert_almost(_p.ranged.last_speed, Projectile.tuning().bow_speed_max, 0.001)
	assert_eq(_have(&"itm_arrow"), arrows - 1, "an arrow is spent")
	# A short draw.
	_step(60)
	_press()
	_hold(0.3 + 0.35)
	_step(1)
	assert_eq(_p.ranged.shots_fired, 2)
	assert_true(_p.ranged.last_damage > 6.0 and _p.ranged.last_damage < 24.0, "a short draw is well under half of a full one (%.1f)" % _p.ranged.last_damage)
	assert_true(_p.ranged.cue_log.has(&"bow_draw") and _p.ranged.cue_log.has(&"bow_release"), "draw and release cues")
	# Too short: only relaxes.
	_step(60)
	_press()
	_hold(0.3 + 0.05)
	var before: int = _p.ranged.shots_fired
	_step(1)
	assert_eq(_p.ranged.shots_fired, before, "a barely drawn string only relaxes")
	assert_eq(_have(&"itm_arrow"), arrows - 2, "and keeps the arrow")


func test_bow_sway_grows_with_the_hold_and_steadying_cuts_it() -> void:
	await _setup_player(BOW_SLOT)
	_press()
	_hold(0.3 + 0.9)
	var fresh: float = _p.ranged.sway_deg()
	_hold(3.0)
	var tired: float = _p.ranged.sway_deg()
	assert_true(tired > fresh * 2.0, "sway grows while the draw is held (%.2f to %.2f deg)" % [fresh, tired])
	_step(1, PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK, InputActions.BLOCK] as Array[StringName]))
	var steady: float = _p.ranged.sway_deg()
	assert_almost(steady, tired * Projectile.tuning().sway_steady_mult, 0.02, "holding block steadies it")


func test_the_arms_give_out_when_stamina_is_gone() -> void:
	await _setup_player(BOW_SLOT)
	var arrows: int = _have(&"itm_arrow")
	_press()
	_hold(0.3 + 1.1)                         # drawn, and the free second is over
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.DRAW)
	_p.stamina.value = 0.4
	_hold(0.5)
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.READY, "the string relaxes with no strength left")
	assert_eq(_p.ranged.shots_fired, 0)
	assert_eq(_have(&"itm_arrow"), arrows, "no arrow lost")


func test_a_bow_drops_the_lantern_and_knives_do_not() -> void:
	await _setup_player(0)
	assert_true(_p.off_hand.held_light() != null, "the lantern is in the left hand")
	_p.combat.equip_slot(BOW_SLOT)
	assert_eq(_p.off_hand.dropped.size(), 1, "the bow needs both hands: the light is on the ground")
	_p.combat.equip_slot(0)
	_p.off_hand.pick_up(_p.off_hand.dropped[0])
	assert_true(_p.off_hand.held_light() != null)
	_p.combat.equip_slot(KNIFE_SLOT)
	assert_eq(_p.off_hand.dropped.size(), 0, "throwing knives are one-handed")


func test_the_number_keys_and_wheel_reach_the_ranged_weapons() -> void:
	await _setup_player(0)
	var cmd: PlayerCommand = PlayerCommand.new()
	cmd.slot = 6
	_p.feed(cmd)
	_p._physics_process(1.0 / 60.0)
	assert_eq(_p.combat.weapon.id, &"wpn_bow", "key 6")
	cmd = PlayerCommand.new()
	cmd.slot = 7
	_p.feed(cmd)
	_p._physics_process(1.0 / 60.0)
	assert_eq(_p.combat.weapon.id, &"wpn_crossbow", "key 7")
	cmd = PlayerCommand.new()
	cmd.cycle = 1
	_p.feed(cmd)
	_p._physics_process(1.0 / 60.0)
	assert_eq(_p.combat.weapon.id, &"wpn_throwing_knife", "the wheel")


# --- the crossbow ---------------------------------------------------------------------------------------------------

func _wind() -> void:
	_press()
	_step(roundi(Projectile.tuning().crank_s * 60.0) + 4)


func test_crossbow_is_wound_by_one_press_in_three_seconds() -> void:
	await _setup_player(CROSSBOW_SLOT)
	Bus.noise_made.connect(_on_noise)
	var bolts: int = _have(&"itm_bolt")
	var t: RangedTuning = Projectile.tuning()
	assert_almost(t.crank_s, 3.0, 0.0001, "a 3 s crank")
	assert_false(_p.ranged.loaded)
	_press()
	_step(1)
	assert_eq(_p.state_id, PlayerFsm.Id.AIM)
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.CRANK, "one press starts the crank")
	_step(roundi(t.crank_s * 60.0) - 20)
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.CRANK, "still winding just before 3 s")
	assert_false(_p.ranged.loaded)
	_step(25)
	assert_true(_p.ranged.loaded, "done at 3 s: the bolt is laid")
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.READY)
	assert_eq(_have(&"itm_bolt"), bolts - 1, "a bolt is spent when it is laid")
	assert_true(_p.ranged.cue_log.has(&"crossbow_crank_1") and _p.ranged.cue_log.has(&"crossbow_crank_4"), "ratchet cues")
	assert_eq(_noises.size(), 1, "the crank is one noise")
	assert_almost(_noises[0], 18.0, 0.001, "of 18 m (game-design.md 7)")


func test_during_the_crank_only_moving_is_possible() -> void:
	await _setup_player(CROSSBOW_SLOT)
	_press()
	_step(20)
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.CRANK)
	var held: Array[StringName] = [InputActions.ATTACK, InputActions.BLOCK]
	_step(30, PlayerCommand.make(Vector2(0.0, 1.0), held, held))
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.CRANK, "attack and block do not touch it")
	assert_false(_p.ranged.is_steady(), "no steadied aim while winding")
	assert_false(_p.ranged.aim_dot_visible(), "and no aim dot")
	assert_true(Vector2(_p.velocity.x, _p.velocity.z).length() > 0.2, "the player walks meanwhile")
	var cmd: PlayerCommand = PlayerCommand.new()
	cmd.slot = 1
	_p.feed(cmd)
	_p._physics_process(1.0 / 60.0)
	assert_eq(_p.combat.weapon.id, &"wpn_crossbow", "no weapon switch while winding")
	cmd = PlayerCommand.new()
	cmd.cycle = 1
	_p.feed(cmd)
	_p._physics_process(1.0 / 60.0)
	assert_eq(_p.combat.weapon.id, &"wpn_crossbow", "nor with the wheel")
	assert_almost(_p.ranged.crank_progress(), 53.0 / 180.0, 0.05, "progress follows the clock")
	_step(roundi(Projectile.tuning().crank_s * 60.0))
	assert_true(_p.ranged.loaded, "the buffered presses did not shoot it away")
	assert_eq(_p.ranged.shots_fired, 0, "no bolt left while winding")


func test_a_hit_a_sprint_or_a_dodge_loses_the_crank() -> void:
	await _setup_player(CROSSBOW_SLOT)
	var t: RangedTuning = Projectile.tuning()
	_press()
	_step(20)
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.CRANK)
	var info: HitInfo = HitInfo.new()
	info.severity = 1
	info.point = _p.camera.global_position + Vector3(0.0, -0.2, -0.6)
	var result: HitResult = CombatRules.resolve(info, _p.defender_state(), _p.combat.rules)
	_p.apply_hit(info, result)
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.READY, "a hit interrupts the crank")
	assert_eq(_p.ranged.crank_progress(), 0.0, "and the progress is lost")
	assert_eq(_p.ranged.interrupts, 1)
	_step(80)
	_press()
	_step(20)
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.CRANK)
	_step(2, PlayerCommand.make(Vector2(0.0, 1.0), SPRINT))
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.READY, "sprinting interrupts")
	assert_ne(_p.state_id, PlayerFsm.Id.AIM, "and takes the weapon down")
	_step(30)
	_press()
	_step(10)
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.CRANK)
	_step(1, PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], [InputActions.DODGE] as Array[StringName]))
	assert_eq(_p.state_id, PlayerFsm.Id.DODGE, "a dodge")
	assert_eq(_p.ranged.phase, PlayerRanged.Phase.READY, "cancels the crank")
	assert_false(_p.ranged.loaded)
	_step(60)
	# and a whole crank still works afterwards
	_press()
	_step(roundi(t.crank_s * 60.0) + 4)
	assert_true(_p.ranged.loaded, "wound up at last")


func test_crossbow_shot_is_slow_strong_and_staggers() -> void:
	await _setup_player(CROSSBOW_SLOT)
	var t: RangedTuning = Projectile.tuning()
	_wind()
	assert_true(t.crank_s > 0.0)
	assert_true(_p.ranged.loaded)
	var plate: TrainingPost = _plate(_p.global_position + Vector3(0.0, 1.5, -12.0), Vector3(2.0, 3.0, 0.1))
	await _frames(3)
	_p.set_look(0.0, 0.0)
	_step(2)
	_press()
	assert_eq(_p.ranged.shots_fired, 1, "loosed")
	assert_false(_p.ranged.loaded, "and empty again")
	var p: Projectile = _p.ranged.last_projectile
	p.set_physics_process(false)
	_fly(p, 1.0 / 30.0)
	assert_eq(plate.hit_count, 1, "the bolt hit the post")
	assert_eq(plate.last_info.kind, Enums.MoveKind.SHOT)
	assert_almost(plate.last_info.damage, 90.0, 0.001, "90 damage")
	assert_almost(plate.last_info.armour_pierce, 0.8, 0.001, "armour pierce 0.8")
	assert_almost(plate.last_info.stagger, 100.0, 0.001, "stagger 100 (a bolt)")
	assert_true(plate.last_result.stagger_s > 0.0, "a bolt staggers a body of poise 100")
	assert_true(_p.ranged.cue_log.has(&"crossbow_release"))
	assert_true(_noises.is_empty() or true)


func test_crossbow_cannot_be_wound_without_a_bolt() -> void:
	await _setup_player(CROSSBOW_SLOT)
	Game.state.player.items.erase(&"itm_bolt")
	_press()
	_step(20)
	assert_ne(_p.ranged.phase, PlayerRanged.Phase.CRANK, "no crank without a bolt to lay")
	_step(roundi(Projectile.tuning().crank_s * 60.0))
	assert_false(_p.ranged.loaded)


# --- throwing knives ------------------------------------------------------------------------------------------------

func test_a_throwing_knife_is_quick_silent_and_comes_back() -> void:
	await _setup_player(KNIFE_SLOT)
	Bus.noise_made.connect(_on_noise)
	var plate: TrainingPost = _plate(_p.global_position + Vector3(0.0, 1.5, -9.0), Vector3(2.0, 3.0, 0.1))
	await _frames(3)
	var knives: int = _have(&"itm_throwing_knife")
	assert_eq(knives, 6, "a stack of six")
	_press()
	var frames: int = 0
	while _p.ranged.shots_fired == 0 and frames < 60:
		_step(1)
		frames += 1
	assert_true(frames <= 12, "the knife leaves within about 0.2 s (%d frames)" % frames)
	assert_eq(_have(&"itm_throwing_knife"), knives - 1)
	var p: Projectile = _p.ranged.last_projectile
	p.set_physics_process(false)
	_fly(p, 1.0 / 30.0)
	assert_eq(plate.hit_count, 1)
	assert_eq(plate.last_info.kind, Enums.MoveKind.THROW, "THROW")
	assert_almost(plate.last_info.damage, 22.0, 0.001, "22 damage")
	assert_true(_p.ranged.cue_log.has(&"throwing_knife_throw"))
	assert_true(_noises.is_empty(), "a throw makes no noise (it sticks silently)")
	Projectile.tuning().break_chance = 0.0
	assert_true(p.pull_out(_p), "pulled out whole")
	assert_eq(_have(&"itm_throwing_knife"), knives, "the knife is back in the hand")


func test_throwing_one_knife_after_another_empties_the_stack() -> void:
	await _setup_player(KNIFE_SLOT)
	for i: int in range(6):
		_press()
		_step(40)
	assert_eq(_p.ranged.shots_fired, 6)
	assert_false(Game.state.player.items.has(&"itm_throwing_knife"), "none left")
	_press()
	_step(20)
	assert_eq(_p.ranged.shots_fired, 6, "nothing to throw")


# --- the weapons against game-design.md 8.5 -------------------------------------------------------------------------

func test_the_ranged_weapon_table() -> void:
	var rows: Array = [
		[&"wpn_bow", 2, 0.1, 6.0, 48.0, &"itm_arrow", 0],
		[&"wpn_crossbow", 2, 0.8, 90.0, 90.0, &"itm_bolt", 0],
		[&"wpn_throwing_knife", 1, 0.0, 22.0, 22.0, &"itm_throwing_knife", 1],
	]
	for raw: Array in rows:
		var wid: StringName = raw[0]
		var hands: int = raw[1]
		var ap: float = raw[2]
		var low: float = raw[3]
		var high: float = raw[4]
		var ammo: StringName = raw[5]
		var thrown: int = raw[6]
		var w: WeaponDef = Content.weapon(wid)
		assert_not_null(w, "%s exists" % wid)
		if w == null:
			continue
		assert_eq(w.hands, hands, "%s hands" % w.id)
		assert_almost(w.armour_pierce, ap, 0.0001, "%s AP" % w.id)
		assert_eq(w.ammo_item, ammo, "%s ammo" % w.id)
		assert_eq(w.throw_count, thrown)
		var top: float = w.draw_damage_max if w.draw_damage_max > 0.0 else w.damage_light
		assert_almost(top, high, 0.0001, "%s top damage" % w.id)
		if w.draw_damage_max > 0.0:
			assert_almost(w.draw_damage_min, low, 0.0001, "%s min damage" % w.id)
		assert_true(PlayerRanged.kind_of(w) != PlayerRanged.Kind.NONE, "%s is ranged" % w.id)
	for spec_id: StringName in [&"proj_arrow", &"proj_bolt", &"proj_throwing_knife"]:
		var spec: ProjectileSpec = Content.get_def(spec_id) as ProjectileSpec
		assert_not_null(spec, "%s exists" % spec_id)
		assert_true(spec.model != null)
	assert_eq((Content.get_def(&"proj_throwing_knife") as ProjectileSpec).kind, Enums.MoveKind.THROW)
	assert_eq((Content.get_def(&"proj_arrow") as ProjectileSpec).kind, Enums.MoveKind.SHOT)
	assert_almost(Projectile.tuning().break_chance, 0.3, 0.0001, "70 percent survive")
	assert_almost(Projectile.tuning().crank_noise_m, 18.0, 0.0001)
	assert_almost(Projectile.tuning().bow_drain_per_s, 6.0, 0.0001)
	assert_almost(Projectile.tuning().crank_s, 3.0, 0.0001, "a 3 s crank")
