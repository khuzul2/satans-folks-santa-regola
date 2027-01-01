class_name ValleyGround
extends AmbushGround
## The valley's real ground (M3-27): the height field, the chunks' collision and navigation mesh (only what is streamed in has
## either), houses, trunks and rocks on Layers.WORLD, the plants MicletGround knows, the lamps and the consecrated ground.

## Consecrated ground (game-design.md 3): round the church and the rectory. E hands in AmbushRules.is_consecrated instead.
const CONSECRATED: Array[Vector2] = [Vector2(0.0, -38.0), Vector2(36.0, -44.0)]
const CONSECRATED_M: float = 30.0
## Where the built valley is: the square of MicletGround and the south road beyond it, on which the player arrives (z 470).
const BUILT: Array[Rect2] = [MicletGround.SLICE, Rect2(-58.0, 300.0, 116.0, 204.0)]
const STREAM_WAIT_MS: int = 10000           # a wave waits this long at the most for the chunks round the player
const SLOPE_MAX_DEG: float = 35.0
const GROUND_TOL_M: float = 0.12            # the first solid under the sky must be the height field itself: not a roof, floor or rock
const SKY_M: float = 40.0
const LIFT_M: float = 0.05
const BODY_RADIUS_M: float = 0.4
const BODY_FROM_M: float = 0.45
const BODY_TO_M: float = 1.8
const THICK_AT_M: float = 1.0               # a plant that covers this height at the spot is too thick to stand in
const ON_MESH_M: float = 0.45
const MESH_RISE_M: float = 1.2
const PATH_END_M: float = 1.2               # a way "ends at the player" within this over the ground
const PATH_OFF_M: float = 3.0               # a player farther than this from the mesh has no way to him
const DETOUR_MAX: float = 2.2               # ...and it is at most this many times the straight way
const DETOUR_SLACK_M: float = 3.0           # (short ways: a step round a trunk is no detour)
const ENOUGH_SPOTS: int = 10
const LOST_SEARCHES: int = 16               # a path search that fails goes through the whole valley (3 to 5 ms): this many, then it gives up
const RESCUE_EVERY_TICKS: int = 40
const VIEW_MARGIN_M: float = 0.5

static var _plants: MicletGround            # read once: a second of parsing, on a worker

var consecrated: Callable = Callable()      # (Vector2 xz) -> bool
var lamp_lit_min: float                     # this much lamp light (0..1) and a spot is lit (NightTuning)
var stand_in: Node3D                        # whose world is asked when no wave's director is bound (a single spot: Rites' demon)
var _shape: CapsuleShape3D
var _asked_to: Vector3 = Vector3.INF
var _asked_frame: int = -1
var _near_to: Vector3
var _asked_ready_ms: int = -1               # when it was first asked for


## `p_consecrated`: (xz: Vector2) -> bool; without it, 30 m round the church and the rectory.
func _init(p_consecrated: Callable = Callable()) -> void:
	consecrated = p_consecrated
	lamp_lit_min = (load(NightTuning.PATH) as NightTuning).lamp_lit_min
	_shape = CapsuleShape3D.new()
	_shape.radius = BODY_RADIUS_M
	_shape.height = BODY_TO_M - BODY_FROM_M
	prepare()


## Starts reading the plants; a caller that knows an ambush is coming may call it early.
static func prepare() -> void:
	if _plants == null:
		_plants = MicletGround.new()
		_plants.field = HeightField.shared()
		_plants.read_cover_async()


## The plants are read, and the chunks round the player stand: where none is streamed in yet (after a load or a jump) there is no ground.
func ready() -> bool:
	if _plants == null or not _plants.cover_ready():
		return false
	if _asked_ready_ms < 0:
		_asked_ready_ms = Time.get_ticks_msec()
	var streamer: WorldStreamer = WorldStreamer.current()
	return streamer == null or streamer.is_settled() or Time.get_ticks_msec() - _asked_ready_ms >= STREAM_WAIT_MS


static func is_built(xz: Vector2) -> bool:
	for r: Rect2 in BUILT:
		if r.has_point(xz):
			return true
	return false


## Waits for the reading `prepare` started (the valley is being left).
static func finish_reading() -> void:
	if _plants != null:
		_plants.finish()


static func is_holy(xz: Vector2) -> bool:
	for c: Vector2 in CONSECRATED:
		if xz.distance_to(c) <= CONSECRATED_M:
			return true
	return false


func _holy(xz: Vector2) -> bool:
	if consecrated.is_valid():
		var answer: bool = consecrated.call(xz)
		return answer
	return is_holy(xz)


func holds(p: Vector3) -> bool:
	var xz: Vector2 = Vector2(p.x, p.z)
	if not is_built(xz) or _holy(xz):
		return false
	var field: HeightField = HeightField.shared()
	return field != null and not field.is_hole_at(p.x, p.z)


func clamp_to(p: Vector3) -> Vector3:
	var x: float = p.x
	var z: float = p.z
	var nearest: float = INF
	for r: Rect2 in BUILT:
		var inside: Vector2 = Vector2(clampf(p.x, r.position.x, r.end.x - 0.01), clampf(p.z, r.position.y, r.end.y - 0.01))
		var off_m: float = inside.distance_to(Vector2(p.x, p.z))
		if off_m < nearest:
			nearest = off_m
			x = inside.x
			z = inside.y
	for c: Vector2 in CONSECRATED:
		var off: Vector2 = Vector2(x, z) - c
		if off.length() <= CONSECRATED_M and _holy(Vector2(x, z)):
			var out: Vector2 = c + (off.normalized() if off.length() > 0.01 else Vector2.DOWN) * (CONSECRATED_M + 0.5)
			x = out.x
			z = out.y
	return Vector3(x, height(x, z), z)


static func height(x: float, z: float) -> float:
	return HeightField.shared().height_at(x, z)


## Steepness of the ground at a point, in degrees.
static func slope_deg(x: float, z: float) -> float:
	var dx: float = height(x + 1.0, z) - height(x - 1.0, z)
	var dz: float = height(x, z + 1.0) - height(x, z - 1.0)
	return rad_to_deg(atan(Vector2(dx, dz).length() * 0.5))


func ground_at(space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3:
	if not holds(p) or slope_deg(p.x, p.z) > SLOPE_MAX_DEG:
		return Vector3.INF
	var h: float = height(p.x, p.z)
	# the first solid from the sky down: the land itself, or else a roof, a floor, a rock or the deck of a bridge
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(p.x, h + SKY_M, p.z), Vector3(p.x, h - 1.0, p.z), Layers.WORLD)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return Vector3.INF                              # the chunk is not streamed in
	var found: Vector3 = hit["position"]
	if absf(found.y - h) > GROUND_TOL_M:
		return Vector3.INF
	var at: Vector3 = Vector3(p.x, found.y + LIFT_M, p.z)
	if not _on_mesh(at) or _solid(space, at) or _thick(at):
		return Vector3.INF
	return at


func _map() -> RID:
	var world: Node3D = director.arena if director != null else stand_in
	return world.get_world_3d().navigation_map


## Asked of the regions over the spot alone: the map's own closest point goes through every polygon of the valley (2 ms).
func _on_mesh(at: Vector3) -> bool:
	for region: RID in NavigationServer3D.map_get_regions(_map()):
		var box: AABB = NavigationServer3D.region_get_bounds(region)
		if at.x < box.position.x - ON_MESH_M or at.x > box.end.x + ON_MESH_M or at.z < box.position.z - ON_MESH_M or at.z > box.end.z + ON_MESH_M:
			continue
		var near: Vector3 = NavigationServer3D.region_get_closest_point(region, at)
		if Vector2(near.x - at.x, near.z - at.z).length() <= ON_MESH_M and absf(near.y - at.y) <= MESH_RISE_M:
			return true
	return false


## A trunk, a rock, a wall or a fence where the body would be.
func _solid(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.collision_mask = Layers.WORLD | Layers.PIT | Layers.WATER
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (BODY_FROM_M + BODY_TO_M) * 0.5)
	return not space.intersect_shape(q, 1).is_empty()


func _thick(at: Vector3) -> bool:
	_plants.finish()
	return _plants.thick_at(at, THICK_AT_M)


## Far gates lie spawn_min_m to spawn_max_m (25 to 40) out, on the director's origin side when it has one.
func far_point(u: float, centre: Vector3, rng: RandomNumberGenerator) -> Vector3:
	var ang: float = u * TAU
	if director.origin != Vector3.INF:
		var to: Vector3 = director.origin - centre
		ang = atan2(to.x, to.z) + (u - 0.5) * 2.0 * WaveDirector.ORIGIN_CONE_RAD
	var p: Vector3 = centre + Vector3(sin(ang), 0.0, cos(ang)) * rng.randf_range(director.tuning.spawn_min_m, director.tuning.spawn_max_m)
	p.y = height(p.x, p.z)
	return p


## A path on the navigation mesh that ends at `to` and is not much longer than the straight way.
func open_to(_space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var map: RID = _map()
	if not to.is_equal_approx(_asked_to) or Engine.get_physics_frames() != _asked_frame:
		_asked_to = to                                  # many ways are asked to the same place in one tick: found once
		_asked_frame = Engine.get_physics_frames()
		_near_to = NavigationServer3D.map_get_closest_point(map, to)
	var goal: Vector3 = _near_to
	if goal.distance_to(to) > PATH_OFF_M:
		return false
	var straight: float = from.distance_to(goal)
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, from, goal, true)
	if path.is_empty():
		return false
	var start: Vector3 = path[0]
	var end: Vector3 = path[path.size() - 1]
	if Vector2(start.x - from.x, start.z - from.z).length() > PATH_END_M or Vector2(end.x - goal.x, end.z - goal.z).length() > PATH_END_M \
			or absf(end.y - goal.y) > MESH_RISE_M:
		return false
	var length: float = 0.0
	for i: int in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length <= maxf(straight * DETOUR_MAX, straight + DETOUR_SLACK_M)


## Lit by the light that really falls there (the sampler the village's eyes use): a lamp's whole range, through walls and at any
## brightness, refused nearly every spot round the inn and the square.
func lit(p: Vector3) -> bool:
	return LightProbeSampler.lamps_at(p, director.arena) >= lamp_lit_min


func shade_lit(_tree: SceneTree, p: Vector3, player: Player, tuning: AmbushTuning, ignore_held: bool) -> bool:
	if lit(p):
		return true
	return not ignore_held and AmbushLight.near_held_flame(player, p, tuning.shade_flame_hold_m, tuning.shade_flame_cone_deg, tuning.shade_flame_back_m)


func lamp_shy(_tree: SceneTree, p: Vector3, _tuning: AmbushTuning) -> bool:
	return lit(p)


## Open ground that follows the slope: a horizontal ray would run into the hill itself.
func clear_round(space: PhysicsDirectSpaceState3D, p: Vector3, radius_m: float) -> bool:
	for h: float in [0.5, 1.2]:
		for i: int in range(8):
			var a: float = TAU * float(i) / 8.0
			var to: Vector3 = p + Vector3(cos(a) * radius_m, 0.0, sin(a) * radius_m)
			to.y = height(to.x, to.z) + h
			var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p + Vector3(0.0, h, 0.0), to, Layers.WORLD)
			if not space.intersect_ray(q).is_empty():
				return false
	return true


## Dark, joined to its gate, and out of the player's sight; round a gate that is itself in plain view (the first grave) a spot may be too.
func takes(space: PhysicsDirectSpaceState3D, p: Vector3, gate: Vector3) -> bool:
	if lit(p) or not open_to(space, p, gate):
		return false
	return unseen(space, p) or not unseen(space, gate)


func lost_searches() -> int:
	return LOST_SEARCHES


## Never in the player's view nearer than he sees into the wave's mist.
func unseen(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var player: Player = director.player
	return p.distance_to(player.global_position) >= director.mist_sight_m() + VIEW_MARGIN_M or out_of_view(space, p)


## The far gates of every type, the Revived's too: its own spawn range is its ring's.
func gate_range(_type: AmbushType, t: AmbushTuning) -> Vector2:
	return Vector2(t.spawn_min_m, t.spawn_max_m)


func enough_spots() -> int:
	return ENOUGH_SPOTS


func lit_as_last_resort() -> bool:
	return false


func makes_do() -> bool:
	return false


func looming(p: Vector3, centre: Vector3, rise_m: float) -> Vector3:
	var out: Vector3 = clamp_to(p)
	out.y = maxf(out.y, centre.y) + rise_m
	return out


func stranded_every_ticks() -> int:
	return RESCUE_EVERY_TICKS


func gates_stand() -> bool:
	return false
