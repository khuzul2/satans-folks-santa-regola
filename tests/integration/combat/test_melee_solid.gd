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


## P2-G, the idle part: with a wall at any distance the weapon at rest stays out of it, no more than a hand's width (10 cm).
## P3-V REPLACES the swing part of the old bound (no vertex more than 10 cm into the wall during a swing). Why: a carried weapon is no longer dragged back
## from a wall while it swings, because that dragged it into the player's eye (the pitchfork's tines 2 cm from the camera). The viewmodel is drawn in front
## of the world, so what a swing does behind the wall plane is not seen. A swing is now held to what the player sees: nothing of the weapon or the hands is
## hidden by the wall (the depth the shader writes), and it comes no nearer the eye than the same swing in the open (the eye floor), and no blow lands
## through the wall.
func test_every_weapon_meets_a_wall_at_any_distance_and_stays_seen() -> void:
	var open_near: Dictionary[int, float] = {}
	for slot: int in range(1, 6):
		await _setup(slot, 0.0)
		_p.global_position += Vector3(0.0, 0.0, 4.0)
		await _frames(20)
		open_near[slot] = (await _swing_measured(0.3))[0]
		_root.queue_free()
		await _frames(2)
	for slot: int in range(1, 6):
		for gap: float in [0.3, 0.5, 0.6, 0.7, 0.9, 1.0, 1.2]:
			await _setup(slot, gap)
			var plane_z: float = _p.camera.global_position.z - gap
			await _frames(20)
			var id: StringName = _p.combat.weapon.id
			var idle_poke: float = _poke_m(plane_z)
			var idle_wrist: String = _wrists_over()
			var got: Array[float] = await _swing_measured(gap)
			var reach: float = _p.combat.strike_reach()
			print("[P2G] wall %s gap %.1f idle poke %.3f pull %.2f wrist%s | swing near eye %.3f (open %.3f) hidden %d solid_hits %d" % [id, gap, idle_poke, _p.combat.rig.wall_pull, idle_wrist if idle_wrist != "" else " in range", got[0], open_near[slot], int(got[1]), _p.combat.solid_hits])
			assert_true(idle_poke < 0.10, "%s: at rest the mesh pokes %.2f m into a wall %.1f m away" % [id, idle_poke, gap])
			assert_eq(idle_wrist, "", "%s at rest before a wall %.1f m away: wrist out of range" % [id, gap])
			assert_eq(int(got[1]), 0, "%s: nothing of the swing is hidden by a wall %.1f m away" % [id, gap])
			assert_true(got[0] >= open_near[slot] - 0.03, "%s before a wall %.1f m away: %.3f m from the eye, in the open %.3f" % [id, gap, got[0], open_near[slot]])
			if gap < reach - 0.1:
				assert_true(_p.combat.solid_hits >= 1, "%s: the swing at a wall %.1f m away (reach %.2f) met it" % [id, gap, reach])
			if gap < 0.8:
				assert_eq(_post.hit_count, 0, "%s: no blow lands through a wall %.1f m away" % [id, gap])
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
				var id: StringName = _p.combat.weapon.id
				var idle_poke: float = _deepest_behind(hp, nrm)
				var got: Array[float] = await _swing_measured(gap)
				print("[P2G] arena wall %s %s gap %.1f solid_hits %d idle poke %.3f hidden %d" % [id, wall_name, gap, _p.combat.solid_hits - hits0, idle_poke, int(got[1])])
				if gap < _p.combat.strike_reach() - 0.1:
					assert_true(_p.combat.solid_hits - hits0 >= 1, "%s: the swing at %s %.1f m away met it" % [id, wall_name, gap])
				assert_true(idle_poke < 0.10, "%s: at rest the mesh pokes %.2f m into %s at %.1f m" % [id, idle_poke, wall_name, gap])
				assert_eq(int(got[1]), 0, "%s: nothing of the swing is hidden by %s at %.1f m" % [id, wall_name, gap])
				_root.queue_free()
				await _frames(2)


## The farthest of the hands' bones from the eye (and a finger's thickness past it), and whether any mesh of the arms is drawn by the world camera.
func _hands(eye: Transform3D) -> Array:
	var arms: FpArms = _p.combat.rig.arms
	var sk: Skeleton3D = arms.skeleton
	var farthest: float = 0.0
	var seen_bones: int = 0
	for i: int in range(sk.get_bone_count()):
		var bone: String = sk.get_bone_name(i)
		if not (bone.ends_with("_l") or bone.ends_with("_r")) or not (bone.begins_with("hand") or bone.begins_with("index") or bone.begins_with("middle")
				or bone.begins_with("ring") or bone.begins_with("pinky") or bone.begins_with("thumb")):
			continue
		seen_bones += 1
		farthest = maxf(farthest, -(eye * (sk.global_transform * sk.get_bone_global_pose(i).origin)).z + 0.02)
	var unmarked: bool = false
	var meshes: int = 0
	for found: Node in arms.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = found as MeshInstance3D
		if not mi.is_visible_in_tree():
			continue
		meshes += 1
		var vm: Variant = mi.get_instance_shader_parameter(&"vm_params")
		if vm is Vector4:
			var params: Vector4 = vm
			unmarked = unmarked or params.x <= 0.0
		else:
			unmarked = true
	assert_true(seen_bones >= 30 and meshes >= 1, "the hands are found (%d bones, %d meshes)" % [seen_bones, meshes])
	return [farthest, unmarked]


## A light blow, 50 ticks: [the nearest the weapon came to the eye (m), how many samples had a part of the weapon or a hand hidden by a wall `gap` ahead].
func _swing_measured(gap: float) -> Array[float]:
	var depth_script: GDScript = load("res://tests/unit/render/test_viewmodel_depth.gd")
	var guard: RefCounted = depth_script.new()
	var rig: FpRig = _p.combat.rig
	var wall_depth: Vector2 = guard.call(&"_clip", gap)
	var seen: Dictionary[float, float] = {}       # distance, to the centimetre -> the depth the shader writes there
	var near: float = 1.0e9
	var hidden: int = 0
	_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
	for f: int in range(50):
		await _frames(1)
		_p.feed(PlayerCommand.new())
		var eye: Transform3D = _p.camera.global_transform.affine_inverse()
		near = minf(near, rig.near_eye(eye * rig.anchor.global_transform, 0.0))
		var farthest: float = 0.0
		var unmarked: bool = false
		for found: Node in rig.view.find_children("*", "GeometryInstance3D", true, false):
			var gi: GeometryInstance3D = found as GeometryInstance3D
			if not gi.is_visible_in_tree() or gi is GPUParticles3D:
				continue
			var vm: Variant = gi.get_instance_shader_parameter(&"vm_params")
			if vm is Vector4:
				var params: Vector4 = vm
				unmarked = unmarked or params.x <= 0.0
			else:
				unmarked = true
		for found: Node in rig.model.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = found as MeshInstance3D
			if mi.mesh == null or not mi.is_visible_in_tree():
				continue
			var faces: PackedVector3Array = mi.mesh.get_faces()
			var xf: Transform3D = eye * mi.global_transform
			for k: int in range(0, faces.size(), 3):
				farthest = maxf(farthest, -(xf * faces[k]).z)
		var hands: Array = _hands(eye)
		var hand_far: float = hands[0]
		var hand_unmarked: bool = hands[1]
		farthest = maxf(farthest, hand_far)
		unmarked = unmarked or hand_unmarked
		var key: float = snappedf(farthest, 0.01)
		if not seen.has(key):
			seen[key] = guard.call(&"_depth", key, rig.feel.vm_squash)
		if unmarked or seen[key] <= wall_depth.x / wall_depth.y:       # reversed depth: the greater is in front
			hidden += 1
	return [near, float(hidden)] as Array[float]


func _wrists_over() -> String:
	var arms: FpArms = _p.combat.rig.arms
	var up: Vector3 = (arms.skeleton.global_transform.basis.inverse() * arms.global_transform.basis.y).normalized()
	var out: String = ""
	for side: StringName in FpArms.SIDES:
		var a: FpArms.ArmSide = arms.sides[side]
		var w: Vector3 = FpWrist.measure(a, up)
		if w.x > 50.0 or w.x < -45.0 or w.y > 15.0 or w.y < -30.0 or absf(w.z) > 85.0:
			out += " %s(flex %.0f radial %.0f twist %.0f)" % [side, w.x, w.y, w.z]
	return out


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
