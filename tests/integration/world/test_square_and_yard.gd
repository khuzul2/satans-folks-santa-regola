extends TestCase
## MOOD-8, MOOD-9: the market cross, the hides, the church tower and the wooden crosses stand where nobody's way is worse for them.

const GRAVES_PATH: String = "res://content_src/world/graves.json"
const ROADS_PATH: String = "res://content_src/world/roads.json"
const FEET: float = 0.4             # a ledge below this is climbed
const HEAD: float = 2.0
const BODY: float = 0.4             # radius of a walking body
const WAY_HALF: float = 0.9         # half the width that stays free on every way
const CROSS: Vector3 = Vector3(-5.8, 0.0, -1.4)
const STEPS_REACH: float = 1.58     # from the middle of the cross to the edge of its lowest step
const RING: float = 3.6             # what stays free round it
const YARD: Vector3 = Vector3(0.0, 0.0, -38.0)

var _world: Node3D
var _tree: SceneTree
var _loader: PlaceLoader
var _field: HeightField


func _setup_world(shadow: int) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	Soul.debug_set_shadow(shadow)
	_field = HeightField.shared()
	_world = (load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene).instantiate() as Node3D
	_tree.root.add_child(_world)
	_loader = PlaceLoader.current(_tree)
	for i: int in range(6):
		await _tree.physics_frame


func after_each() -> void:
	if _world != null:
		_world.queue_free()
		_world = null
	Game.new_game(1)


## What a body of radius `radius` would touch between `low` and `high` metres above the ground at x, z.
func _touches(x: float, z: float, radius: float, low: float, high: float) -> Array[Dictionary]:
	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = radius
	shape.height = high - low
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = Layers.WORLD
	query.transform = Transform3D(Basis.IDENTITY, Vector3(x, _field.height_at(x, z) + (low + high) * 0.5, z))
	return _tree.root.world_3d.direct_space_state.intersect_shape(query, 4)


func _names(hits: Array[Dictionary]) -> String:
	var out: PackedStringArray = PackedStringArray()
	for hit: Dictionary in hits:
		var body: Node = hit["collider"]
		out.append(String(body.get_path()).right(60))
	return ", ".join(out)


func _free_way(from: Vector2, to: Vector2, label: String) -> void:
	var steps: int = maxi(ceili(from.distance_to(to) / 0.5), 1)
	for i: int in range(steps + 1):
		var p: Vector2 = from.lerp(to, float(i) / steps)
		var hits: Array[Dictionary] = _touches(p.x, p.y, WAY_HALF, FEET, HEAD).filter(_is_not_ground)
		assert_true(hits.is_empty(), "%s is free at (%.1f, %.1f): %s" % [label, p.x, p.y, _names(hits)])


func _is_not_ground(hit: Dictionary) -> bool:
	var body: Node = hit["collider"]
	return not String(body.get_path()).contains("/Chunks/")


func test_the_ways_through_the_square_are_free_with_all_hides_up() -> void:
	await _setup_world(5)
	assert_eq((_loader.place(&"poi_square").find_child("HideFrames", true, false) as HideFrames).shown(), 7)
	# Straight through the middle beside the well (the way north), and round both sides of the well.
	_free_way(Vector2(2.0, 15.0), Vector2(2.0, -14.5), "the way through the square, east of the well")
	_free_way(Vector2(-1.6, 17.0), Vector2(-1.6, 2.6), "the way from the south lane")
	_free_way(Vector2(-8.5, 5.5), Vector2(8.0, 5.0), "across, south of the well")
	_free_way(Vector2(-8.6, -3.0), Vector2(-7.8, 4.0), "behind the cross")
	_free_way(Vector2(9.5, 3.5), Vector2(8.5, -4.6), "past the east stalls")


func test_every_hide_leaves_a_way_round_it() -> void:
	await _setup_world(5)
	for child: Node in _loader.place(&"poi_square").find_child("HideFrames", true, false).get_children():
		var frame: Node3D = child as Node3D
		var front: Vector3 = frame.global_basis.z.normalized()
		var at: Vector3 = frame.global_position + front * 1.4
		assert_true(_touches(at.x, at.z, BODY, FEET, HEAD).is_empty(), "%s: one can stand before it" % child.name)
		# Nothing of it hangs over ground that is free at the feet: a frame stops a body, it never takes the head off.
		for ix: int in range(-6, 7):
			for iz: int in range(-6, 7):
				var p: Vector3 = frame.global_position + Vector3(ix, 0.0, iz) * 0.25
				if _hits_only(frame, p, FEET + 1.0, HEAD):
					assert_true(_hits_only(frame, p, 0.05, FEET + 1.0), "%s at head height only, at %s" % [child.name, str(p)])


func _hits_only(frame: Node3D, p: Vector3, low: float, high: float) -> bool:
	for hit: Dictionary in _touches(p.x, p.z, 0.05, low, high):
		if hit["collider"] == frame:
			return true
	return false


func test_the_market_cross_stands_clear_of_well_and_corridor() -> void:
	await _setup_world(1)
	var cross: Vector3 = CROSS
	assert_false(_touches(cross.x, cross.z, 0.1, 1.5, 2.0).is_empty(), "the shaft is solid")
	for k: int in range(36):                         # a free ring round the steps, as wide as a cart
		var a: float = TAU * k / 36.0
		var x: float = cross.x + cos(a) * (STEPS_REACH + RING * 0.5)
		var z: float = cross.z + sin(a) * (STEPS_REACH + RING * 0.5)
		var hits: Array[Dictionary] = _touches(x, z, RING * 0.5, FEET, HEAD).filter(_is_not_ground)
		assert_true(hits.is_empty(), "round the cross at (%.1f, %.1f): %s" % [x, z, _names(hits)])
	# The steps can be climbed: no ledge higher than the player's step.
	var tuning: PlayerTuning = load("res://content/moves/player_tuning.tres") as PlayerTuning
	var last: float = _field.height_at(cross.x + 2.4, cross.z)
	for i: int in range(28):
		var x: float = cross.x + 2.4 - 0.05 * i
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(x, 1.6, cross.z), Vector3(x, -0.5, cross.z), Layers.WORLD)
		var hit: Dictionary = _tree.root.world_3d.direct_space_state.intersect_ray(query)
		var at: Vector3 = hit["position"]
		assert_true(at.y - last <= tuning.step_height, "a step of %.2f m" % (at.y - last))
		last = at.y


func test_the_ways_through_the_churchyard_are_free() -> void:
	await _setup_world(1)
	_free_way(Vector2(0.0, YARD.z + 10.8), Vector2(0.0, YARD.z + 1.2), "from the gate to the great doors")
	_free_way(Vector2(-1.4, YARD.z + 1.6), Vector2(-5.0, YARD.z + 0.8), "to the tower door")
	_free_way(Vector2(-5.0, YARD.z + 0.8), Vector2(-9.6, YARD.z + 0.8), "past the tower")
	var roads: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROADS_PATH))
	for entry: Variant in JsonUtil.get_array(roads, "roads"):
		var road: Dictionary = entry
		if JsonUtil.get_string(road, "id") == "lane_priest":
			var start: Array = JsonUtil.get_array(road, "points").front()
			var from: Vector2 = Vector2(JsonUtil.to_float(start[0]), JsonUtil.to_float(start[1]))
			_free_way(Vector2(-9.6, YARD.z + 0.8), from, "to the priest's lane")


func test_graves_stand_apart_and_plots_stay_free_for_later_ones() -> void:
	await _setup_world(1)
	var yard: Node3D = _loader.place(&"poi_church")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GRAVES_PATH))
	var wooden: int = 0
	var kinds: Dictionary[String, bool] = {}
	for entry: Variant in JsonUtil.get_array(data, "graves"):
		var grave: Dictionary = entry
		var piece: String = JsonUtil.get_string(grave, "piece")
		if piece.begins_with("grave_cross"):
			wooden += 1
			kinds[piece] = true
	assert_true(wooden >= 18, "wooden crosses (%d)" % wooden)
	assert_eq(kinds.size(), 6, "six kinds of wooden cross")
	var plots: Array[Node] = yard.find_children("grave_plot_*", "Marker3D", true, false)
	assert_true(plots.size() >= 12, "free plots (%d)" % plots.size())
	for node: Node in plots:
		var at: Vector3 = (node as Node3D).global_position
		var along: Vector3 = (node as Node3D).global_basis.z
		for step: float in [0.0, 1.0]:                # the cross, and the grave before it
			var p: Vector3 = at + along * step
			var hits: Array[Dictionary] = _touches(p.x, p.z, BODY, FEET, HEAD)
			assert_true(hits.is_empty(), "%s is free: %s" % [node.name, _names(hits)])


## One place of the yard stays empty: the people of a burial stand there.
func test_the_place_for_burials_is_empty() -> void:
	await _setup_world(1)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GRAVES_PATH))
	var free: Array = JsonUtil.get_array(data, "kept_free")
	for pit: Vector2 in BurialRules.PLOTS:
		for corner: Vector2 in [Vector2(-0.5, -1.1), Vector2(0.5, -1.1), Vector2(-0.5, 1.1), Vector2(2.25, 1.8)]:
			var kept: bool = false
			for entry: Variant in free:
				var a: Array = entry
				kept = kept or Rect2(JsonUtil.to_float(a[0]), JsonUtil.to_float(a[1]), JsonUtil.to_float(a[2]) - JsonUtil.to_float(a[0]),
						JsonUtil.to_float(a[3]) - JsonUtil.to_float(a[1])).has_point(pit + corner)
			assert_true(kept, "the burial plot at %s is kept free at %s" % [pit, corner])
	var things: Array[Vector4] = []                 # x, z, length towards +Z, yaw
	for key: String in ["graves", "plots"]:
		for entry: Variant in JsonUtil.get_array(data, key):
			if entry is Dictionary:
				var g: Dictionary = entry
				things.append(Vector4(JsonUtil.get_float(g, "x"), JsonUtil.get_float(g, "z"), 2.1, JsonUtil.get_float(g, "yaw")))
			else:
				var p: Array = entry
				things.append(Vector4(JsonUtil.to_float(p[0]), JsonUtil.to_float(p[1]), 2.1, JsonUtil.to_float(p[2])))
	var laid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content_src/world/out/dressing.json"))
	for entry: Variant in JsonUtil.get_array(laid, "groups"):
		var group: Dictionary = entry
		if JsonUtil.get_string(group, "poi") == "poi_church":
			for item: Variant in JsonUtil.get_array(group, "items"):
				var it: Array = item
				if JsonUtil.to_float(it[3]) < 2.0:   # ivy high on the wall is in nobody's way
					things.append(Vector4(JsonUtil.to_float(it[1]), JsonUtil.to_float(it[2]), 0.0, 0.0))
	for entry: Variant in free:
		var r: Array = entry
		var rect: Rect2 = Rect2(JsonUtil.to_float(r[0]), JsonUtil.to_float(r[1]), 0.0, 0.0).expand(Vector2(JsonUtil.to_float(r[2]), JsonUtil.to_float(r[3])))
		for t: Vector4 in things:
			for step: float in [0.0, 0.5, 1.0]:
				var at: Vector2 = Vector2(t.x, t.y) + Vector2(sin(deg_to_rad(t.w)), cos(deg_to_rad(t.w))) * t.z * step
				assert_false(rect.has_point(at), "nothing lies at (%.1f, %.1f)" % [at.x, at.y])
		var x: float = rect.position.x + BODY
		while x <= rect.end.x - BODY:
			var z: float = rect.position.y + BODY
			while z <= rect.end.y - BODY:
				var hits: Array[Dictionary] = _touches(x, YARD.z + z, BODY, FEET, HEAD)
				assert_true(hits.is_empty(), "one can stand at (%.1f, %.1f): %s" % [x, z, _names(hits)])
				z += 0.4
			x += 0.4


func test_the_tower_door_is_reached_from_the_yard() -> void:
	await _setup_world(1)
	var doors: Array[Node] = _loader.place(&"poi_church").find_children("door_church_tower*", "", true, false)
	assert_eq(doors.size(), 1, "one tower door")
	if doors.size() == 1:
		assert_eq(StringName(str(doors[0].get(&"door_id"))), &"door_church_tower")
		var at: Vector3 = (doors[0] as Node3D).global_position
		assert_true(_touches(at.x + 0.56, at.z + 0.9, BODY, FEET, HEAD).is_empty(), "one can stand before the door")


## The church is shut but for the leaf of its great doors: its arches are four metres wide and stand on the ground, and each is closed to a body
## at breast height.
func test_nobody_walks_into_the_nave() -> void:
	await _setup_world(1)
	var ways: Array[PackedVector3Array] = [PackedVector3Array([Vector3(0.0, 0.0, 1.4), Vector3(0.0, 0.0, -4.0)]),
			PackedVector3Array([Vector3(0.0, 0.0, -17.6), Vector3(0.0, 0.0, -12.0)])]
	for z: float in [-5.0, -9.0, -13.0]:
		ways.append(PackedVector3Array([Vector3(6.6, 0.0, z), Vector3(1.0, 0.0, z)]))
		if z < -6.0:          # the tower stands before the first window on this side
			ways.append(PackedVector3Array([Vector3(-6.6, 0.0, z), Vector3(-1.0, 0.0, z)]))
	for way: PackedVector3Array in ways:
		var across: Vector3 = (way[1] - way[0]).cross(Vector3.UP).normalized()
		for aside: float in [-1.2, -0.6, 0.0, 0.6, 1.2]:
			for up: float in [0.5, 1.2]:
				var at: Vector3 = YARD + across * aside
				var from: Vector3 = at + way[0] + Vector3.UP * (_field.height_at((at + way[0]).x, (at + way[0]).z) + up)
				var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + way[1] - way[0], Layers.WORLD | Layers.DOOR)
				assert_false(_tree.root.world_3d.direct_space_state.intersect_ray(query).is_empty(), "a way into the nave from %s" % from)


## Whoever comes to one of the three burials stands on free ground, and no old cross or mound reaches into the pit, its rim or its heap.
func test_the_three_burials_have_room_among_the_crosses() -> void:
	await _setup_world(1)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GRAVES_PATH))
	var old: PackedVector2Array = PackedVector2Array()
	for entry: Variant in JsonUtil.get_array(data, "graves"):
		var g: Dictionary = entry
		var yaw: float = deg_to_rad(JsonUtil.get_float(g, "yaw"))
		for step: float in [0.0, 0.7, 1.4, 2.1]:
			old.append(Vector2(JsonUtil.get_float(g, "x"), JsonUtil.get_float(g, "z")) + Vector2(sin(yaw), cos(yaw)) * step)
	var props: Array[Rect2] = BurialDirector.props()
	for index: int in range(BurialRules.PLOTS.size()):
		var pit: Vector2 = BurialRules.PLOTS[index]
		for part: Rect2 in [Rect2(-BurialRules.GRAVE_HALF, BurialRules.GRAVE_HALF * 2.0), BurialRules.RIM, BurialRules.HEAP, BurialRules.OLD_GRAVE]:
			for p: Vector2 in old:
				assert_false(Rect2(pit + part.position, part.size).grow(0.35).has_point(p), "an old grave at %s reaches into plot %d" % [p, index])
		for day: int in range(2, 14):
			for m: BurialRules.Mourner in BurialRules.plan(7, day, BurialRules.Kind.VILLAGER, index, props):
				for p: Vector2 in old:
					assert_true(p.distance_to(m.spot) > 0.55, "plot %d, day %d: a mourner at %s stands on the grave at %s" % [index, day, m.spot, p])
				var hits: Array[Dictionary] = _touches(m.spot.x + YARD.x, m.spot.y + YARD.z, 0.3, FEET, HEAD).filter(_is_not_ground)
				assert_true(hits.is_empty(), "plot %d, day %d: a mourner at %s stands in %s" % [index, day, m.spot, _names(hits)])
