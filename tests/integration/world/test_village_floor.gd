extends TestCase
## The terrain has a hole in the churchyard for the crypt stair (holes.json), and no stair is under it yet. Until then something must
## cover it: nobody may fall through the yard, and there is ground everywhere in the village.

const MAIN: String = "res://scenes/main.tscn"
const YARD: Rect2 = Rect2(-12.5, -48.0, 25.0, 22.0)          # inside the iron fence, world metres
const VILLAGE: Rect2 = Rect2(-60.0, -60.0, 120.0, 120.0)
const WALK: Array[Vector2] = [Vector2(9.0, -34.0), Vector2(9.0, -28.0), Vector2(8.2, -29.6), Vector2(9.8, -26.6), Vector2(8.2, -26.6), Vector2(9.0, -33.0)]
const WALK_FRAMES: int = 420
## The earth over the hole, and how far round its edge the floor is measured.
const COVER: Rect2 = Rect2(6.75, -31.25, 4.5, 6.27)
const ROUND_IT: float = 0.6
const LEDGE: float = 0.06              # what a foot does not notice
const PROP: float = 0.3                # higher than this it is a wall or a stone, not the floor
const FENCE_Z: float = -26.0           # the iron fence stands on a foot of its own, 0.2 m high
const FENCE_HALF: float = 0.45
## The people of a burial stand here (world metres; BURIAL_PLACE in tools/world/author_village.gd and author_dressing.py).
const BURIAL: Rect2 = Rect2(-12.5, -37.5, 5.0, 5.0)
const YARD_ORIGIN: Vector2 = Vector2(0.0, -38.0)
const BODY: float = 0.35
const TALL: float = 1.8
const MOUND_HALF: float = 1.0          # half a grave mound's length: it must not reach in either
const LAID: String = "res://content_src/world/out/dressing.json"
const FALL: float = 0.6
const ARRIVED: float = 0.4

var _tree: SceneTree
var _main: GameMain
var _port: SubViewport
var _p: Player
var _field: HeightField


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_field = HeightField.shared()
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_port.add_child(_main)
	for i: int in range(3000):
		if _main.is_ready_to_play:
			break
		await _tree.physics_frame
	_p = _main.player


func after_each() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		_p = null
		for i: int in range(3):
			await _tree.physics_frame


func test_the_player_walks_over_the_place_of_the_crypt_stair() -> void:
	var start: Vector2 = WALK[0]
	_p.velocity = Vector3.ZERO
	_p.global_position = Vector3(start.x, _field.height_at(start.x, start.y) + 0.1, start.y)
	for i: int in range(20):
		await _tree.physics_frame
	for to: Vector2 in WALK:
		for f: int in range(WALK_FRAMES):
			var d: Vector2 = to - Vector2(_p.global_position.x, _p.global_position.z)
			if d.length() < ARRIVED:
				break
			_p.rotation.y = atan2(-d.x, -d.y)
			_p.head.rotation.x = 0.0
			_p.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
			await _tree.physics_frame
			var ground: float = _field.height_at(_p.global_position.x, _p.global_position.z)
			if _p.global_position.y < ground - FALL:
				assert_true(false, "the player falls through the churchyard at %s" % str(_p.global_position))
				return
		var left: float = to.distance_to(Vector2(_p.global_position.x, _p.global_position.z))
		assert_true(left < ARRIVED * 3.0, "the player reaches (%.1f, %.1f), %.1f m short" % [to.x, to.y, left])
	_p.feed(PlayerCommand.new())


func _check_floor(area: Rect2, step: float, label: String) -> void:
	var space: PhysicsDirectSpaceState3D = _p.get_world_3d().direct_space_state
	var missing: PackedStringArray = PackedStringArray()
	var x: float = area.position.x
	while x <= area.end.x:
		var z: float = area.position.y
		while z <= area.end.y:
			var ground: float = _field.height_at(x, z)
			var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(x, ground + 0.6, z), Vector3(x, ground - 0.3, z), Layers.WORLD)
			query.hit_from_inside = true
			if space.intersect_ray(query).is_empty():
				missing.append("(%.1f, %.1f)" % [x, z])
			z += step
		x += step
	assert_true(missing.is_empty(), "%s: no ground at %d places: %s" % [label, missing.size(), ", ".join(missing.slice(0, 12))])


## The cover ends where the ground falls away behind the fence: no ledge for a foot, an enemy or a falling body.
func test_no_ledge_round_the_cover() -> void:
	var space: PhysicsDirectSpaceState3D = _p.get_world_3d().direct_space_state
	var strip: Rect2 = COVER.grow(ROUND_IT)
	var worst: float = 0.0
	var where: Vector2 = Vector2.ZERO
	var x: float = strip.position.x
	while x <= strip.end.x:
		var z: float = strip.position.y
		while z <= strip.end.y:
			if absf(z - FENCE_Z) > FENCE_HALF and not COVER.grow(-ROUND_IT).has_point(Vector2(x, z)):
				var ground: float = _field.height_at(x, z)
				var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(x, ground + 1.5, z), Vector3(x, ground - 0.3, z), Layers.WORLD)
				var hit: Dictionary = space.intersect_ray(query)
				if not hit.is_empty():
					var at: Vector3 = hit["position"]
					var body: Node = hit["collider"]
					var of_the_yard: bool = String(body.get_path()).contains("poi_church")
					if of_the_yard and at.y - ground > worst and at.y - ground < PROP:
						worst = at.y - ground
						where = Vector2(x, z)
			z += 0.05
		x += 0.25
	assert_true(worst <= LEDGE, "a ledge of %.3f m at (%.2f, %.2f)" % [worst, where.x, where.y])


func test_there_is_ground_everywhere() -> void:
	_check_floor(YARD, 0.5, "the churchyard")
	_check_floor(VILLAGE, 1.0, "the village")


## The place where the people of a burial stand is empty: a body stands everywhere on it, and nothing lies on it or reaches in.
func test_the_burial_place_is_empty() -> void:
	var space: PhysicsDirectSpaceState3D = _p.get_world_3d().direct_space_state
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = BODY
	capsule.height = TALL
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = Layers.WORLD
	var x: float = BURIAL.position.x + BODY
	while x <= BURIAL.end.x - BODY:
		var z: float = BURIAL.position.y + BODY
		while z <= BURIAL.end.y - BODY:
			query.transform = Transform3D(Basis.IDENTITY, Vector3(x, _field.height_at(x, z) + 0.12 + TALL * 0.5, z))
			for hit: Dictionary in space.intersect_shape(query, 4):
				var body: Node = hit["collider"]
				assert_true(false, "one can stand at (%.1f, %.1f): %s" % [x, z, body.get_path()])
			z += 0.35
		x += 0.35
	var laid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAID))
	var meshes: Array = JsonUtil.get_array(laid, "meshes")
	var seen: int = 0
	for entry: Variant in JsonUtil.get_array(laid, "groups"):
		var group: Dictionary = entry
		var poi: String = JsonUtil.get_string(group, "poi")
		if poi != "" and poi != "poi_church":
			continue
		for item: Variant in JsonUtil.get_array(group, "items"):
			var it: Array = item
			if JsonUtil.to_float(it[3]) >= 2.0:                # ivy high on the wall is in nobody's way
				continue
			seen += 1
			var mesh: Dictionary = meshes[int(JsonUtil.to_float(it[0]))]
			var path: String = JsonUtil.get_string(mesh, "path")
			var at: Vector2 = Vector2(JsonUtil.to_float(it[1]), JsonUtil.to_float(it[2])) + (YARD_ORIGIN if poi != "" else Vector2.ZERO)
			var yaw: float = deg_to_rad(JsonUtil.to_float(it[4]))
			var along: Vector2 = Vector2(sin(yaw), cos(yaw)) * (MOUND_HALF if path.contains("grave_mound") else 0.0)
			for step: float in [-1.0, 0.0, 1.0]:
				assert_false(BURIAL.has_point(at + along * step), "%s lies at (%.1f, %.1f)" % [path.get_file(), at.x, at.y])
	assert_true(seen > 50, "the dressing was read (%d)" % seen)
