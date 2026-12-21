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
		var before: StringName = _p.combat.move.id if _p.combat.move != null else &"none"
		_p.feed(PlayerCommand.make(Vector2.ZERO, atk, atk))
		await _frames(1)
		if k > 0 and not heavy:                      # P3-N: the slow recovery of the axe opens the chain later: the press waits in the buffer for its move
			for w: int in range(90):
				if _p.combat.move != null and _p.combat.move.id != before and _p.combat.phase != PlayerCombat.Phase.NONE:
					break
				_p.feed(PlayerCommand.make(Vector2.ZERO, none, none))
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


## Deepest vertex of the held weapon's meshes behind the plane z = `plane_z` (the wall faces +z; negative z is into it): how far the mesh pokes.
var _poke_local: Vector3 = Vector3.ZERO


func _poke_m(plane_z: float) -> float:
	var deepest: float = 0.0
	for node: Node in _p.combat.rig.model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var faces: PackedVector3Array = mi.mesh.get_faces()
		var xf: Transform3D = mi.global_transform
		for k: int in range(0, faces.size(), 3):                # a third of the vertices are plenty for a few thousand triangles
			var d: float = plane_z - (xf * faces[k]).z
			if d > deepest:
				deepest = d
				_poke_local = _p.combat.rig.anchor.global_transform.affine_inverse() * (xf * faces[k])
	return deepest


## P2-G: a swing at a wall at any distance meets it, and no part of the weapon's mesh goes more than a hand's width into it.
func test_every_weapon_meets_a_wall_at_any_distance_and_the_mesh_stays_out_of_it() -> void:
	var worst_all: float = 0.0
	for slot: int in range(1, 6):
		for gap: float in [0.3, 0.5, 0.7, 0.9, 1.2]:
			await _setup(slot, gap)
			var eye: Vector3 = _p.camera.global_position
			var plane_z: float = eye.z - gap
			var worst: float = 0.0
			var worst_at: String = ""
			_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
			for f: int in range(50):
				await _frames(1)
				_p.feed(PlayerCommand.new())
				var pk: float = _poke_m(plane_z)
				if pk > worst:
					worst = pk
					worst_at = "tick %d phase %d pull %.2f vertex(grip frame) %s box top %.2f bottom %.2f" % [f, _p.combat.phase, _p.combat.rig.wall_pull, str(_poke_local.snapped(Vector3.ONE * 0.01)), _p.combat.rig.sweep.centre.y + _p.combat.rig.sweep.box.size.y * 0.5, _p.combat.rig.sweep.centre.y - _p.combat.rig.sweep.box.size.y * 0.5]
			var id: StringName = _p.combat.weapon.id
			var reach: float = _p.combat.strike_reach()
			print("[P2G] wall %s gap %.1f solid_hits %d poke %.3f reach %.2f at %s" % [id, gap, _p.combat.solid_hits, worst, reach, worst_at])
			if gap < reach - 0.1:
				assert_true(_p.combat.solid_hits >= 1, "%s: the swing at a wall %.1f m away (reach %.2f) met it" % [id, gap, reach])
			assert_true(worst < 0.10, "%s: the mesh pokes %.2f m into a wall %.1f m away" % [id, worst, gap])
			worst_all = maxf(worst_all, worst)
			_root.queue_free()
			await _frames(2)


## The same against the arena's own walls, the way a player meets them: standing `gap` from the face, the view tipped a little down.
func test_every_weapon_meets_the_arena_walls() -> void:
	for slot: int in range(1, 6):
		for wall_name: String in ["BackWall", "WestWall"]:
			for gap: float in [0.5, 0.9]:
				await _setup(slot, 0.0)
				var wall: Node3D = _arena.get_node("Boxes/" + wall_name) as Node3D
				var from: Vector3 = Vector3(0.0, 1.2, -8.0) if wall_name == "BackWall" else Vector3(-13.0, 1.2, 0.0)
				var dir: Vector3 = Vector3(0.0, 0.0, -1.0) if wall_name == "BackWall" else Vector3(-1.0, 0.0, 0.0)
				var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + dir * 20.0, Layers.WORLD)
				var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
				assert_false(hit.is_empty(), "%s: a ray finds the wall" % wall_name)
				if hit.is_empty():
					continue
				var hp: Vector3 = hit["position"]
				var nrm: Vector3 = hit["normal"]
				nrm.y = 0.0
				nrm = nrm.normalized()
				_p.global_position = Vector3(hp.x, 0.05, hp.z) + nrm * gap
				_p.velocity = Vector3.ZERO
				_p.set_look(atan2(nrm.x, nrm.z), -0.05)
				await _frames(30)
				var hits0: int = _p.combat.solid_hits
				var worst: float = 0.0
				_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
				for f: int in range(50):
					await _frames(1)
					_p.feed(PlayerCommand.new())
					worst = maxf(worst, _deepest_behind(hp, nrm))
				var id: StringName = _p.combat.weapon.id
				print("[P2G] arena wall %s %s gap %.1f solid_hits %d poke %.3f" % [id, wall_name, gap, _p.combat.solid_hits - hits0, worst])
				if gap < _p.combat.strike_reach() - 0.1:
					assert_true(_p.combat.solid_hits - hits0 >= 1, "%s: the swing at %s %.1f m away met it" % [id, wall_name, gap])
				assert_true(worst < 0.10, "%s: the mesh pokes %.2f m into %s at %.1f m" % [id, worst, wall_name, gap])
				_root.queue_free()
				await _frames(2)


## Deepest vertex of the held weapon behind the plane through `point` with outward normal `nrm`.
func _deepest_behind(point: Vector3, nrm: Vector3) -> float:
	var deepest: float = 0.0
	for node: Node in _p.combat.rig.model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var faces: PackedVector3Array = mi.mesh.get_faces()
		var xf: Transform3D = mi.global_transform
		for k: int in range(0, faces.size(), 3):
			deepest = maxf(deepest, -((xf * faces[k]) - point).dot(nrm))
	return deepest
