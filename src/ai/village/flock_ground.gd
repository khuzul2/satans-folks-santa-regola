class_name FlockGround
extends RefCounted
## Where a goat or sheep may stand: on the navigation ground, nothing solid at its body, no roof over it. Each cell of the ground is
## asked once, when an animal first comes by, and remembered; at most `cells_per_tick` new ones a tick.

const NAV_FAR_M: float = 3.0
const AGAIN_TICKS: int = 300
const NAV_OFF_M: float = 0.3                # the cell's middle this near the navigation mesh, seen from above, is on it
const FLOOR_UP_M: float = 1.2
const FLOOR_DOWN_M: float = 1.5
const BODY_UP_M: float = 0.55
const STEP_UP_M: float = 0.15               # without the mesh, a floor this far over the terrain is a thing's top

var asked: int = 0
var body_up_m: float = BODY_UP_M            # the height at which something solid is looked for
var mesh_needed: bool = true                # off: any open floor will do, on the walking mesh or not (the village's birds)

var _tuning: VillageFlockTuning
var _host: Node3D
var _cells: Dictionary[Vector2i, float] = {}     # floor height, or INF: no standing there
var _left: int = 0
var _until: Dictionary[Vector2i, int] = {}       # "no mesh here" is asked again after this tick: it may not have been loaded
var _off_mesh: Dictionary[Vector2i, int] = {}    # "off the mesh" holds for this state of the map only: it is built in pieces
var _far: bool = false
var _off: bool = false
var _loaded: bool = false                        # the world around has been streamed in once
var _ray: PhysicsRayQueryParameters3D
var _shape: PhysicsShapeQueryParameters3D


func _init(host: Node3D, tuning: VillageFlockTuning) -> void:
	_host = host
	_tuning = tuning
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = Layers.WORLD
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = tuning.clear_radius_m
	_shape = PhysicsShapeQueryParameters3D.new()
	_shape.shape = ball
	_shape.collision_mask = Layers.WORLD | Layers.DOOR | Layers.PIT


## Solid things are looked for in an upright drum of the clear radius, `tall` high about body_up_m, and not in a ball: a small
## body may stand anywhere in its cell.
func use_drum(tall: float) -> void:
	var drum: CylinderShape3D = CylinderShape3D.new()
	drum.radius = _tuning.clear_radius_m
	drum.height = tall
	_shape.shape = drum


func begin_tick() -> void:
	_left = _tuning.cells_per_tick


## The floor height at `at` where one may stand, INF where one may not, NAN where it is not known yet.
func height(at: Vector3, now: bool = false) -> float:
	var cell: Vector2i = Vector2i(floori(at.x / _tuning.cell_m), floori(at.z / _tuning.cell_m))
	if _cells.has(cell) and not (_until.has(cell) and Engine.get_physics_frames() > _until[cell]) \
			and not (_off_mesh.has(cell) and _off_mesh[cell] != NavigationServer3D.map_get_iteration_id(_host.get_world_3d().navigation_map)):
		return _cells[cell]
	if _left <= 0 and not now:
		return NAN
	_left -= 1
	_far = false
	_off = false
	var y: float = _ask((float(cell.x) + 0.5) * _tuning.cell_m, (float(cell.y) + 0.5) * _tuning.cell_m)
	if not is_nan(y):
		_cells[cell] = y
		if _far:
			_until[cell] = Engine.get_physics_frames() + AGAIN_TICKS
		else:
			_until.erase(cell)
		if _off:
			_off_mesh[cell] = NavigationServer3D.map_get_iteration_id(_host.get_world_3d().navigation_map)
		else:
			_off_mesh.erase(cell)
	return y


func stands(at: Vector3, now: bool = false) -> bool:
	return is_finite(height(at, now))


## The point nearest to `at` where one may stand, at the floor's height; INF when there is none within `reach`.
func nearest(at: Vector3, reach: float) -> Vector3:
	var step: float = _tuning.cell_m
	var rings: int = ceili(reach / step)
	for ring: int in range(rings + 1):
		var n: int = maxi(1, ring * 8)
		for k: int in range(n):
			var a: float = TAU * float(k) / float(n)
			var p: Vector3 = at + Vector3(cos(a), 0.0, sin(a)) * (float(ring) * step)
			var y: float = height(p, true)
			if is_nan(y):
				return Vector3.INF                     # the ground is not there yet: another time
			if is_finite(y):
				return Vector3(p.x, y, p.z)
	return Vector3.INF


func _ask(x: float, z: float) -> float:
	if not _loaded:                             # asked while chunks still come in, a cell would be held blocked for good
		var streamer: WorldStreamer = WorldStreamer.current()
		if streamer != null and not streamer.is_settled():
			return NAN
		_loaded = true                          # once: chunks streamed later freeze nobody
	var world: World3D = _host.get_world_3d()
	asked += 1
	var on: Vector3 = Vector3(x, HeightField.shared().height_at(x, z), z)
	if mesh_needed:
		var map: RID = world.navigation_map
		if NavigationServer3D.map_get_iteration_id(map) == 0:
			return NAN
		var at: Vector3 = on
		on = NavigationServer3D.map_get_closest_point(map, at)
		var off: float = Vector2(on.x - x, on.z - z).length()
		if off > NAV_FAR_M:
			if on == Vector3.ZERO:
				return NAN                          # an empty map: the ground is not there yet
			_far = true                             # no mesh anywhere near: not loaded yet, or deep inside a solid
			_off = true
			return INF
		if off > NAV_OFF_M:
			_off = true
			return INF
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	_ray.from = Vector3(x, on.y + FLOOR_UP_M, z)
	_ray.to = Vector3(x, on.y - FLOOR_DOWN_M, z)
	var hit: Dictionary = space.intersect_ray(_ray)
	if hit.is_empty():
		return NAN
	var point: Vector3 = hit["position"]
	if not mesh_needed and point.y > on.y + STEP_UP_M:
		return INF                                 # the top of something, not the floor
	_shape.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * body_up_m)
	if not space.intersect_shape(_shape, 1).is_empty():
		return INF
	var r: float = _tuning.clear_radius_m
	for off_at: Vector3 in [Vector3.ZERO, Vector3(r, 0.0, r), Vector3(-r, 0.0, r), Vector3(r, 0.0, -r), Vector3(-r, 0.0, -r)]:
		_ray.from = point + off_at + Vector3.UP * BODY_UP_M
		_ray.to = point + off_at + Vector3.UP * _tuning.roof_m
		if not space.intersect_ray(_ray).is_empty():
			return INF                             # no eave over any of the cell
	return point.y
