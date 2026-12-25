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
