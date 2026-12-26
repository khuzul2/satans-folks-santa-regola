extends TestCase
## PM1-L2: poi_dressing loads through PlaceLoader in the static slice; the village, road and inn have placed props
## as MultiMesh cells with colliders for the solid ones; nothing solid stands on the 4 m of any road; outdoor props sit
## on the terrain (never a baked height); the inn interior props sit on the inn floors.

var _prover: TerrainProver
var _field: DressingField


func before_each() -> void:
	_prover = TerrainProver.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(_prover)
	assert_true(_prover.setup(), "static slice world loads")
	await _prover.wait_physics(4)
	var loader: PlaceLoader = PlaceLoader.current(tree)
	assert_not_null(loader, "PlaceLoader is in the slice world")
	if loader != null:
		_field = loader.place(&"poi_dressing") as DressingField
	assert_not_null(_field, "poi_dressing is placed")
	await _prover.wait_physics(2)


func after_each() -> void:
	_prover.queue_free()


func test_dressing_is_built() -> void:
	assert_true(_field.instance_total > 1000, "instances (%d)" % _field.instance_total)
	assert_true(_field.multimesh_total > 150, "multimeshes (%d)" % _field.multimesh_total)
	assert_true(_field.collider_total > 150, "colliders (%d)" % _field.collider_total)


func test_no_solid_prop_on_a_road() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content_src/world/roads.json"))
	var root: Dictionary = raw
	var worst: float = 999.0
	var bad: int = 0
	for entry: Variant in JsonUtil.get_array(root, "roads"):
		var road: Dictionary = entry
		var pts: PackedVector2Array = PackedVector2Array()
		for p: Variant in JsonUtil.get_array(road, "points"):
			var pa: Array = p
			pts.append(Vector2(JsonUtil.to_float(pa[0]), JsonUtil.to_float(pa[1])))
		var curve: PackedVector2Array = VegetationScatter.catmull(pts, 1.0)
		var half: float = JsonUtil.get_float(road, "width") * 0.5
		for body: StaticBody3D in _solids():
			for c: Node in body.get_children():
				var cs: CollisionShape3D = c as CollisionShape3D
				if cs == null:
					continue
				var q: Vector2 = Vector2(cs.global_position.x, cs.global_position.z)
				var box: BoxShape3D = cs.shape as BoxShape3D
				var reach: float = 0.0
				if box != null:
					reach = minf(box.size.x, box.size.z) * 0.5
				var best: float = 999.0
				for i: int in range(curve.size()):
					best = minf(best, q.distance_to(curve[i]))
				var margin: float = best - half - reach
				worst = minf(worst, margin)
				if margin < 0.3:
					bad += 1
					print("[DRESS] near road: %.1f,%.1f margin %.2f reach %.2f" % [q.x, q.y, margin, reach])
	assert_eq(bad, 0, "solid props within 0.3 m of a road edge (worst margin %.2f)" % worst)


func test_outdoor_props_follow_the_terrain() -> void:
	var hf: HeightField = HeightField.shared()
	var checked: int = 0
	for body: StaticBody3D in _solids():
		for c: Node in body.get_children():
			var cs: CollisionShape3D = c as CollisionShape3D
			if cs == null or cs.global_position.y > 12.0 or checked > 400:
				continue
			var g: float = hf.height_at(cs.global_position.x, cs.global_position.z)
			var box: BoxShape3D = cs.shape as BoxShape3D
			if box == null:
				continue
			# the collider's lower face is on (or just under) the ground, unless it is an indoor prop (floor above)
			var low: float = cs.global_position.y - box.size.y * 0.5 - g
			if low < 2.0:
				assert_true(low > -1.2 and low < 0.8, "prop %.1f,%.1f low face %.2f m from the ground" % [cs.global_position.x, cs.global_position.z, low])
			checked += 1
	assert_true(checked > 50, "props checked (%d)" % checked)


func _solids() -> Array[StaticBody3D]:
	var out: Array[StaticBody3D] = []
	for cell: Node in _field.get_children():
		var body: StaticBody3D = cell.get_node_or_null("Solids") as StaticBody3D
		if body != null:
			out.append(body)
	return out


## PM1-R2-V: the ex-voto candles stand at the foot of the wayside cross (poi_crossroads CrossColumn at local 4.2, -4.2),
## and no rubble lies in the rut junction.
func test_candles_at_the_cross_and_no_rubble_in_the_ruts() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DressingField.DATA_PATH))
	var data: Dictionary = parsed
	var meshes: Array = JsonUtil.get_array(data, "meshes")
	var cross: Vector2 = Vector2(4.2, 196.0 - 4.2)
	var junction: Vector2 = Vector2(0.0, 196.0)
	var candles: int = 0
	for g: Variant in JsonUtil.get_array(data, "groups"):
		var group: Dictionary = g
		if JsonUtil.get_string(group, "poi") != "":
			continue
		for it: Variant in JsonUtil.get_array(group, "items"):
			var a: Array = it
			var mesh_entry: Dictionary = meshes[roundi(JsonUtil.to_float(a[0]))]
			var path: String = JsonUtil.get_string(mesh_entry, "path")
			var p: Vector2 = Vector2(JsonUtil.to_float(a[1]), JsonUtil.to_float(a[2]))
			if path.ends_with("candle-1_unrigged.glb") or path.ends_with("tallow_stub.tscn"):
				if p.distance_to(junction) < 12.0:
					candles += 1
					assert_true(p.distance_to(cross) < 1.6, "a candle at %s is within 1.6 m of the cross foot" % p)
			if path.ends_with("rubble.tscn"):
				assert_true(p.distance_to(junction) > 5.0, "rubble at %s is clear of the rut junction" % p)
	assert_true(candles >= 5, "ex-voto candles at the cross (%d)" % candles)


## PM1-R2-V: the village has no cartoon broadleaf: the recipe carries no old-tree or common-sapling species, and the authored
## plot trees (gnarled, pollard, pine, snag) are in the scatter's input.
func test_village_trees_match_the_pine_style() -> void:
	var recipe_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(VegetationScatter.RECIPE_PATH))
	var recipe: Dictionary = recipe_parsed
	var species: Dictionary = JsonUtil.get_dict(recipe, "species")
	for k: Variant in species.keys():
		var species_name: String = str(k)
		assert_false(species_name.begins_with("old-tree") or species_name.begins_with("common-sapling"), "no lollipop species (%s)" % species_name)
	var authored_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(JsonUtil.get_string(recipe, "authored")))
	var authored: Dictionary = authored_parsed
	var trees: Array = JsonUtil.get_array(authored, "trees")
	assert_true(trees.size() > 40, "authored village trees (%d)" % trees.size())
	var kinds: Dictionary = {}
	for t: Variant in trees:
		var row: Array = t
		var tree_name: String = str(row[0])
		assert_true(species.has(tree_name), "authored species %s is in the recipe" % tree_name)
		kinds[tree_name.split("-")[0]] = true
	assert_true(kinds.has("pine") and kinds.has("gnarled") and kinds.has("pollard"), "pines, gnarled trees and pollards are planted")


## P3-104: the flat mud discs read as black blots by day. The ground draws its own mud outdoors, so none lies there;
## the taproom's two spills stay, for no ground shader draws on its floor.
func test_no_mud_disc_lies_outdoors() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DressingField.DATA_PATH))
	var data: Dictionary = parsed
	var meshes: Array = JsonUtil.get_array(data, "meshes")
	var indoors: int = 0
	var outdoors: Array[String] = []
	for g: Variant in JsonUtil.get_array(data, "groups"):
		var group: Dictionary = g
		var poi: String = JsonUtil.get_string(group, "poi")
		for it: Variant in JsonUtil.get_array(group, "items"):
			var a: Array = it
			var mesh_entry: Dictionary = meshes[roundi(JsonUtil.to_float(a[0]))]
			if not JsonUtil.get_string(mesh_entry, "path").ends_with("puddle_mud.tscn"):
				continue
			if poi == "poi_inn" and roundi(JsonUtil.to_float(a[6])) & DressingField.FLAG_INDOOR != 0:
				indoors += 1
			else:
				outdoors.append("%s %s,%s" % [poi, a[1], a[2]])
	assert_eq(outdoors, [] as Array[String], "mud discs outdoors")
	assert_eq(indoors, 2, "the taproom's spills")
