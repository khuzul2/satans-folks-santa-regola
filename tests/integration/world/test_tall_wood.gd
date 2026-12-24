extends TestCase
## The wood on the arrival road (MOOD-10): the bodies of the bent trunks sit on what is seen, and people, brigands and wolves walk
## through the dense wood on the navigation mesh, which knows the ground but not the trunks.

const WALKERS: Array[StringName] = [&"en_brigand", &"en_villager", &"en_wolf"]
const LANES_Z: Array[float] = [240.0, 270.0, 300.0, 330.0, 360.0, 390.0, 420.0, 450.0]
const SIDE_X: float = 52.0
const PACE: float = 2.6
const ARRIVED_M: float = 1.5
const LIMIT_S: float = 100.0
const STALL_WINDOW_S: float = 1.0
const STALL_MOVED_M: float = 0.4
const STALL_MOST_S: float = 5.0

var _prover: TerrainProver
var _tree: SceneTree


## Walks along the navigation mesh's own way to one point and does nothing else. It counts a corner as passed by its distance on
## the plan: CombatActor.go_to asks the NavigationAgent3D, which measures it in space and never passes one that lies over or under the
## ground (the mesh follows the ground only to about a metre), wood or no wood.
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
			ready = ready and not way.is_empty() and way[way.size() - 1].distance_to(_ground(SIDE_X, z)) < 2.0
		if ready:
			return
	assert_true(false, "the navigation map is ready")


## Each kind of walker crosses the wood in every lane, one half of them the other way, slanting to the next lane.
func test_walkers_cross_the_wood() -> void:
	await _nav_ready()
	var veg: VegetationField = PlaceLoader.current(_tree).place(&"poi_vegetation") as VegetationField
	var arrived: int = 0
	var at_rock: int = 0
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
			elif _nearest(veg, "rock", foot) < 2.5 and _nearest(veg, "pine", foot) > 1.5 and _nearest(veg, "dead-tree", foot) > 1.5:
				at_rock += 1
			var took: float = there.get(i, LIMIT_S)
			slowest = maxf(slowest, took)
			print("[WOOD] %s lane %d: %s after %.1f s, longest stand %.1f s, at %s" % [kind, i, "there" if there.has(i) else "NOT there", took, longest[i],
					str(walkers[i].global_position.round())])
			walkers[i].queue_free()
		await _prover.wait_physics(2)
	print("[WOOD] arrived %d of %d, %d held by a rock, slowest %.1f s, longest stand %.1f s" % [arrived, all, at_rock, slowest, worst])
	# One lane meets a boulder of 1.7 m head on, and a body's sidestep is too short for that. It did before the pines too: no trunk's matter.
	assert_eq(arrived + at_rock, all, "no walker is held by the trees")
	assert_true(at_rock <= WALKERS.size(), "a rock holds the walkers of one lane at most (%d)" % at_rock)
	assert_true(worst <= STALL_MOST_S, "nobody stands at a trunk for long (%.1f s)" % worst)


func _nearest(veg: VegetationField, prefix: String, at: Vector3) -> float:
	var best: float = INF
	for p: Vector3 in veg.positions_of(prefix):
		best = minf(best, Vector2(p.x - at.x, p.z - at.z).length())
	return best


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
	var loader: PlaceLoader = PlaceLoader.current(_tree)
	var veg: VegetationField = loader.place(&"poi_vegetation") as VegetationField
	var space: PhysicsDirectSpaceState3D = _prover.world.get_world_3d().direct_space_state
	var tried: int = 0
	for id: String in ["pine-tall-1", "pine-tall-2", "pine-tall-3"]:
		var info: Dictionary = veg.species[id]
		var radius: float = info["radius"]
		for p: Vector3 in veg.positions_of(id).slice(0, 12):
			for k: int in range(4):
				var way: Vector3 = Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, TAU * float(k) / 4.0)
				for h: float in [0.4, 1.1, 1.8]:
					var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p + way * 1.0 + Vector3.UP * h, p + Vector3.UP * h, Layers.WORLD)
					var hit: Dictionary = space.intersect_ray(q)
					if hit.is_empty():
						continue
					var body: Node = hit["collider"]
					if body.name != &"Trunks":
						continue                                          # begins inside a neighbour, or the slope comes first
					var at: Vector3 = hit["position"]
					tried += 1
					var from_middle: float = Vector2(at.x - p.x, at.z - p.z).length()
					assert_true(from_middle < radius * 1.14 + 0.25, "%s at %s, %.1f m up: body %.2f m from its foot" % [id, str(p), h, from_middle])
	assert_true(tried > 200, "trunks met (%d)" % tried)
