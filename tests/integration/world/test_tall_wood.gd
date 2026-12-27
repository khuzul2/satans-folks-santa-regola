extends TestCase
## The wood on the arrival road (MOOD-10): the bodies of the bent trunks sit on what is seen, lean with it, and hold nobody who
## follows the navigation mesh, which knows the ground but not the trunks. The walkers here have the enemies' bodies but not their path
## following (WalkBrain): this file does NOT show that enemies cross the wood.

const WALKERS: Array[StringName] = [&"en_brigand", &"en_villager", &"en_wolf"]
const LANES_Z: Array[float] = [240.0, 270.0, 300.0, 330.0, 360.0, 390.0, 420.0, 450.0]
const SIDE_X: float = 52.0
const PACE: float = 2.6
const ARRIVED_M: float = 1.5
const LIMIT_S: float = 100.0
const STALL_WINDOW_S: float = 1.0
const STALL_MOVED_M: float = 0.4
const STALL_MOST_S: float = 5.0
const TALL: Array[String] = ["pine-tall-1", "pine-tall-2", "pine-tall-3"]
const MAP_END_M: float = 3.0     # a lane's end may lie under a boulder (x 52, z 330): the path then ends beside the stone
const BOULDER_LANE: int = 7
const BOULDER: Vector2 = Vector2(34.11, 452.97)

var _prover: TerrainProver
var _tree: SceneTree


## Walks along the navigation mesh's own way to one point and does nothing else. It counts a corner as passed by its distance on
## the plan. The game's own CombatActor.go_to asks the NavigationAgent3D, which measures it in space and circles under a corner that lies
## 0.5 m over the ground: with it 3 of 24 walkers crossed with the firs and 4 of 24 with the pines. Once that is mended, a run with
## go_to belongs here too, against the count with the firs.
class WalkBrain extends Brain:
	const PASSED_M: float = 0.8

	var goal: Vector3 = Vector3.ZERO
	var pace: float = 2.6
	var way: PackedVector3Array = PackedVector3Array()
	var next: int = 0

	func tick(delta: float) -> void:
		var at: Vector3 = actor.global_position
		if way.is_empty():
			way = NavigationServer3D.map_get_path(actor.get_world_3d().navigation_map, at, goal, true)
		while next < way.size() - 1 and Vector2(way[next].x - at.x, way[next].z - at.z).length() < PASSED_M:
			next += 1
		var to: Vector3 = way[next] if next < way.size() else goal
		actor.wish(to - at, pace)
		actor.turn_toward(to, delta)


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_prover = TerrainProver.new()
	_tree.root.add_child(_prover)
	assert_true(_prover.setup(), "static slice world loads")
	await _prover.wait_physics(4)


func after_each() -> void:
	_prover.queue_free()


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, _prover.field.height_at(x, z), z)


func _nav_ready() -> void:
	var map: RID = _prover.get_viewport().find_world_3d().navigation_map
	for i: int in range(900):
		NavigationServer3D.map_force_update(map)
		await _tree.physics_frame
		var ready: bool = true
		for z: float in LANES_Z:
			var way: PackedVector3Array = NavigationServer3D.map_get_path(map, _ground(-SIDE_X, z), _ground(SIDE_X, z), true)
			ready = ready and not way.is_empty() and way[way.size() - 1].distance_to(_ground(SIDE_X, z)) < MAP_END_M
		if ready:
			return
	assert_true(false, "the navigation map is ready")


## The bodies of people, brigands and wolves, led along the path by WalkBrain, cross the wood in every lane, one half of them the other way, slanting to the next lane.
func test_trunks_hold_no_body_that_follows_the_path() -> void:
	await _nav_ready()
	var arrived: int = 0
	var at_boulder: int = 0
	var all: int = 0
	var worst: float = 0.0
	var slowest: float = 0.0
	for kind: StringName in WALKERS:
		var walkers: Array[CombatActor] = []
		var stalled: PackedFloat32Array = PackedFloat32Array()
		var longest: PackedFloat32Array = PackedFloat32Array()
		var last: PackedVector3Array = PackedVector3Array()
		var there: Dictionary[int, float] = {}
		for i: int in range(LANES_Z.size()):
			var from_x: float = -SIDE_X if i % 2 == 0 else SIDE_X
			var a: CombatActor = EnemySpawner.spawn(_prover, kind, _ground(from_x, LANES_Z[i]) + Vector3.UP * 0.1)
			var brain: WalkBrain = WalkBrain.new()
			brain.setup(a)
			brain.goal = _ground(-from_x, LANES_Z[mini(i + i % 2, LANES_Z.size() - 1)])
			brain.pace = PACE
			a.brain = brain
			walkers.append(a)
			stalled.append(0.0)
			longest.append(0.0)
			last.append(a.global_position)
		var tick: float = 1.0 / float(Engine.physics_ticks_per_second)
		for frame: int in range(int(LIMIT_S / tick)):
			await _tree.physics_frame
			for i: int in range(walkers.size()):
				var goal: Vector3 = (walkers[i].brain as WalkBrain).goal
				var at: Vector3 = walkers[i].global_position
				if not there.has(i) and Vector2(at.x - goal.x, at.z - goal.z).length() < ARRIVED_M:
					there[i] = float(frame) * tick
				if there.has(i) or frame % int(STALL_WINDOW_S / tick) != 0 or frame == 0:
					continue
				stalled[i] = stalled[i] + STALL_WINDOW_S if at.distance_to(last[i]) < STALL_MOVED_M else 0.0
				longest[i] = maxf(longest[i], stalled[i])
				last[i] = at
			if there.size() == walkers.size():
				break
		for i: int in range(walkers.size()):
			all += 1
			arrived += 1 if there.has(i) else 0
			var foot: Vector3 = walkers[i].global_position
			if there.has(i):
				worst = maxf(worst, longest[i])
			elif i == BOULDER_LANE and Vector2(foot.x, foot.z).distance_to(BOULDER) < 2.5:
				at_boulder += 1
			var took: float = there.get(i, LIMIT_S)
			slowest = maxf(slowest, took)
			print("[WOOD] %s lane %d: %s after %.1f s, longest stand %.1f s, at %s" % [kind, i, "there" if there.has(i) else "NOT there", took, longest[i],
					str(walkers[i].global_position.round())])
			walkers[i].queue_free()
		await _prover.wait_physics(2)
	print("[WOOD] arrived %d of %d, %d held by the boulder, slowest %.1f s, longest stand %.1f s" % [arrived, all, at_boulder, slowest, worst])
	# The last lane meets one boulder of 1.7 m head on, and a body's sidestep is too short for that; so it was with the firs.
	assert_eq(arrived + at_boulder, all, "no walker is held by the trees")
	assert_true(worst <= STALL_MOST_S, "nobody stands at a trunk for long (%.1f s)" % worst)


## From 0.5 m (over the foot) to 2.2 m the seen trunk lies inside its collider, and the collider is no more than a hand wider.
func test_the_body_sits_on_the_bent_trunk() -> void:
	for i: int in range(1, 4):
		var id: String = "pine-tall-%d" % i
		var root: Node3D = (load("res://scenes/props/nature/%s.tscn" % id) as PackedScene).instantiate() as Node3D
		var node: CollisionShape3D = root.get_node("Trunk/Shape") as CollisionShape3D
		var middle: Vector2 = Vector2(node.position.x, node.position.z)
		var radius: float = (node.shape as CylinderShape3D).radius
		var out: float = 0.0
		var rings: Dictionary[int, Rect2] = {}
		for mi: MeshInstance3D in root.get_node("Lod0").find_children("*", "MeshInstance3D", true, false):
			for s: int in range(mi.mesh.get_surface_count()):
				if not mi.mesh.surface_get_material(s).resource_path.contains("bark"):
					continue
				var verts: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				for v: Vector3 in verts:
					if v.y < 0.5 or v.y > 2.2:
						continue
					var here: Vector2 = Vector2(v.x, v.z)
					out = maxf(out, here.distance_to(middle) - radius)
					var ring: int = roundi(v.y * 2.0)
					rings[ring] = rings[ring].expand(here) if rings.has(ring) else Rect2(here, Vector2.ZERO)
		assert_true(rings.size() >= 2, "%s has rings to measure" % id)
		assert_true(out < 0.04, "%s: the bark stands %.3f m out of its body" % [id, out])
		for ring: int in rings:
			var box: Rect2 = rings[ring]
			var gap: float = maxf(maxf(box.position.x - (middle.x - radius), middle.x + radius - box.end.x),
					maxf(box.position.y - (middle.y - radius), middle.y + radius - box.end.y))
			assert_true(gap < 0.12, "%s: %.3f m of air inside the body" % [id, gap])
		root.free()


## In the wood itself (turned, sized, leaning) a trunk is met from four sides, from the shin to over the head, close to its foot.
func test_a_player_meets_the_bark() -> void:
	var veg: VegetationField = _wood()
	var space: PhysicsDirectSpaceState3D = _prover.world.get_world_3d().direct_space_state
	var tried: int = 0
	var met: int = 0
	for id: String in TALL:
		var info: Dictionary = veg.species[id]
		var radius: float = info["radius"]
		for p: Vector3 in veg.positions_of(id).slice(0, 12):
			for k: int in range(4):
				var way: Vector3 = Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, TAU * float(k) / 4.0)
				for h: float in [0.4, 1.1, 1.8]:
					var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p + way * 1.0 + Vector3.UP * h, p + Vector3.UP * h, Layers.WORLD)
					var hit: Dictionary = space.intersect_ray(q)
					if hit.is_empty():
						tried += 1                                        # through the trunk: a miss
						continue
					var body: Node = hit["collider"]
					if body.name != &"Trunks":
						continue                                          # the slope comes first
					tried += 1
					met += 1
					var at: Vector3 = hit["position"]
					var from_middle: float = Vector2(at.x - p.x, at.z - p.z).length()
					assert_true(from_middle < radius * 1.14 + 0.25, "%s at %s, %.1f m up: body %.2f m from its foot" % [id, str(p), h, from_middle])
	assert_true(tried > 200, "rays at trunks (%d)" % tried)
	assert_true(float(met) >= float(tried) * 0.95, "%d of %d rays meet the trunk" % [met, tried])


## Each tall pine leans by its place, and its mesh, its far card and its body lean as one.
func test_mesh_card_and_body_lean_alike() -> void:
	var veg: VegetationField = _wood()
	var cards: Dictionary[Vector2i, Vector3] = {}
	for child: Node in veg.coarse_node.get_children():
		var far: MultiMeshInstance3D = child as MultiMeshInstance3D
		if str(far.name).begins_with("pine-tall") and str(far.name).contains("_L3_"):
			for t: Transform3D in _placed(far):
				cards[_spot(t.origin)] = t.basis.y.normalized()
	var trees: int = 0
	var leaning: int = 0
	var wrong: int = 0
	for key: Variant in veg.cells:
		var cell: Node3D = veg.cells[key]
		var body: Node = cell.get_node_or_null("Trunks")
		for id: String in TALL:
			var near: MultiMeshInstance3D = cell.get_node_or_null("%s_L0" % id) as MultiMeshInstance3D
			if near == null:
				continue
			for t: Transform3D in _placed(near):
				trees += 1
				var up: Vector3 = t.basis.y.normalized()
				var tilt: float = rad_to_deg(up.angle_to(Vector3.UP))
				leaning += 1 if tilt > 1.0 and tilt < 3.6 else 0
				var card: Vector3 = cards.get(_spot(t.origin), Vector3.ZERO)
				var held: bool = false
				for c: Node in body.get_children():
					var shape: CollisionShape3D = c as CollisionShape3D
					var from_foot: Vector3 = shape.position - t.origin
					if (from_foot - up * from_foot.dot(up)).length() < 0.06 and shape.basis.y.angle_to(up) < 0.002:
						held = true
						break
				wrong += 1 if not held or card.distance_to(up) > 0.002 else 0
	assert_true(trees > 300, "tall pines (%d)" % trees)
	assert_eq(wrong, 0, "mesh, card and body stand alike")
	assert_true(float(leaning) > float(trees) * 0.75, "%d of %d lean by 1 to 3.5 degrees" % [leaning, trees])


## No tall pine grows through a solid prop (cart, log pile, fence): the box of each prop is laid into the world and may meet no
## trunk. A box set on a trunk must be found first, or the count of none says nothing.
func test_no_tall_pine_stands_in_a_solid_prop() -> void:
	var veg: VegetationField = _wood()
	var feet: Dictionary[Vector2i, PackedVector3Array] = {}
	for id: String in TALL:
		for p: Vector3 in veg.positions_of(id):
			var key: Vector2i = Vector2i(floori(p.x), floori(p.z))
			var list: PackedVector3Array = feet.get(key, PackedVector3Array())
			list.append(p)
			feet[key] = list
	var probe: BoxShape3D = BoxShape3D.new()
	probe.size = Vector3(0.6, 1.0, 0.6)
	var on_trunk: Vector3 = veg.positions_of(TALL[1])[0]
	assert_true(_pines_in(probe, Transform3D(Basis.IDENTITY, on_trunk + Vector3.UP), feet).size() > 0, "a box on a trunk is found")
	var checked: int = 0
	var dressing: Node = PlaceLoader.current(_tree).place(&"poi_dressing")
	for cell: Node in dressing.get_children():
		var body: Node = cell.get_node_or_null("Solids")
		if body == null:
			continue
		for c: Node in body.get_children():
			var prop: CollisionShape3D = c as CollisionShape3D
			var within: PackedVector3Array = _pines_in(prop.shape, prop.global_transform, feet)
			checked += 1
			assert_true(within.is_empty(), "the solid prop at %s holds the trunk of a tall pine at %s" % [str(prop.global_position), str(within)])
	assert_true(checked > 50, "solid props (%d)" % checked)


## The feet of the tall pines whose bodies touch the shape. A trunk is bent, so its body stands a little beside its foot.
func _pines_in(shape: Shape3D, at: Transform3D, feet: Dictionary[Vector2i, PackedVector3Array]) -> PackedVector3Array:
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = at
	q.collision_mask = Layers.WORLD
	var out: PackedVector3Array = PackedVector3Array()
	for hit: Dictionary in _prover.world.get_world_3d().direct_space_state.intersect_shape(q, 64):
		var body: CollisionObject3D = hit["collider"]
		if body == null or body.name != &"Trunks":
			continue
		var index: int = hit["shape"]
		var trunk: Node3D = body.shape_owner_get_owner(body.shape_find_owner(index)) as Node3D
		var here: Vector3 = trunk.global_position
		for dx: int in range(-1, 2):
			for dz: int in range(-1, 2):
				var near: PackedVector3Array = feet.get(Vector2i(floori(here.x) + dx, floori(here.z) + dz), PackedVector3Array())
				for p: Vector3 in near:
					if Vector2(p.x - here.x, p.z - here.z).length() < 0.6:
						out.append(p)
	return out


func _wood() -> VegetationField:
	return PlaceLoader.current(_tree).place(&"poi_vegetation") as VegetationField


func _spot(at: Vector3) -> Vector2i:
	return Vector2i(roundi(at.x * 20.0), roundi(at.z * 20.0))


## The transforms of a MultiMesh, out of its buffer.
func _placed(node: MultiMeshInstance3D) -> Array[Transform3D]:
	var b: PackedFloat32Array = node.multimesh.buffer
	var out: Array[Transform3D] = []
	assert_eq(b.size(), node.multimesh.instance_count * 12, "%s: twelve numbers a tree" % node.name)
	for o: int in range(0, b.size() - 11, 12):
		out.append(Transform3D(Vector3(b[o], b[o + 4], b[o + 8]), Vector3(b[o + 1], b[o + 5], b[o + 9]), Vector3(b[o + 2], b[o + 6], b[o + 10]),
				Vector3(b[o + 3], b[o + 7], b[o + 11])))
	return out


## The firs' low boughs and dead sticks are wood too, but a walker brushes past them: only the trunk is solid.
func test_a_fir_stops_a_walker_with_its_trunk_alone() -> void:
	for i: int in range(1, 6):
		var id: String = "pine-%d" % i
		var root: Node3D = (load("res://scenes/props/nature/%s.tscn" % id) as PackedScene).instantiate() as Node3D
		var node: CollisionShape3D = root.get_node("Trunk/Shape") as CollisionShape3D
		var radius: float = (node.shape as CylinderShape3D).radius
		assert_true(radius <= 0.2, "%s: a body of %.2f m" % [id, radius])
		assert_true(Vector2(node.position.x, node.position.z).length() < 0.1, "%s: its body stands %s off its foot" % [id, node.position])
		root.free()
