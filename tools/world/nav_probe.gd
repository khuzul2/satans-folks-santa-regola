class_name NavProbe
extends RefCounted
## Questions the place and route tools (and their tests) put to the instanced world: does a body fit, is a point on the
## baked ground, can it be walked to.

const BODY_RADIUS: float = 0.32      # half the width of the bodies that walk the village (en_villager, en_watchman)
const BODY_BOTTOM: float = 0.15      # the capsule's lowest point over the ground
const BODY_TOP: float = 1.2
const STEP_UP_M: float = 0.35
const ON_MESH_M: float = 0.2
const ARRIVE_M: float = 0.4

var map: RID
var space: PhysicsDirectSpaceState3D
var field: HeightField
var _terrain: Array[RID] = []


func _init(world: Node3D, ground: HeightField) -> void:
	field = ground
	map = world.get_world_3d().navigation_map
	space = world.get_world_3d().direct_space_state
	var chunks: Node = world.get_node("Chunks")
	for n: Node in chunks.find_children("*", "StaticBody3D", true, false):
		_terrain.append((n as StaticBody3D).get_rid())


## Waits until the navigation server has taken in the regions and links (without the worker thread, so that the answer
## does not depend on how fast the frames run).
func settle(tree: SceneTree) -> void:
	NavigationServer3D.map_set_use_async_iterations(map, false)
	for i: int in range(20):
		NavigationServer3D.map_force_update(map)
		await tree.physics_frame


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, field.height_at(x, z), z)


## The floor under a point indoors: the first solid under 1.5 m over the terrain, else the terrain.
func floor_at(x: float, z: float) -> Vector3:
	var at: Vector3 = ground(x, z)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at, Layers.WORLD, _terrain)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return at
	var point: Vector3 = hit["position"]
	return point


## Where the feet are at a point of a route: on a floor or door step a little over the terrain, else on the terrain.
func footing(x: float, z: float) -> Vector3:
	var floor_point: Vector3 = floor_at(x, z)
	var at: Vector3 = ground(x, z)
	return floor_point if floor_point.y - at.y <= STEP_UP_M else at


## The name of a solid a standing body at `at` (feet) would be inside, or "".
func solid_at(at: Vector3) -> String:
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS
	capsule.height = BODY_TOP - BODY_BOTTOM
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = Layers.WORLD
	query.exclude = _terrain
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (BODY_BOTTOM + BODY_TOP) * 0.5)
	for hit: Dictionary in space.intersect_shape(query, 4):
		var body: Node = hit["collider"]
		return str(body.get_path())
	return ""


## Every solid a standing body meets on the straight way from `a` to `b`, sampled every 0.1 m; "" when the way is free.
func solid_between(a: Vector3, b: Vector3) -> String:
	var steps: int = maxi(1, ceili(a.distance_to(b) / 0.1))
	for i: int in range(steps + 1):
		var p: Vector3 = a.lerp(b, float(i) / float(steps))
		var found: String = solid_at(p)
		if found != "":
			return "%s at %s" % [found, p]
	return ""


func on_mesh(at: Vector3) -> bool:
	var near: Vector3 = NavigationServer3D.map_get_closest_point(map, at)
	return Vector2(near.x - at.x, near.z - at.z).length() <= ON_MESH_M and absf(near.y - at.y) < 1.2


## The path with no limit on the polygons searched: the default (4096, also the NavigationAgent3D's) ends a long search
## part way in the woods.
static func whole_path(on_map: RID, from: Vector3, to: Vector3) -> PackedVector3Array:
	var query: NavigationPathQueryParameters3D = NavigationPathQueryParameters3D.new()
	query.map = on_map
	query.start_position = from
	query.target_position = to
	query.path_search_max_polygons = 0
	var result: NavigationPathQueryResult3D = NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(query, result)
	return result.path


## The mesh path from `from` to `to`, empty when it does not get there.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var points: PackedVector3Array = whole_path(map, from, to)
	if points.size() < 2:
		return PackedVector3Array()
	var last: Vector3 = points[points.size() - 1]
	if Vector2(last.x - to.x, last.z - to.z).length() > ARRIVE_M:
		return PackedVector3Array()
	return points
