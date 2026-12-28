extends TestCase
## P3-101: bodies that walk by CombatActor.go_to over open country arrive. The corners of the baked ground can lie well above or below the true
## ground; a body must not circle under one. Terrain only (the static slice world has no trees and rocks), so nothing else can hold them.

const COUNT: int = 24
const LIMIT_S: float = 60.0


## Walks to one point, nothing else.
class WalkBrain extends Brain:
	var goal: Vector3 = Vector3.ZERO
	var arrived: bool = false

	func tick(_delta: float) -> void:
		var d: Vector3 = goal - actor.global_position
		if Vector2(d.x, d.z).length() < 1.5:
			arrived = true
		if not arrived:
			actor.go_to(goal, arch.run_speed)


var _world: Node3D
var _field: HeightField


func after_each() -> void:
	if _world != null:
		_world.queue_free()
		_world = null


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, _field.height_at(x, z), z)


func test_bodies_cross_the_arrival_wood() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	Game.new_game(97)
	_field = HeightField.load_default()
	_world = (load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene).instantiate() as Node3D
	tree.root.add_child(_world)
	var map: RID = tree.root.world_3d.navigation_map
	var from: Vector3 = _ground(0.0, 490.0)
	var to: Vector3 = _ground(0.0, 400.0)
	for i: int in range(900):
		NavigationServer3D.map_force_update(map)
		await tree.physics_frame
		var probe: PackedVector3Array = NavigationServer3D.map_get_path(map, from, to, true)
		if probe.size() > 1 and Vector2(probe[probe.size() - 1].x, probe[probe.size() - 1].z).distance_to(Vector2(to.x, to.z)) < 1.5:
			break
	var walkers: Array[WalkBrain] = []
	for i: int in range(COUNT):
		var x: float = -46.0 + 4.0 * float(i)
		var a: CombatActor = EnemySpawner.spawn(_world, &"en_villager", _ground(x, 490.0) + Vector3.UP * 0.1)
		var b: WalkBrain = WalkBrain.new()
		b.setup(a)
		b.goal = _ground(-x, 400.0)
		a.brain = b
		walkers.append(b)
	for i: int in range(int(LIMIT_S * 60.0)):
		await tree.physics_frame
		if walkers.all(func(w: WalkBrain) -> bool: return w.arrived):
			break
	var there: int = 0
	var left: PackedStringArray = PackedStringArray()
	for w: WalkBrain in walkers:
		if w.arrived:
			there += 1
		else:
			var at: Vector3 = w.actor.global_position
			left.append("(%.1f, %.1f) for (%.1f, %.1f)" % [at.x, at.z, w.goal.x, w.goal.z])
	print("[NAV] crossed=%d of %d left: %s" % [there, COUNT, ", ".join(left)])
	assert_eq(there, COUNT, "every body crosses; left: %s" % ", ".join(left))


## Two floors with nothing between them. A search for a way to the other goes through all of the mesh, so it is made seldom, and
## bodies that set out in one tick do not go on searching in the same ones.
func test_a_way_that_is_not_there_is_searched_seldom() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var port: SubViewport = SubViewport.new()
	port.own_world_3d = true
	tree.root.add_child(port)
	_world = Node3D.new()
	port.add_child(_world)
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	_world.add_child(floor_body)
	for x: float in [0.0, 60.0]:
		var mesh: NavigationMesh = NavigationMesh.new()
		mesh.vertices = PackedVector3Array([Vector3(x - 20.0, 0.0, -20.0), Vector3(x + 20.0, 0.0, -20.0), Vector3(x + 20.0, 0.0, 20.0), Vector3(x - 20.0, 0.0, 20.0)])
		mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
		var region: NavigationRegion3D = NavigationRegion3D.new()
		region.navigation_mesh = mesh
		_world.add_child(region)
	for i: int in range(10):
		await tree.physics_frame
	var near: Array[int] = await _searches(tree, [Vector3(18.0, 0.0, 0.0), Vector3(18.0, 0.0, 5.0)])
	var beyond: Array[int] = await _searches(tree, [Vector3(60.0, 0.0, 0.0), Vector3(60.0, 0.0, 5.0)])
	assert_true(near[0] >= 8 and near[1] >= 8, "the mesh may change under a way that is there: %s" % str(near))
	assert_true(beyond[0] <= 3 and beyond[1] <= 3, "no way: %s" % str(beyond))
	assert_true(near[2] <= 4, "both in one tick: %d times" % near[2])
	_world = null
	port.queue_free()
	await tree.physics_frame


## Two bodies walk for three seconds: how often each searched, and how often both in the same tick.
func _searches(tree: SceneTree, goals: Array[Vector3]) -> Array[int]:
	var bodies: Array[CombatActor] = []
	for i: int in range(2):
		var a: CombatActor = EnemySpawner.spawn(_world, &"en_villager", Vector3(-15.0, 0.05, 5.0 * float(i)))
		var b: WalkBrain = WalkBrain.new()
		b.setup(a)
		b.goal = goals[i]
		a.brain = b
		bodies.append(a)
	var counts: Array[int] = [0, 0, 0]
	var was: Array[int] = [0, 0]
	for tick: int in range(180):
		await tree.physics_frame
		var both: int = 0
		for i: int in range(2):
			if bodies[i]._repath_at != was[i]:
				was[i] = bodies[i]._repath_at
				counts[i] += 1
				both += 1
		counts[2] += 1 if both == 2 else 0
	for a: CombatActor in bodies:
		a.queue_free()
	return counts
