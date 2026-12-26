extends TestCase
## M1-11: the vegetation scatter rules. The committed data file must be exactly what the recipe and seed
## produce, and every instance obeys the rules: nothing on a road, inside a POI keep-out, on a hole or
## outside the slice boundary margin. Rules are re-derived here from roads.json, pois.json and holes.

const ROADS_PATH: String = "res://content_src/world/roads.json"
const POIS_PATH: String = "res://content_src/world/pois.json"

var _field: HeightField
var _scatter: VegetationScatter
var _data: Dictionary = {}
var _items: Array[Dictionary] = []  # {name, x, z}


func before_each() -> void:
	_field = HeightField.load_default()
	_scatter = VegetationScatter.create(_field)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(VegetationScatter.OUT_PATH))
	_data = parsed
	var names: Array = _data["species"]
	_items.clear()
	for cell_entry: Variant in JsonUtil.get_array(_data, "cells"):
		var cell: Dictionary = cell_entry
		var d: Array = JsonUtil.get_array(cell, "d")
		var i: int = 0
		while i + 5 < d.size():
			_items.append({"name": str(names[JsonUtil.to_int(d[i])]), "x": JsonUtil.to_float(d[i + 1]), "y": JsonUtil.to_float(d[i + 2]), "z": JsonUtil.to_float(d[i + 3]),
					"cx": JsonUtil.get_int(cell, "cx"), "cz": JsonUtil.get_int(cell, "cz")})
			i += 6


func test_setup_loads() -> void:
	assert_not_null(_field, "height field")
	assert_not_null(_scatter, "scatter setup")
	assert_true(_items.size() > 5000, "data has instances (%d)" % _items.size())


func test_data_file_is_what_the_recipe_produces() -> void:
	var count: int = _scatter.scatter()
	assert_eq(count, JsonUtil.get_int(_data, "count"), "instance count of the committed data")
	var fresh: String = JSON.stringify(_scatter.to_dictionary())
	var stored: String = FileAccess.get_file_as_string(VegetationScatter.OUT_PATH)
	assert_true(fresh == stored, "re-running the scatter with the same seed reproduces content_src/world/out/vegetation.json; %s" % _first_difference(fresh, stored))


## Where two recipe files part, for the log of a machine nobody can look at.
func _first_difference(fresh: String, stored: String) -> String:
	var new_parts: PackedStringArray = fresh.split(",")
	var old_parts: PackedStringArray = stored.split(",")
	if new_parts.size() != old_parts.size():
		return "%d values, stored %d" % [new_parts.size(), old_parts.size()]
	var found: PackedStringArray = PackedStringArray()
	for i: int in range(new_parts.size()):
		if new_parts[i] != old_parts[i]:
			found.append("%d: %s, stored %s" % [i, new_parts[i], old_parts[i]])
	return "%d values differ: %s" % [found.size(), " | ".join(found.slice(0, 40))]


func test_what_is_set_down_lies_lower() -> void:
	var rock: int = _scatter.species_names.find("rock-medium-1")
	_scatter.out_species = PackedInt32Array([rock, rock])
	_scatter.out_pos = PackedVector3Array([Vector3(28.74, 10.0, -86.35), Vector3(40.0, 10.0, -86.35)])
	_scatter.recipe["set_down"] = [["rock-medium-1", 28.74, -86.35, 1.9]]
	_scatter._set_down()
	assert_almost(_scatter.out_pos[0].y, 8.1, 0.001, "the named one goes down")
	assert_almost(_scatter.out_pos[1].y, 10.0, 0.001, "the other stays")


## P3-89: a rock on a slope is let in by the drop of the ground over its own foot, never past 60 % of its height.
func test_rocks_are_let_into_the_slope() -> void:
	assert_true(_scatter.scatter() > 0, "scatter")
	var rocks: int = 0
	var lowered: int = 0
	for i: int in range(_scatter.out_species.size()):
		var species: String = _scatter.species_names[_scatter.out_species[i]]
		if not species.begins_with("rock-"):
			continue
		rocks += 1
		var p: Vector3 = _scatter.out_pos[i]
		var down: float = _field.height_at(p.x, p.z) - p.y
		var height: float = _scatter.rock_outline(species)["height"]
		lowered += 1 if down > 0.01 else 0
		assert_true(down > -0.01 and down <= VegetationScatter.DEEPEST_SHARE * height * _scatter.out_scale[i] + 0.01,
				"%s at %.2f, %.2f: %.2f m down" % [species, p.x, p.z, down])
		# every side of the foot reaches the ground, unless the rock is in as far as it may go
		if down < VegetationScatter.DEEPEST_SHARE * height * _scatter.out_scale[i] - 0.01:
			var foot: PackedVector3Array = _scatter.rock_outline(species)["foot"]
			for corner: Vector3 in foot:
				var at: Vector3 = Basis(Vector3.UP, _scatter.out_yaw[i]) * (corner * _scatter.out_scale[i])
				var gap: float = p.y + at.y - _field.height_at(p.x + at.x, p.z + at.z)
				assert_true(gap <= maxf(at.y, 0.0) + 0.01, "%s at %.2f, %.2f: a side hangs %.2f m" % [species, p.x, p.z, gap])
	assert_true(rocks > 200 and lowered > 100, "%d rocks, %d let in" % [rocks, lowered])


## The committed data: what the recipe moves stands at its new place on the ground, and no more at the old one.
func test_what_is_moved_stands_at_its_new_place() -> void:
	for entry: Variant in JsonUtil.get_array(_scatter.recipe, "move"):
		var a: Array = entry
		var old: Vector2 = Vector2(JsonUtil.to_float(a[1]), JsonUtil.to_float(a[2]))
		var goal: Vector2 = Vector2(JsonUtil.to_float(a[3]), JsonUtil.to_float(a[4]))
		var there: int = 0
		var left: int = 0
		for item: Dictionary in _items:
			if item["name"] != str(a[0]):
				continue
			var at: Vector2 = Vector2(JsonUtil.get_float(item, "x"), JsonUtil.get_float(item, "z"))
			left += 1 if at.distance_to(old) < 0.05 else 0
			if at.distance_to(goal) < 0.05:
				there += 1
				var ground: float = _field.height_at(goal.x, goal.y)
				var y: float = JsonUtil.get_float(item, "y")
				if str(a[0]).begins_with("rock-"):    # a rock on a slope stands lower (P3-89)
					assert_true(y <= ground + 0.01 and y > ground - 4.0, "%s stands on the ground" % a[0])
				else:
					assert_almost(y, ground, 0.01, "%s stands on the ground" % a[0])
		assert_eq(there, 1, "one %s at %s" % [a[0], goal])
		assert_eq(left, 0, "no %s at %s any more" % [a[0], old])


func test_a_move_takes_one_thing_and_leaves_the_rest() -> void:
	var rock: int = _scatter.species_names.find("rock-medium-3")
	var other: int = _scatter.species_names.find("rock-medium-1")
	var place: Array[Vector3] = [Vector3(6.14, 1.0, 402.5), Vector3(6.14, 1.0, 402.5), Vector3(9.0, 1.0, 402.5), Vector3(20.0, 2.0, 310.0)]
	_scatter.out_species = PackedInt32Array([other, rock, rock, rock])
	_scatter.out_pos = PackedVector3Array(place)
	_scatter.out_yaw = PackedFloat32Array([0.5, 1.0, 1.5, 2.0])
	_scatter.out_scale = PackedFloat32Array([0.9, 1.3, 1.1, 1.7])
	_scatter.recipe["move"] = [["rock-medium-3", 6.14, 402.5, 7.7, 401.28]]
	assert_eq(_scatter._move(), 1, "one moved")
	var now: Vector3 = _scatter.out_pos[1]
	assert_almost(now.x, 7.7, 0.001, "x")
	assert_almost(now.z, 401.28, 0.001, "z")
	assert_almost(now.y, _field.height_at(7.7, 401.28), 0.002, "on the ground of the new place")
	for i: int in [0, 2, 3]:
		assert_eq(_scatter.out_pos[i], place[i], "thing %d stays" % i)
	assert_eq(_scatter.out_species, PackedInt32Array([other, rock, rock, rock]), "species")
	assert_eq(_scatter.out_yaw, PackedFloat32Array([0.5, 1.0, 1.5, 2.0]), "turning")
	assert_eq(_scatter.out_scale, PackedFloat32Array([0.9, 1.3, 1.1, 1.7]), "size")


## Writes three ERROR lines to the log, as it should.
func test_a_move_of_nothing_is_an_error_and_moves_nothing() -> void:
	var rock: int = _scatter.species_names.find("rock-medium-3")
	var place: Array[Vector3] = [Vector3(6.14, 1.0, 402.5), Vector3(9.0, 1.0, 300.0), Vector3(9.0, 1.0, 300.0)]
	_scatter.out_species = PackedInt32Array([rock, rock, rock])
	_scatter.out_pos = PackedVector3Array(place)
	_scatter.out_yaw = PackedFloat32Array([1.0, 1.0, 1.0])
	_scatter.out_scale = PackedFloat32Array([1.3, 1.3, 1.3])
	_scatter.recipe["move"] = [["rock-medium-3", 6.3, 402.5, 7.7, 401.28],      # nothing there
			["rock-medium-1", 6.14, 402.5, 7.7, 401.28],                        # another kind there
			["rock-medium-3", 9.0, 300.0, 7.7, 401.28]]                         # two there
	assert_eq(_scatter._move(), 0, "nothing moved")
	assert_eq(_scatter.out_pos, PackedVector3Array(place), "all stay")


## The arrival road's wood (MOOD-10), against the same wood without the swap.
func test_firs_become_tall_pines_only_where_the_recipe_says() -> void:
	var swaps: Array = JsonUtil.get_array(_scatter.recipe, "swap")
	assert_eq(swaps.size(), 1, "one area")
	_scatter.recipe["swap"] = []
	_scatter.scatter()
	var species: PackedInt32Array = _scatter.out_species.duplicate()
	var pos: PackedVector3Array = _scatter.out_pos.duplicate()
	var yaw: PackedFloat32Array = _scatter.out_yaw.duplicate()
	var size: PackedFloat32Array = _scatter.out_scale.duplicate()
	var groups_before: Vector2i = _groups()
	_scatter.recipe["swap"] = swaps
	_scatter._swap()
	assert_eq(_scatter.out_pos, pos, "places and count")
	var swap: Dictionary = swaps[0]
	var r: Array = JsonUtil.get_array(swap, "rect")
	for v: Variant in r:
		assert_almost(fposmod(JsonUtil.to_float(v), VegetationField.COARSE_SIZE), 0.0, 0.001, "the area lies on the grid of the coarse cells")
	var rect: Rect2 = Rect2(JsonUtil.to_float(r[0]), JsonUtil.to_float(r[1]), JsonUtil.to_float(r[2]), JsonUtil.to_float(r[3]))
	var pairs: Dictionary = JsonUtil.get_dict(swap, "species")
	var kept_species: String = JsonUtil.get_string(JsonUtil.get_dict(swap, "keep"), "species")
	var tall: int = 0
	var kept: int = 0
	var wrong: int = 0
	for i: int in range(species.size()):
		var was: String = _scatter.species_names[species[i]]
		var now: String = _scatter.species_names[_scatter.out_species[i]]
		var inside: bool = rect.has_point(Vector2(pos[i].x, pos[i].z))
		if not inside or not pairs.has(was):
			wrong += 1 if now != was or _scatter.out_scale[i] != size[i] or _scatter.out_yaw[i] != yaw[i] else 0
		elif now == was:
			kept += 1
			wrong += 1 if was != kept_species or _scatter.out_scale[i] >= size[i] or _scatter.out_yaw[i] != yaw[i] else 0
		else:
			tall += 1
			wrong += 1 if now != str(pairs[was]) else 0
	assert_eq(wrong, 0, "only the named firs in the area change")
	assert_true(tall > 300, "%d tall pines" % tall)
	assert_true(kept > 0, "%d low firs stay" % kept)
	var groups: Vector2i = _groups()
	assert_true(groups.x <= groups_before.x and groups.y <= groups_before.y, "no multimesh more than with the firs %s %s" % [groups, groups_before])


## MultiMeshes the wood needs: species and cell, for the 16 m and the 32 m cells.
func _groups() -> Vector2i:
	var fine: Dictionary = {}
	var coarse: Dictionary = {}
	for i: int in range(_scatter.out_species.size()):
		var p: Vector3 = _scatter.out_pos[i]
		fine[Vector3i(_scatter.out_species[i], floori(p.x / _scatter.cell_size), floori(p.z / _scatter.cell_size))] = true
		coarse[Vector3i(_scatter.out_species[i], floori(p.x / VegetationField.COARSE_SIZE), floori(p.z / VegetationField.COARSE_SIZE))] = true
	return Vector2i(fine.size(), coarse.size())


func test_a_swap_keeps_place_and_turning() -> void:
	var fir: int = _scatter.species_names.find("pine-1")
	var tall: int = _scatter.species_names.find("pine-tall-2")
	var other: int = _scatter.species_names.find("fern-1")
	var place: Array[Vector3] = [Vector3(10.0, 1.0, 300.0), Vector3(10.0, 1.0, 100.0), Vector3(12.0, 1.0, 300.0), Vector3(20.0, 2.0, 310.0)]
	_scatter.out_species = PackedInt32Array([fir, fir, other, fir])
	_scatter.out_pos = PackedVector3Array(place)
	_scatter.out_yaw = PackedFloat32Array([0.5, 1.0, 1.5, 2.0])
	_scatter.out_scale = PackedFloat32Array([0.9, 1.0, 1.1, 1.7])
	var swap: Dictionary = JsonUtil.get_array(_scatter.recipe, "swap")[0]
	swap["vary_m"] = 0.0                             # the swap alone; how neighbours are varied is the next test's
	_scatter._swap()
	assert_eq(_scatter.out_species, PackedInt32Array([tall, fir, other, tall]), "only the firs in the area")
	assert_eq(_scatter.out_pos, PackedVector3Array(place), "places")
	assert_eq(_scatter.out_yaw, PackedFloat32Array([0.5, 1.0, 1.5, 2.0]), "turning")
	assert_almost(_scatter.out_scale[0], 0.76, 0.001, "the smallest fir is the smallest pine")
	assert_almost(_scatter.out_scale[3], 1.14, 0.001, "the biggest the biggest")
	assert_almost(_scatter.out_scale[1], 1.0, 0.001, "a fir outside keeps its size")


## The same fork must not be recognised twice in one view: near neighbours of one model stand turned or sized apart.
func test_neighbours_of_one_model_do_not_look_alike() -> void:
	_scatter.scatter()
	var pairs: int = 0
	var alike: int = 0
	for i: int in range(_scatter.out_species.size()):
		if not _scatter.species_names[_scatter.out_species[i]].begins_with("pine-tall"):
			continue
		for j: int in range(i):
			if _scatter.out_species[j] == _scatter.out_species[i] and _scatter.out_pos[i].distance_to(_scatter.out_pos[j]) < 8.0:
				pairs += 1
				var turn: float = absf(angle_difference(_scatter.out_yaw[i], _scatter.out_yaw[j]))
				if turn < deg_to_rad(30.0) and absf(_scatter.out_scale[i] - _scatter.out_scale[j]) < 0.08:
					alike += 1
	assert_true(pairs > 50, "pairs of one model within 8 m (%d)" % pairs)
	assert_true(float(alike) <= float(pairs) * 0.02, "%d of %d pairs look alike" % [alike, pairs])


func test_the_tall_pines_keep_their_budget_and_a_narrow_trunk() -> void:
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/forged/nature/report.json"))
	for i: int in range(1, 4):
		var id: String = "pine-tall-%d" % i
		var tris: Dictionary = JsonUtil.get_dict(JsonUtil.get_dict(report, id), "lod_tris")
		assert_true(JsonUtil.get_int(tris, "lod0") <= 1600, id)
		assert_true(JsonUtil.get_int(tris, "lod1") <= 880, id)
		assert_true(JsonUtil.get_int(tris, "lod2") <= 450, id)
		var root: Node = (load("res://scenes/props/nature/%s.tscn" % id) as PackedScene).instantiate()
		var shape: CylinderShape3D = (root.get_node("Trunk/Shape") as CollisionShape3D).shape as CylinderShape3D
		assert_true(shape.radius > 0.2 and shape.radius < 0.45, "%s: a walker is stopped at the trunk, not at its foot (%.2f m)" % [id, shape.radius])
		root.free()


func test_scatter_is_deterministic() -> void:
	# Two fresh scatters over the first two zones only: the full recipe (~27k items) takes about
	# 30 s a run, and determinism does not depend on how many zones are scattered.
	var one: VegetationScatter = VegetationScatter.create(_field)
	var again: VegetationScatter = VegetationScatter.create(_field)
	var zones: Array = JsonUtil.get_array(one.recipe, "zones")
	one.recipe["zones"] = zones.slice(0, 2)
	again.recipe["zones"] = JsonUtil.get_array(again.recipe, "zones").slice(0, 2)
	assert_true(one.scatter() > 0, "the first zones scatter something")
	again.scatter()
	assert_eq(one.out_species, again.out_species, "species identical")
	assert_eq(one.out_pos, again.out_pos, "positions identical")
	assert_eq(one.out_scale, again.out_scale, "scales identical")


func test_cells_hold_their_instances() -> void:
	for it: Dictionary in _items:
		var x: float = it["x"]
		var z: float = it["z"]
		assert_eq(floori(x / 16.0), it["cx"], "cell x of %s" % it["name"])
		assert_eq(floori(z / 16.0), it["cz"], "cell z of %s" % it["name"])
		if failures.size() > 3:
			return


func test_nothing_on_a_road() -> void:
	# Brute force against our own 1 m polylines of every road (centre line), not the scatter's index.
	var roads: Array[Dictionary] = _roads()
	var checked: int = 0
	for n: int in range(_items.size()):
		var it: Dictionary = _items[n]
		var species_name: String = it["name"]
		var small: bool = species_name.begins_with("fern") or species_name.begins_with("grass")
		if small and n % 4 != 0:
			continue
		checked += 1
		var px: float = it["x"]
		var pz: float = it["z"]
		var p: Vector2 = Vector2(px, pz)
		for road: Dictionary in roads:
			var half: float = road["half"]
			var pts: PackedVector2Array = road["pts"]
			for k: int in range(pts.size() - 1):
				if absf(pts[k].x - p.x) > 30.0 or absf(pts[k].y - p.y) > 30.0:
					continue
				var d: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[k], pts[k + 1]))
				if d < half + 2.0:
					fail("%s at (%.1f, %.1f) is %.2f m from %s (needs %.2f)" % [species_name, p.x, p.y, d, road["id"], half + 2.0])
					return
	assert_true(checked > 2000, "checked %d instances against the roads" % checked)


func _authored_keys(recipe: Dictionary) -> Dictionary:
	var keys: Dictionary = {}
	var path: String = JsonUtil.get_string(recipe, "authored")
	if path == "" or not FileAccess.file_exists(path):
		return keys
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var root: Dictionary = parsed
	for entry: Variant in JsonUtil.get_array(root, "trees"):
		var a: Array = entry
		keys["%s|%.2f|%.2f" % [str(a[0]), JsonUtil.to_float(a[1]), JsonUtil.to_float(a[2])]] = true
	return keys


func test_nothing_inside_a_poi_keep_out() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POIS_PATH))
	var root: Dictionary = parsed
	var recipe_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(VegetationScatter.RECIPE_PATH))
	var recipe: Dictionary = recipe_parsed
	var keep_extra: float = JsonUtil.get_float(recipe, "poi_keepout_extra", 6.0)
	assert_true(keep_extra >= 4.0, "keep-out margin is set")
	var authored: Dictionary = _authored_keys(recipe)
	for entry: Variant in JsonUtil.get_array(root, "pois"):
		var poi: Dictionary = entry
		var radius: float = JsonUtil.get_float(poi, "radius")
		if radius <= 0.0:
			continue
		var c: Vector2 = Vector2(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"))
		for it: Dictionary in _items:
			var species_info: Dictionary = JsonUtil.get_dict(JsonUtil.get_dict(recipe, "species"), str(it["name"]))
			if JsonUtil.get_string(species_info, "keepout") == "footprint":
				continue  # understory dresses the yards; it keeps out of the building footprints instead
			if authored.has("%s|%.2f|%.2f" % [it["name"], it["x"], it["z"]]):
				continue  # hand-placed yard trees (author_dressing.py) stand inside the plots on purpose
			var ix: float = it["x"]
			var iz: float = it["z"]
			var d: float = Vector2(ix, iz).distance_to(c)
			if d < radius + keep_extra - 0.001:
				fail("%s at (%.1f, %.1f) is %.1f m from %s (keep-out %.1f)" % [it["name"], ix, iz, d, poi["id"], radius + keep_extra])
				return


func test_nothing_on_a_hole_or_outside_the_slice() -> void:
	var holes: int = 0
	for it: Dictionary in _items:
		var x: float = it["x"]
		var z: float = it["z"]
		if _field.is_hole_at(x, z):
			holes += 1
		var in_a: bool = x >= -123.0 and x <= 251.0 and z >= -123.0 and z <= 315.0
		var in_b: bool = x >= -59.0 and x <= 59.0 and z >= 300.0 and z <= 507.0
		if not (in_a or in_b):
			fail("%s at (%.1f, %.1f) is outside the slice margin" % [it["name"], x, z])
			return
	assert_eq(holes, 0, "no instance on a hole")


func test_zones_are_populated() -> void:
	var forest: int = 0
	var road_trees: int = 0
	var square_ring_small: int = 0
	for it: Dictionary in _items:
		var species_name: String = it["name"]
		var x: float = it["x"]
		var z: float = it["z"]
		var tree: bool = species_name.begins_with("pine") or species_name.begins_with("dead")
		if tree and x > 30.0 and z > 110.0 and Vector2(x, z).length() > 120.0:
			forest += 1
		if tree and z > 130.0 and z < 460.0 and absf(x) < 50.0:
			road_trees += 1
		if (species_name.begins_with("grass") or species_name.begins_with("fern")) and Vector2(x, z).length() < 160.0:
			square_ring_small += 1
	assert_true(forest > 600, "SE forest has trees (%d)" % forest)
	assert_true(road_trees > 100, "the arrival road has trees (%d)" % road_trees)
	assert_true(square_ring_small > 100, "village edge has grass and ferns (%d)" % square_ring_small)


func _roads() -> Array[Dictionary]:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROADS_PATH))
	var root: Dictionary = parsed
	var out: Array[Dictionary] = []
	for entry: Variant in JsonUtil.get_array(root, "roads"):
		var road: Dictionary = entry
		var ctrl: PackedVector2Array = PackedVector2Array()
		for p: Variant in JsonUtil.get_array(road, "points"):
			var pa: Array = p
			ctrl.append(Vector2(JsonUtil.to_float(pa[0]), JsonUtil.to_float(pa[1])))
		out.append({"id": JsonUtil.get_string(road, "id"), "half": JsonUtil.get_float(road, "width") * 0.5,
				"pts": VegetationScatter.catmull(ctrl, 1.0)})
	return out
