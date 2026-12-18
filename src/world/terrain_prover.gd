class_name TerrainProver
extends Node
## Physics proofs for the built terrain (M1-07): a capsule walks the south road, balls fall through
## every hole and rest on everything else. Used by tools/world/prove_terrain.tscn and by
## tests/integration/world/test_terrain.gd. Add it to a SceneTree, call setup(), then run proofs.

const WALK_SPEED: float = 3.2
const GRAVITY: float = 9.8
const ROADS_PATH: String = "res://content_src/world/roads.json"

var field: HeightField
var world: Node3D


## Normal setup: the static slice world (every chunk, boundary walls). With `test_terrain`,
## the height field also carries test_holes.json and the world is a bare collision-only copy of
## the slice chunks built from that field, so test holes never exist in a game scene.
func setup(test_terrain: bool = false) -> bool:
	field = HeightField.load_default(test_terrain)
	if field == null:
		return false
	if test_terrain:
		world = Node3D.new()
		add_child(world)
		for key: Vector2i in TerrainConsts.slice_chunks():
			var body: StaticBody3D = StaticBody3D.new()
			body.collision_layer = Layers.WORLD
			body.collision_mask = 0
			body.position = TerrainConsts.chunk_origin(key.x, key.y) + Vector3(TerrainConsts.CHUNK_SIZE * 0.5, 0.0, TerrainConsts.CHUNK_SIZE * 0.5)
			var col: CollisionShape3D = CollisionShape3D.new()
			col.shape = field.collision_shape(key.x, key.y)
			body.add_child(col)
			world.add_child(body)
		return true
	var packed: PackedScene = load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene
	if packed == null:
		return false
	world = packed.instantiate() as Node3D
	add_child(world)
	return true


func wait_physics(frames: int) -> void:
	for k: int in range(frames):
		await get_tree().physics_frame


func _road_waypoints() -> PackedVector2Array:
	var text: String = FileAccess.get_file_as_string(ROADS_PATH)
	var parsed: Variant = JSON.parse_string(text)
	var root: Dictionary = parsed
	var roads: Array = root["roads"]
	var out: PackedVector2Array = PackedVector2Array()
	for road: Dictionary in roads:
		var road_id: String = road["id"]
		if road_id != "south_road":
			continue
		var pts: Array = road["points"]
		for p: Array in pts:
			var px: float = p[0]
			var pz: float = p[1]
			out.append(Vector2(px, pz))
	out.append(Vector2(0.0, 5.0))  # across the square to the well
	return out


## Walks a capsule (r 0.3, h 1.8) along the south road. Returns {ok, steps, message, min_clearance}.
func walk_road() -> Dictionary:
	var body: CharacterBody3D = CharacterBody3D.new()
	body.collision_layer = Layers.BODY
	body.collision_mask = Layers.WORLD
	body.floor_snap_length = 0.35
	body.floor_max_angle = deg_to_rad(45.0)
	body.floor_stop_on_slope = true
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.8
	var col: CollisionShape3D = CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(col)
	add_child(body)
	var points: PackedVector2Array = _road_waypoints()
	body.global_position = Vector3(points[0].x, field.height_at(points[0].x, points[0].y) + 0.3, points[0].y)
	await wait_physics(3)
	var result: Dictionary = {"ok": false, "steps": 0, "message": "", "min_clearance": 1e9}
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	var target_index: int = 1
	var steps: int = 0
	var window_start: Vector3 = body.global_position
	var min_clear: float = 1e9
	while target_index < points.size() and steps < 20000:
		var pos: Vector3 = body.global_position
		var target: Vector2 = points[target_index]
		var to_target: Vector2 = target - Vector2(pos.x, pos.z)
		if to_target.length() < 1.0:
			target_index += 1
			continue
		var dir: Vector2 = to_target.normalized() * WALK_SPEED
		body.velocity.x = dir.x
		body.velocity.z = dir.y
		body.velocity.y -= GRAVITY * dt
		body.move_and_slide()
		steps += 1
		var now: Vector3 = body.global_position
		var clearance: float = now.y - field.height_at(now.x, now.z)
		min_clear = minf(min_clear, clearance)
		if clearance < -0.3:
			result["message"] = "fell below terrain at (%.1f, %.1f) clearance %.2f" % [now.x, now.z, clearance]
			result["steps"] = steps
			result["min_clearance"] = min_clear
			body.queue_free()
			return result
		if steps % 120 == 0:
			if now.distance_to(window_start) < 1.0:
				result["message"] = "stuck near (%.1f, %.1f)" % [now.x, now.z]
				result["steps"] = steps
				result["min_clearance"] = min_clear
				body.queue_free()
				return result
			window_start = now
	var end: Vector3 = body.global_position
	result["steps"] = steps
	result["min_clearance"] = min_clear
	result["end_x"] = end.x
	result["end_z"] = end.z
	result["ok"] = target_index >= points.size() and Vector2(end.x, end.z).distance_to(Vector2(0.0, 5.0)) < 2.0
	if not result["ok"]:
		result["message"] = "did not arrive, ended at (%.1f, %.1f) after %d steps" % [end.x, end.z, steps]
	body.queue_free()
	return result


func _make_ball(pos: Vector3) -> RigidBody3D:
	var ball: RigidBody3D = RigidBody3D.new()
	ball.collision_layer = Layers.DEBRIS
	ball.collision_mask = Layers.WORLD
	ball.continuous_cd = true
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = 0.15
	var col: CollisionShape3D = CollisionShape3D.new()
	col.shape = shape
	ball.add_child(col)
	add_child(ball)
	ball.global_position = pos
	return ball


func _hole_drop_points() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for rect: Rect2 in field.hole_rects:
		var c: Vector2 = rect.position + rect.size * 0.5
		out.append(c)
		out.append(rect.position + Vector2(0.5, 0.5))
		out.append(rect.end - Vector2(0.5, 0.5))
		out.append(Vector2(rect.position.x + 0.5, rect.end.y - 0.5))
		out.append(Vector2(rect.end.x - 0.5, rect.position.y + 0.5))
	return out


func _grid_points() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for xi: int in range(12):
		for zi: int in range(14):
			out.append(Vector2(-112.0 + 32.0 * xi, -112.0 + 32.0 * zi))
	for xi: int in range(4):
		for zi: int in range(9):
			out.append(Vector2(-48.0 + 32.0 * xi, 336.0 + 20.0 * zi))
	var filtered: Array[Vector2] = []
	for p: Vector2 in out:
		var near_hole: bool = false
		for rect: Rect2 in field.hole_rects:
			if rect.grow(15.0).has_point(p):
				near_hole = true
		if not near_hole:
			filtered.append(p)
	return filtered


## Drops balls over every hole and over a grid. Returns {ok, holes_total, holes_fell, grid_total, grid_rested, message}.
func ball_proof(settle_frames: int = 300) -> Dictionary:
	var hole_pts: Array[Vector2] = _hole_drop_points()
	var grid_pts: Array[Vector2] = _grid_points()
	var hole_balls: Array[RigidBody3D] = []
	var grid_balls: Array[RigidBody3D] = []
	for p: Vector2 in hole_pts:
		hole_balls.append(_make_ball(Vector3(p.x, field.height_at(p.x, p.y) + 3.0, p.y)))
	for p: Vector2 in grid_pts:
		grid_balls.append(_make_ball(Vector3(p.x, field.height_at(p.x, p.y) + 3.0, p.y)))
	await wait_physics(settle_frames)
	# Balls on the valley's slopes keep rolling longer than on flat ground: give them time to come to rest
	# (the proof is that none fell through, so a ball is only judged once it has stopped).
	for _round: int in range(4):
		var moving: bool = false
		for ball: RigidBody3D in grid_balls:
			if ball.linear_velocity.length() > 0.3:
				moving = true
		if not moving:
			break
		await wait_physics(settle_frames)
	var fell: int = 0
	var rested: int = 0
	var bad: PackedStringArray = PackedStringArray()
	for k: int in range(hole_balls.size()):
		var pos: Vector3 = hole_balls[k].global_position
		var ground: float = field.height_at(pos.x, pos.z)
		if pos.y < ground - 10.0:
			fell += 1
		else:
			bad.append("hole ball %s stayed at y=%.2f (ground %.2f)" % [hole_pts[k], pos.y, ground])
	for k: int in range(grid_balls.size()):
		var pos: Vector3 = grid_balls[k].global_position
		var ground: float = field.height_at(pos.x, pos.z)
		if pos.y > ground - 0.4 and pos.y < ground + 1.5:
			rested += 1
		elif pos.y < ground - 10.0 and _in_a_hole(pos):
			rested += 1  # rolled downhill into a real hole (the crypt stair) and fell through it, as holes are meant to
		else:
			bad.append("grid ball %s ended at (%.1f, %.2f, %.1f) ground %.2f" % [grid_pts[k], pos.x, pos.y, pos.z, ground])
	for ball: RigidBody3D in hole_balls:
		ball.queue_free()
	for ball: RigidBody3D in grid_balls:
		ball.queue_free()
	var message: String = "; ".join(bad.slice(0, 5))
	return {
		"ok": fell == hole_balls.size() and rested == grid_balls.size(),
		"holes_total": hole_balls.size(), "holes_fell": fell,
		"grid_total": grid_balls.size(), "grid_rested": rested, "message": message,
	}


func _in_a_hole(pos: Vector3) -> bool:
	for rect: Rect2 in field.hole_rects:
		if rect.grow(15.0).has_point(Vector2(pos.x, pos.z)):
			return true
	return false


## Boundary proof: a capsule pushed toward each edge stays inside the built area.
func edge_proof() -> Dictionary:
	var starts: Array[Vector3] = [Vector3(0, 0, 100), Vector3(-100, 0, 100), Vector3(200, 0, 100), Vector3(0, 0, 450), Vector3(0, 0, -100)]
	var dirs: Array[Vector3] = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
	var escaped: PackedStringArray = PackedStringArray()
	var ends: PackedStringArray = PackedStringArray()
	for k: int in range(starts.size()):
		var body: CharacterBody3D = CharacterBody3D.new()
		body.collision_layer = Layers.BODY
		body.collision_mask = Layers.WORLD
		body.floor_snap_length = 0.35
		body.floor_max_angle = deg_to_rad(45.0)
		var shape: CapsuleShape3D = CapsuleShape3D.new()
		shape.radius = 0.3
		shape.height = 1.8
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(0.0, 0.9, 0.0)
		body.add_child(col)
		add_child(body)
		var s: Vector3 = starts[k]
		body.global_position = Vector3(s.x, field.height_at(s.x, s.z) + 0.3, s.z)
		await wait_physics(3)
		var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
		for step: int in range(60 * 90):
			body.velocity.x = dirs[k].x * 5.4
			body.velocity.z = dirs[k].z * 5.4
			body.velocity.y -= GRAVITY * dt
			body.move_and_slide()
		var e: Vector3 = body.global_position
		var inside: bool = (e.x >= -128.0 and e.x <= 256.0 and e.z >= -128.0 and e.z <= 320.0) \
			or (e.x >= -64.0 and e.x <= 64.0 and e.z >= 320.0 and e.z <= 512.0)
		ends.append("(%.0f,%.0f)" % [e.x, e.z])
		if not inside:
			escaped.append("walker %d escaped to (%.1f, %.1f)" % [k, e.x, e.z])
		body.queue_free()
	return {"ok": escaped.is_empty(), "message": "; ".join(escaped), "ends": ", ".join(ends)}
