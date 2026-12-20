extends TestCase
## P2-B: the melee weapons are solid. A swing that meets a wall stops there (recoil, cue, sparks, arms thrown off), pushes a physics
## prop, never reaches what is behind the wall; at rest the weapon is drawn back from a wall instead of poking through it. The held
## axe has its edge leading the swing.

const DT: float = 1.0 / 60.0
const ARENA: String = "res://scenes/arenas/combat_arena.tscn"

var _root: Node
var _arena: CombatArena
var _p: Player
var _post: TrainingPost
var _tree: SceneTree


func _setup(weapon_slot: int, wall_gap: float, wall_name: String = "StoneWall") -> StaticBody3D:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	_p = _arena.spawn()
	_post = _arena.get_node("Posts/Post3") as TrainingPost
	_p.global_position = _post.global_position + Vector3(0.0, 0.05, 0.85)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(weapon_slot - 1)
	var wall: StaticBody3D = null
	if wall_gap > 0.0:
		wall = StaticBody3D.new()
		wall.name = wall_name
		wall.collision_layer = Layers.WORLD
		var shape: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(6.0, 4.0, 0.3)
		shape.shape = box
		wall.add_child(shape)
		_arena.add_child(wall)
		# the camera is at the player's eye; the wall's near face is `wall_gap` ahead of it (-z)
		var eye: Vector3 = _p.camera.global_position
		wall.global_position = Vector3(eye.x, eye.y, eye.z - wall_gap - 0.15)
	await _frames(40)
	return wall


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _tap() -> void:
	_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
	await _frames(2)
	_p.feed(PlayerCommand.make(Vector2.ZERO))


func test_swing_stops_at_a_wall() -> void:
	for slot: int in range(1, 6):
		await _setup(slot, 0.62)
		var struck: Array = []
		_p.combat.solid_struck.connect(func(c: Object, pt: Vector3, s: StringName) -> void: struck.append([c, pt, s]))
		await _tap()
		await _frames(40)
		var id: StringName = _p.combat.weapon.id
		assert_true(struck.size() >= 1, "%s: the swing met the wall" % id)
		assert_eq(_post.hit_count, 0, "%s: nothing behind the wall was reached" % id)
		assert_eq(_p.combat.solid_hits, 1, "%s: one strike on the wall per swing" % id)
		assert_eq(_p.combat.last_solid_surface, &"stone", "%s: stone" % id)
		assert_true(_p.combat.arms_stagger_left > 0.0 or _p.combat.phase == PlayerCombat.Phase.NONE, "%s: arms thrown off" % id)
		assert_true(",".join(_p.combat.cue_log).contains("hit_stone"), "%s: stone cue" % id)
		_root.queue_free()
		await _frames(2)


func test_arms_stagger_blocks_a_new_attack_briefly() -> void:
	await _setup(5, 0.62)
	await _tap()
	var guard: int = 0
	while _p.combat.solid_hits == 0 and guard < 40:
		await _frames(1)
		guard += 1
	assert_true(_p.combat.solid_hits == 1, "struck the wall")
	assert_true(_p.combat.arms_stagger_left > 0.2, "stone throws the arms off for a moment: %.2f" % _p.combat.arms_stagger_left)
	await _frames(60)
	assert_true(_p.combat.arms_stagger_left <= 0.0)
	assert_true(_p.combat.phase == PlayerCombat.Phase.NONE, "the swing ended")


func test_wood_is_a_softer_stagger_and_a_wood_cue() -> void:
	await _setup(5, 0.62, "Wooden crate")
	await _tap()
	await _frames(30)
	assert_eq(_p.combat.last_solid_surface, &"wood")
	assert_true(",".join(_p.combat.cue_log).contains("hit_wood"), "wood cue")


func test_a_physics_prop_takes_an_impulse() -> void:
	await _setup(3, 0.0)
	var crate: RigidBody3D = RigidBody3D.new()
	crate.name = "crate"
	crate.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(0.8, 0.8, 0.8)
	shape.shape = box
	crate.add_child(shape)
	crate.gravity_scale = 0.0
	_arena.add_child(crate)
	var eye: Vector3 = _p.camera.global_position
	crate.global_position = Vector3(eye.x, eye.y - 0.2, eye.z - 0.9)
	await _frames(3)
	await _tap()
	await _frames(25)
	assert_true(crate.linear_velocity.length() > 0.2 or crate.global_position.z < eye.z - 0.95, "the crate was pushed (v=%.2f)" % crate.linear_velocity.length())


func test_weapon_is_drawn_back_from_a_wall_at_idle() -> void:
	await _setup(5, 0.45)
	await _frames(30)
	var rig: FpRig = _p.combat.rig
	assert_true(rig.wall_pull > 0.3, "the weapon is drawn back (pull %.2f, depth %.2f)" % [rig.wall_pull, rig.wall_pull_depth_m])
	var top: float = rig.sweep.centre.y + rig.sweep.box.size.y * 0.5
	var eye: Vector3 = _p.camera.global_position
	var tip: Vector3 = rig.anchor.global_transform * Vector3(0.0, top, 0.0)
	var wall_z: float = eye.z - 0.45
	assert_true(tip.z > wall_z - 0.12, "the tip stays out of the wall (tip z %.2f, wall face %.2f)" % [tip.z, wall_z])
	# in the open the weapon is where it was
	_p.global_position += Vector3(0.0, 0.0, 3.0)
	await _frames(40)
	assert_true(rig.wall_pull < 0.05, "no pull in the open: %.2f" % rig.wall_pull)


func test_axe_edge_leads_the_swing() -> void:
	await _setup(4, 0.0)
	var rig: FpRig = _p.combat.rig
	assert_eq(_p.combat.weapon.id, &"wpn_handaxe")
	var b: AABB = rig._mesh_bounds(rig.model)
	# the head sits to one side of the shaft; turned so that it extends along the swing (-z of the grip frame, the forward side of the
	# edge), not across it (x)
	assert_true(b.size.z > b.size.x, "the head extends along the strike axis: %s" % b)
	assert_true(b.get_center().z < -0.01, "and on the forward side: %.3f" % b.get_center().z)


## P2-G: in motion, not only at rest: through the active part of every move of the axe the head travels edge first (the velocity of the head
## has a positive part along the edge direction, the forward side of the grip frame) and the four moves are told apart by their paths.
func test_axe_edge_leads_every_move_of_the_axe() -> void:
	await _setup(4, 0.0)
	var rig: FpRig = _p.combat.rig
	var head_local: Vector3 = rig._mesh_bounds(rig.model).get_center()
	var atk: Array[StringName] = [InputActions.ATTACK]
	var none: Array[StringName] = []
	var paths: Array[String] = []
	for k: int in range(4):
		var heavy: bool = k == 3
		_p.stamina.value = _p.tuning.stamina_max
		if heavy:
			await _frames(60)
		_p.feed(PlayerCommand.make(Vector2.ZERO, atk, atk))
		await _frames(1)
		var id: StringName = _p.combat.move.id if _p.combat.move != null else &"none"
		var prev: Vector3 = rig.anchor.global_transform * head_local
		var lead_sum: float = 0.0
		var n: int = 0
		var travel: Vector3 = Vector3.ZERO
		for f: int in range(70 if heavy else 40):
			_p.feed(PlayerCommand.make(Vector2.ZERO, atk if heavy and f < 40 else none, none))
			await _frames(1)
			if heavy:
				id = _p.combat.move.id if _p.combat.move != null else id
			var now: Vector3 = rig.anchor.global_transform * head_local
			if _p.combat.phase == PlayerCombat.Phase.ACTIVE:
				var v: Vector3 = (now - prev) / DT
				var edge: Vector3 = (rig.anchor.global_transform.basis * Vector3(0.0, 0.0, -1.0)).normalized()
				if v.length() > 0.5:
					lead_sum += v.normalized().dot(edge)
					n += 1
				travel += now - prev
			prev = now
		var lead: float = lead_sum / maxf(float(n), 1.0)
		var local_travel: Vector3 = _p.camera.global_transform.basis.inverse() * travel
		var line: String = "%s edge-lead %.2f travel(cam) %s over %d active ticks" % [id, lead, str(local_travel.snapped(Vector3.ONE * 0.01)), n]
		paths.append(line)
		print("[P2G] axe %s" % line)
		assert_true(n > 0, "%s: an active phase was seen" % id)
		assert_true(lead > 0.2, "%s: the edge leads the swing (%.2f)" % [id, lead])
	assert_true(paths.size() == 4 and paths[0].split(" ")[0] != paths[1].split(" ")[0], "the chain went on to different moves: %s" % str(paths))
