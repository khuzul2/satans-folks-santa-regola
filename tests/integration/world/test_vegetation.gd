extends TestCase
## M1-11: poi_vegetation loads through PlaceLoader in the static slice, the SE forest and the arrival road have
## trees as MultiMesh cells with the tree LOD ranges, the crossroads place exists, and a walker cannot pass a trunk.

const FOREST_RECT: Rect2 = Rect2(30.0, 110.0, 226.0, 210.0)

var _prover: TerrainProver
var _field: VegetationField
var _was_level: int = 1


func before_each() -> void:
	_was_level = Settings.graphics_level
	Settings.graphics_level = 1
	_prover = TerrainProver.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(_prover)
	assert_true(_prover.setup(), "static slice world loads")
	await _prover.wait_physics(4)
	var loader: PlaceLoader = PlaceLoader.current(tree)
	assert_not_null(loader, "PlaceLoader is in the slice world")
	if loader != null:
		_field = loader.place(&"poi_vegetation") as VegetationField
	assert_not_null(_field, "poi_vegetation is placed")
	await _prover.wait_physics(2)


func after_each() -> void:
	Settings.graphics_level = _was_level
	_prover.queue_free()


func test_vegetation_cells_and_multimeshes_exist() -> void:
	assert_true(_field.cells.size() > 400, "cells (%d)" % _field.cells.size())
	assert_true(_field.instance_total > 5000, "instances (%d)" % _field.instance_total)
	assert_true(_field.multimesh_total > 800, "multimesh instances (%d)" % _field.multimesh_total)
	assert_true(_field.tree_total > 1000, "trees (%d)" % _field.tree_total)
	assert_eq(_field.collider_total >= _field.tree_total, true, "every tree has a trunk collider")


func test_forest_and_road_have_trees() -> void:
	var forest: int = 0
	for prefix: String in ["pine", "dead-tree"]:
		for p: Vector3 in _field.positions_of(prefix):
			if FOREST_RECT.has_point(Vector2(p.x, p.z)):
				forest += 1
	assert_true(forest > 500, "trees in the SE forest rect (%d)" % forest)
	var road: int = 0
	for p: Vector3 in _field.positions_of("pine"):
		if p.z > 130.0 and p.z < 460.0 and absf(p.x) < 60.0:
			road += 1
	assert_true(road > 100, "pines along the arrival road (%d)" % road)


func test_tree_lods_match_the_authored_ranges() -> void:
	var seen: Dictionary = {}
	var holders: Array = _field.cells.values()
	holders.append(_field.coarse_node)
	for cell: Node3D in holders:
		for child: Node in cell.get_children():
			var mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
			if mmi == null or not str(mmi.name).begins_with("pine-1_L"):
				continue
			var lvl: String = str(mmi.name).substr(str(mmi.name).find("_L") + 1, 2)
			seen[lvl] = [mmi.visibility_range_begin, mmi.visibility_range_end]
	assert_true(seen.has("L0") and seen.has("L1") and seen.has("L2") and seen.has("L3"), "four levels per pine: %s" % str(seen.keys()))
	var l0: Array = seen["L0"]
	var l1: Array = seen["L1"]
	var l2: Array = seen["L2"]
	var l3: Array = seen["L3"]
	# The authored 25 / 60 / 110 m ranges are shortened together by recipe lod_ranges.scale (PM1-R2-V performance pass).
	var recipe_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(VegetationField.RECIPE_PATH))
	var recipe: Dictionary = recipe_parsed
	var k: float = JsonUtil.get_float(JsonUtil.get_dict(recipe, "lod_ranges"), "scale", 1.0)
	assert_true(k > 0.5 and k <= 1.0, "the range scale is sane (%f)" % k)
	assert_almost(_f(l0[1]), 25.0 * k, 0.01, "LOD0 ends at 25 m x scale")
	assert_almost(_f(l1[0]), 25.0 * k - VegetationField.COARSE_BEGIN_SHIFT, 0.01, "LOD1 from there minus the coarse-cell shift (no hole after LOD0)")
	assert_almost(_f(l1[1]), 60.0 * k, 0.01, "LOD1 to 60 m x scale")
	assert_almost(_f(l2[0]), 60.0 * k, 0.01, "LOD2 from 60 m x scale (same cells as LOD1)")
	assert_almost(_f(l2[1]), 110.0 * k, 0.01, "LOD2 to 110 m x scale")
	assert_almost(_f(l3[0]), 110.0 * k, 0.01, "billboard from 110 m x scale")
	var bb_end: float = JsonUtil.get_float(JsonUtil.get_dict(recipe, "lod_ranges"), "billboard_end", 270.0)
	assert_almost(_f(l3[1]), bb_end, 0.01, "billboard ends at the recipe's billboard_end")
	assert_true(bb_end >= 150.0 and bb_end <= 300.0, "billboards hand over to the far forest (150 m) before they end (%s)" % str(bb_end))


func test_the_graphics_level_moves_the_tree_levels_of_a_built_field() -> void:
	var high: Dictionary = _ranges(_field)
	var k: float = GraphicsQuality.tuning().tree_range[2]
	Settings.graphics_level = 2
	var cinematic: Dictionary = _ranges(_field)
	var trees: Dictionary = {}
	for id: String in high:
		var was: Vector2 = high[id]
		var now: Vector2 = cinematic[id]
		var name_of: String = id.get_slice("/", 1)
		if not name_of.begins_with("pine-1_L"):
			if name_of.begins_with("rock") or name_of.begins_with("fern"):
				assert_eq(now, was, "%s has one level" % id)
			continue
		var level: int = name_of.get_slice("_L", 1).get_slice("_", 0).to_int()
		trees[level] = true
		var begin: float = was.x * k
		if level == 1:
			begin = (was.x + VegetationField.COARSE_BEGIN_SHIFT) * k - VegetationField.COARSE_BEGIN_SHIFT
		assert_almost(now.x, begin, 0.01, "%s begin" % id)
		assert_almost(now.y, was.y if level == 3 else was.y * k, 0.01, "%s end" % id)
	assert_eq(trees.size(), 4, "all four levels seen")
	var late: VegetationField = VegetationField.new()
	_prover.add_child(late)
	late.global_position = _field.global_position
	assert_eq(_ranges(late), cinematic, "a field built on Cinematic")
	Settings.graphics_level = 1
	assert_eq(_ranges(_field), high, "back on High")
	assert_eq(_ranges(late), high, "and the later one too")
	late.free()


## "cell/node" -> Vector2(begin, end) of every MultiMeshInstance3D.
func _ranges(field: VegetationField) -> Dictionary:
	var out: Dictionary = {}
	var holders: Array = field.cells.values()
	holders.append(field.coarse_node)
	for holder: Node3D in holders:
		for child: Node in holder.get_children():
			var mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
			if mmi != null:
				out["%s/%s" % [holder.name, mmi.name]] = Vector2(mmi.visibility_range_begin, mmi.visibility_range_end)
	return out


func test_a_walker_cannot_pass_a_trunk() -> void:
	# A tree on open ground of the SE forest; walk a capsule straight at its trunk.
	var best: Vector3 = Vector3.ZERO
	var found: bool = false
	for p: Vector3 in _field.positions_of("pine-1"):
		if p.x > 90.0 and p.z > 150.0 and p.z < 250.0:
			best = p
			found = true
			break
	assert_true(found, "a pine-1 in the forest")
	if not found:
		return
	var field: HeightField = _prover.field
	# Ray from 4 m west of the trunk at chest height: must hit a trunk collider.
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var space: PhysicsDirectSpaceState3D = _prover.world.get_world_3d().direct_space_state
	var ground: float = field.height_at(best.x, best.z)
	var from: Vector3 = Vector3(best.x - 4.0, ground + 1.2, best.z)
	var to: Vector3 = Vector3(best.x + 0.0, ground + 1.2, best.z)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
	var hit: Dictionary = space.intersect_ray(query)
	assert_false(hit.is_empty(), "a ray at the trunk hits a collider")
	# Capsule walk.
	var body: CharacterBody3D = CharacterBody3D.new()
	body.collision_layer = Layers.BODY
	body.collision_mask = Layers.WORLD
	body.floor_snap_length = 0.35
	body.floor_max_angle = deg_to_rad(50.0)
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.8
	var col: CollisionShape3D = CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(col)
	_prover.add_child(body)
	var start_x: float = best.x - 3.0
	body.global_position = Vector3(start_x, field.height_at(start_x, best.z) + 0.3, best.z)
	await _prover.wait_physics(3)
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	for step: int in range(240):
		body.velocity.x = 3.2
		body.velocity.z = 0.0
		body.velocity.y -= 9.8 * dt
		body.move_and_slide()
		await tree.physics_frame
	var after: Vector3 = body.global_position
	assert_true(after.x < best.x - 0.25, "the capsule stopped before the trunk centre (x %.2f, trunk %.2f)" % [after.x, best.x])
	body.queue_free()


func test_rock_colliders_are_no_taller_than_their_mesh() -> void:
	var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VegetationField.RECIPE_PATH))
	var infos: Dictionary = JsonUtil.get_dict(recipe, "species")
	var checked: int = 0
	for species_name: Variant in _field.species.keys():
		var info: Dictionary = _field.species[species_name]
		if info["kind"] != "rock":
			continue
		var levels: Array[Dictionary] = info["levels"]
		var near: Mesh = levels[0]["mesh"]
		var stands: Transform3D = levels[0]["xform"]
		var mesh_h: float = (stands * near.get_aabb()).size.y
		var planted: String = str(species_name).get_slice("~", 0)     # another shape of a species has no entry of its own
		var scale_range: Array = JsonUtil.get_array(JsonUtil.get_dict(infos, planted), "scale")
		var max_scale: float = 1.0 if scale_range.size() < 2 else JsonUtil.to_float(scale_range[1])
		var tallest: float = _field.collider_max_height.get(species_name, 0.0)
		assert_true(tallest > 0.0, "%s has colliders" % species_name)
		assert_true(tallest <= mesh_h * max_scale + 0.1, "%s collider %.2f m vs mesh %.2f m x %.2f" % [species_name, tallest, mesh_h, max_scale])
		checked += 1
	assert_true(checked >= 3, "rock species checked (%d)" % checked)


## A boulder is solid where it is seen: a ray from any side, at shin, hip and chest height, meets its body no deeper in
## than a hand's breadth behind the stone. The round body it had before let a walker nearly two metres into a big one.
func test_nobody_walks_into_a_boulder() -> void:
	var space: PhysicsDirectSpaceState3D = _prover.world.get_world_3d().direct_space_state
	var seen: int = 0
	var deepest: float = 0.0
	for child: Node in _field.coarse_node.get_children():       # boulders are all drawn in the coarse cells
		var mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
		if not str(mmi.name).begins_with("rock-medium-"):
			continue
		var faces: PackedVector3Array = mmi.multimesh.mesh.get_faces()
		var buffer: PackedFloat32Array = mmi.multimesh.buffer
		for o: int in range(0, buffer.size(), VegetationField.FLOATS_PER_INSTANCE):
			var basis: Basis = Basis(Vector3(buffer[o], buffer[o + 4], buffer[o + 8]), Vector3(buffer[o + 1], buffer[o + 5], buffer[o + 9]),
					Vector3(buffer[o + 2], buffer[o + 6], buffer[o + 10]))
			var xf: Transform3D = mmi.global_transform * Transform3D(basis, Vector3(buffer[o + 3], buffer[o + 7], buffer[o + 11]))
			var world: PackedVector3Array = xf * faces
			for k: int in range(8):
				var way: Vector3 = Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, TAU * float(k) / 8.0)
				for h: float in [0.3, 0.9, 1.5]:
					var to: Vector3 = Vector3(xf.origin.x, 0.0, xf.origin.z)
					to.y = _prover.field.height_at(to.x, to.z) + h
					var from: Vector3 = to + way * 7.0
					var stone: float = _first_hit(world, from, to)
					if stone == INF:
						continue
					var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
					var hit: Dictionary = space.intersect_ray(q)
					var there: Vector3 = to if hit.is_empty() else hit["position"]
					var met: float = from.distance_to(there)
					if met - stone > 0.12:
						print("boulder ", mmi.name, " ", xf.origin, " s ", xf.basis.get_scale().x, " way ", k, " h ", h, " stone ", stone, " met ", met, " hit ", hit.get("collider"), " ", hit.get("shape"), " world ", _prover.field.height_at(xf.origin.x, xf.origin.z))
					deepest = maxf(deepest, met - stone)
					seen += 1
	assert_true(seen > 200, "rays at boulders (%d)" % seen)
	assert_true(deepest < 0.12, "a ray gets %.2f m into a boulder" % deepest)


## P3-89: a boulder leans with the slope it lies on, so that the ground hides its lower rim on every side.
func test_no_boulder_hangs_over_the_slope() -> void:
	var rims: int = 0
	var worst: float = 0.0
	for child: Node in _field.coarse_node.get_children():
		var mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
		if not str(mmi.name).begins_with("rock-medium-"):
			continue
		var rim: PackedVector3Array = PackedVector3Array()
		for corner: Vector3 in mmi.multimesh.mesh.get_faces():
			if corner.y < -0.4:
				rim.append(corner)
		assert_true(rim.size() > 0, "%s has a part in the ground" % mmi.name)
		for i: int in range(mmi.multimesh.instance_count):
			var at: Transform3D = mmi.global_transform * mmi.multimesh.get_instance_transform(i)
			for corner: Vector3 in rim:
				var there: Vector3 = at * corner
				var over: float = there.y - _prover.field.height_at(there.x, there.z)
				if over > 0.15:
					print("boulder ", mmi.name, " ", at.origin, " s ", at.basis.get_scale().x, " over ", over)
				worst = maxf(worst, over)
				rims += 1
	assert_true(rims > 2000, "corners looked at (%d)" % rims)
	assert_true(worst < 0.15, "a boulder's rim is %.2f m over the ground" % worst)


func test_tree_colliders_follow_the_trunk_shape_offset() -> void:
	var packed: PackedScene = load("res://scenes/props/nature/pine-1.tscn") as PackedScene
	var root: Node3D = packed.instantiate() as Node3D
	var shape_node: Node3D = root.get_node("Trunk/Shape") as Node3D
	var want: Vector3 = VegetationField._relative_transform(shape_node, root).origin
	root.free()
	var info: Dictionary = _field.species["pine-1"]
	var got: Vector3 = info["offset"]
	assert_true(got.distance_to(want) < 0.001, "collider offset %s matches the Trunk/Shape node %s" % [got, want])


## The trees' scenes hold copies of the forged meshes. A new atlas with old scenes shows torn boughs and bare tops, and nothing else tells.
func test_tree_scenes_hold_the_forged_meshes_as_they_are() -> void:
	for tree: String in BuildTreeScenes.TREES:
		var kept: Node = (load("res://scenes/props/nature/%s.tscn" % tree) as PackedScene).instantiate()
		var forged: Node = (load(BuildTreeScenes.FORGED_LOD0 % tree) as PackedScene).instantiate()
		var have: PackedVector2Array = _uvs(kept.get_node("Lod0"))
		var want: PackedVector2Array = _uvs(forged)
		assert_eq(have.size(), want.size(), "%s: corners in the scene; run tools/import/build_tree_scenes.tscn" % tree)
		var off: float = _mean(have).distance_to(_mean(want))        # the import may put the corners in another order
		assert_true(off < 0.001, "%s: picture places in the scene are %.4f off on average; run tools/import/build_tree_scenes.tscn" % [tree, off])
		kept.free()
		forged.free()


func _mean(places: PackedVector2Array) -> Vector2:
	var sum: Vector2 = Vector2.ZERO
	for p: Vector2 in places:
		sum += p
	return sum / maxf(places.size(), 1.0)


func _uvs(root: Node) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (n as MeshInstance3D).mesh
		for s: int in mesh.get_surface_count():
			var uv: PackedVector2Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV]
			out.append_array(uv)
	return out


## The village's pollards (P3-159) are solid where their trunk is seen, not beside it, and each shape has lighter levels of its own.
func test_pollards_are_solid_at_their_trunk_and_bring_their_own_levels() -> void:
	for tree: String in ["pollard", "pollard-bare"]:
		var one: Dictionary = _field.species[tree]
		var other: Dictionary = _field.species[VegetationField.OTHER_NAME % [tree, 1]]
		var first: Array[Dictionary] = one["levels"]
		var second: Array[Dictionary] = other["levels"]
		assert_eq(first.size(), 3, "%s: levels" % tree)
		assert_eq(second.size(), 3, "%s: levels of its other shape" % tree)
		for k: int in range(mini(first.size(), second.size())):
			assert_ne(first[k]["mesh"], second[k]["mesh"], "%s: level %d of the other shape is its own" % [tree, k])
	var space: PhysicsDirectSpaceState3D = _prover.world.get_world_3d().direct_space_state
	var places: PackedVector3Array = _field.positions_of("pollard")
	assert_eq(places.size(), 12, "pollards in the village")
	for p: Vector3 in places:
		var at: Vector3 = Vector3(p.x, _prover.field.height_at(p.x, p.z) + 1.0, p.z)
		for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + way * 0.9, at, Layers.WORLD))
			assert_false(hit.is_empty(), "pollard at %s: nothing solid from %s" % [p, way])
			if hit.is_empty():
				continue
			var there: Vector3 = hit["position"]
			var out: float = at.distance_to(there)
			assert_true(out > 0.3 and out < 0.6, "pollard at %s: solid %.2f m from its middle, from %s" % [p, out, way])


## The firs' solid trunks are thin; their low boughs still hide who stands behind them, and stop nobody's way.
func test_low_boughs_stop_eyes_and_nothing_else() -> void:
	var space: PhysicsDirectSpaceState3D = _prover.world.get_world_3d().direct_space_state
	var tried: int = 0
	var hidden: int = 0
	var open: int = 0
	for p: Vector3 in _field.positions_of("pine-3"):
		if tried == 40:
			break
		var at: Vector3 = Vector3(p.x, _prover.field.height_at(p.x, p.z) + 1.3, p.z)
		var beside: Vector3 = at + Vector3(0.0, 0.0, 0.5)
		var from: Vector3 = beside + Vector3.LEFT * 1.5
		var to: Vector3 = beside + Vector3.RIGHT * 1.5
		tried += 1
		open += int(space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)).is_empty())
		hidden += int(not AmbushReveal._clear_line(space, from, to))
	assert_eq(hidden, tried, "every fir hides half a metre beside its trunk")
	assert_true(open > tried * 3 / 4, "the way past the trunk is open at %d of %d firs" % [open, tried])


func test_multimesh_node_count_stays_low() -> void:
	assert_true(_field.multimesh_total <= 8200, "MultiMeshInstance3D count %d (3700 before the coarse cells; PM1-L2 added species, needs rendering/limits/global_shader_variables/buffer_size raised; 1300 are the firs' `light_shadow` casters, which take no slot there)" % _field.multimesh_total)


func test_coarse_levels_cover_every_tree() -> void:
	var l2: int = 0
	var l3: int = 0
	for child: Node in _field.coarse_node.get_children():
		var mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
		if str(mmi.name).begins_with("pine-"):
			if str(mmi.name).contains("_L2_"):
				l2 += mmi.multimesh.instance_count
			elif str(mmi.name).contains("_L3_"):
				l3 += mmi.multimesh.instance_count
	var pines: int = _field.positions_of("pine").size()
	assert_eq(l2, pines, "every pine has a LOD2 instance")
	assert_eq(l3, pines, "every pine has a billboard")


func _f(v: Variant) -> float:
	return JsonUtil.to_float(v)


## How far along from -> to the first of the triangles lies, or INF.
static func _first_hit(faces: PackedVector3Array, from: Vector3, to: Vector3) -> float:
	var first: float = INF
	for i: int in range(0, faces.size(), 3):
		var at: Variant = Geometry3D.segment_intersects_triangle(from, to, faces[i], faces[i + 1], faces[i + 2])
		if at != null:
			var point: Vector3 = at
			first = minf(first, from.distance_to(point))
	return first
