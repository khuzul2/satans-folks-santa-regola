extends TestCase
## LOOK-3 and LOOK-7: the sheds, branch fences, dry stone wall and fallen trunks stand clear of every road and door, no
## tree grows through them, the trunks cannot be walked through, and the way out of the square stays open.

const PIECES: Array[String] = ["shed_", "wattle_", "dry_wall_", "fallen_trunk_"]
const DOORS_PATH: String = "res://content_src/world/out/doors.json"
const DOOR_CLEAR_M: float = 1.2
const BODY_M: float = 0.35
const WALL_OVER_M: float = 0.15   # the lane past the west churchyard wall ran 7 cm into it already before the pieces changed

var _boxes: Array[Dictionary] = []   # {name, at: Vector2, yaw: float (rad), half: Vector2, mid_x: float}
var _pois: Dictionary = {}
var _world: Node3D


func before_each() -> void:
	var pois: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content_src/world/pois.json"))
	_pois.clear()
	for p: Variant in JsonUtil.get_array(pois, "pois"):
		var poi: Dictionary = p
		_pois[JsonUtil.get_string(poi, "id")] = poi
	_boxes.clear()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DressingField.DATA_PATH))
	var meshes: Array = JsonUtil.get_array(data, "meshes")
	for g: Variant in JsonUtil.get_array(data, "groups"):
		var group: Dictionary = g
		var poi_id: String = JsonUtil.get_string(group, "poi")
		for it: Variant in JsonUtil.get_array(group, "items"):
			var a: Array = it
			var mesh: Dictionary = meshes[roundi(JsonUtil.to_float(a[0]))]
			var name: String = JsonUtil.get_string(mesh, "path").get_file().get_basename()
			if not PIECES.any(func(k: String) -> bool: return name.begins_with(k)):
				continue
			var box: Array = JsonUtil.get_array(mesh, "solid_box")
			var scl: float = JsonUtil.to_float(a[5])
			var at: Vector2 = Vector2(JsonUtil.to_float(a[1]), JsonUtil.to_float(a[2]))
			var yaw: float = deg_to_rad(JsonUtil.to_float(a[4]))
			if poi_id != "":
				at = _world_of(poi_id, at)
				yaw += deg_to_rad(JsonUtil.get_float(_poi(poi_id), "yaw"))
			_boxes.append({"name": name, "poi": poi_id, "at": at, "yaw": yaw, "half": Vector2(JsonUtil.to_float(box[0]), JsonUtil.to_float(box[2])) * scl * 0.5,
					"mid_x": JsonUtil.to_float(box[3]) * scl if box.size() > 3 else 0.0})


func after_each() -> void:
	if _world != null:
		_world.queue_free()
		_world = null


func _poi(poi_id: String) -> Dictionary:
	var out: Dictionary = _pois[poi_id]
	return out


func _world_of(poi_id: String, local: Vector2) -> Vector2:
	var poi: Dictionary = _poi(poi_id)
	var turned: Vector3 = Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(poi, "yaw"))) * Vector3(local.x, 0.0, local.y)
	return Vector2(JsonUtil.get_float(poi, "x") + turned.x, JsonUtil.get_float(poi, "z") + turned.z)


## Distance from a ground point to a piece's collision box.
func _gap(box: Dictionary, p: Vector2) -> float:
	var at: Vector2 = box["at"]
	var half: Vector2 = box["half"]
	var yaw: float = box["yaw"]
	var local: Vector3 = Basis(Vector3.UP, -yaw) * Vector3(p.x - at.x, 0.0, p.y - at.y)
	var mid: float = box["mid_x"]
	var d: Vector2 = (Vector2(local.x - mid, local.z).abs() - half).max(Vector2.ZERO)
	return d.length()


func _nearest(p: Vector2) -> Dictionary:
	var best: float = INF
	var who: String = ""
	for box: Dictionary in _boxes:
		var d: float = _gap(box, p)
		if d < best:
			best = d
			who = "%s at %s" % [box["name"], box["at"]]
	return {"gap": best, "who": who}


func test_the_pieces_are_there() -> void:
	var sheds: int = 0
	var trunks: int = 0
	for box: Dictionary in _boxes:
		sheds += 1 if str(box["name"]).begins_with("shed_") else 0
		trunks += 1 if str(box["name"]).begins_with("fallen_trunk_") else 0
	assert_eq(sheds, 4)
	assert_eq(trunks, 11)


## The yards of the square's row houses reach up to the church: none of their fences or walls stands among the graves.
func test_no_house_fence_runs_through_the_churchyard() -> void:
	var yard: Rect2 = Rect2(-14.6, -55.4, 29.2, 29.8)
	for box: Dictionary in _boxes:
		var name: String = box["name"]
		var poi_id: String = box["poi"]
		var at: Vector2 = box["at"]
		if poi_id.begins_with("poi_square_row_") and (name.begins_with("wattle_") or name.begins_with("dry_wall_")):
			assert_false(yard.has_point(at), "%s of %s in the churchyard at %s" % [name, poi_id, at])


## Godot keeps an old import of a model whose .glb did not change: a model without its materials is plain pale faces.
func test_every_surface_of_the_new_models_has_a_forged_material() -> void:
	var names: Array[String] = []
	for file: String in DirAccess.get_files_at("res://assets/forged/props"):
		if file.ends_with(".glb") and PIECES.any(func(k: String) -> bool: return file.begins_with(k)):
			names.append(file)
	assert_eq(names.size(), 12, "%s" % [names])
	for file: String in names:
		var model: Node = (load("res://assets/forged/props/" + file) as PackedScene).instantiate()
		var surfaces: int = 0
		for node: Node in model.find_children("*", "MeshInstance3D", true, false) + [model]:
			var mi: MeshInstance3D = node as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for i: int in range(mi.mesh.get_surface_count()):
				surfaces += 1
				var material: Material = mi.get_active_material(i)
				var path: String = material.resource_path if material != null else ""
				assert_true(path.begins_with("res://assets/forged/materials/"), "%s surface %d: '%s'" % [file, i, path])
		assert_true(surfaces > 0, "%s has surfaces" % file)
		model.free()


func test_every_road_and_lane_stays_open() -> void:
	var roads: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content_src/world/roads.json"))
	for entry: Variant in JsonUtil.get_array(roads, "roads"):
		var road: Dictionary = entry
		var pts: PackedVector2Array = PackedVector2Array()
		for p: Variant in JsonUtil.get_array(road, "points"):
			var pa: Array = p
			pts.append(Vector2(JsonUtil.to_float(pa[0]), JsonUtil.to_float(pa[1])))
		var half: float = JsonUtil.get_float(road, "width") * 0.5
		for q: Vector2 in VegetationScatter.catmull(pts, 0.5):
			var n: Dictionary = _nearest(q)
			var gap: float = n["gap"]
			assert_true(gap >= half - WALL_OVER_M, "%s narrows the road at %s: %.2f of %.2f" % [n["who"], q, n["gap"], half])


func test_every_door_stays_free() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DOORS_PATH))
	var doors: Dictionary = JsonUtil.get_dict(data, "doors")
	for poi_id: Variant in doors.keys():
		if not _pois.has(str(poi_id)):
			continue
		for d: Variant in JsonUtil.get_array(doors, str(poi_id)):
			var a: Array = d
			var n: Dictionary = _nearest(_world_of(str(poi_id), Vector2(JsonUtil.to_float(a[0]), JsonUtil.to_float(a[1]))))
			var gap: float = n["gap"]
			assert_true(gap >= DOOR_CLEAR_M, "%s before the door of %s: %.2f m" % [n["who"], poi_id, n["gap"]])


func test_no_tree_grows_through_a_shed_or_a_new_trunk_or_the_wall_behind_the_church() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VegetationScatter.OUT_PATH))
	var names: Array = JsonUtil.get_array(data, "species")
	var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VegetationScatter.RECIPE_PATH))
	var species: Dictionary = JsonUtil.get_dict(recipe, "species")
	for cell: Variant in JsonUtil.get_array(data, "cells"):
		var at_cell: Dictionary = cell
		var d: Array = JsonUtil.get_array(at_cell, "d")
		for i: int in range(0, d.size() - 5, 6):
			var kind: String = str(names[JsonUtil.to_int(d[i])])
			if JsonUtil.get_string(JsonUtil.get_dict(species, kind), "kind") != "tree":
				continue
			var p: Vector2 = Vector2(JsonUtil.to_float(d[i + 1]), JsonUtil.to_float(d[i + 3]))
			for box: Dictionary in _boxes:
				var name: String = box["name"]
				var at: Vector2 = box["at"]
				if name.begins_with("shed_") or name.begins_with("fallen_trunk_") or (name.begins_with("dry_wall_") and absf(at.y + 55.2) < 0.5 and absf(at.x) < 15.0):
					assert_true(_gap(box, p) > 0.1, "%s grows through %s at %s" % [kind, name, at])


func test_the_trunks_stop_a_walker_at_the_chest() -> void:
	var trunks: int = 0
	for box: Dictionary in _boxes:
		if str(box["name"]).begins_with("fallen_trunk_"):
			trunks += 1
			var half: Vector2 = box["half"]
			assert_true(half.x > 2.0, "%s has a collider along the trunk" % box["name"])
	assert_eq(trunks, 11)


## The navigation meshes are baked from the terrain alone, so a path that crosses a solid piece would leave an enemy
## pushing against it. The fences and walls that took the old ones' places are as before; nothing that stands where nothing
## solid stood (sheds, trunks, the wall behind the church) may lie on a path from the square or the church path.
func test_enemy_paths_out_of_the_square_and_the_church_path_cross_nothing_new() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var field: HeightField = HeightField.load_default()
	_world = (load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene).instantiate() as Node3D
	tree.root.add_child(_world)
	var map: RID = tree.root.world_3d.navigation_map
	var square: Dictionary = _poi("poi_square")
	var church: Dictionary = _poi("poi_church")
	var starts: Array[Vector2] = [Vector2(JsonUtil.get_float(square, "x"), JsonUtil.get_float(square, "z")),
			Vector2(JsonUtil.get_float(church, "x"), JsonUtil.get_float(church, "z") + 16.0)]
	var goals: Array[Vector2] = []
	for id: Variant in _pois.keys():
		var at: Vector2 = Vector2(JsonUtil.get_float(_poi(str(id)), "x"), JsonUtil.get_float(_poi(str(id)), "z"))
		if at.distance_to(starts[0]) < 140.0 and at.distance_to(starts[0]) > 5.0:
			goals.append(at)
	var ready: int = 0
	while ready < 900 and NavigationServer3D.map_get_path(map, _on(field, starts[0]), _on(field, goals[0]), true).size() < 2:
		NavigationServer3D.map_force_update(map)
		await tree.physics_frame
		ready += 1
	var all: Array[Dictionary] = _boxes
	_boxes = all.filter(func(b: Dictionary) -> bool: return _is_new(b))
	assert_true(_boxes.size() > 25, "new pieces (%d)" % _boxes.size())
	var walked: int = 0
	for start: Vector2 in starts:
		for goal: Vector2 in goals:
			var path: PackedVector3Array = NavigationServer3D.map_get_path(map, _on(field, start), _on(field, goal), true)
			walked += 1 if path.size() >= 2 else 0
			var hit: String = ""
			for i: int in range(path.size() - 1):
				var a: Vector2 = Vector2(path[i].x, path[i].z)
				var b: Vector2 = Vector2(path[i + 1].x, path[i + 1].z)
				var steps: int = maxi(1, ceili(a.distance_to(b) / 0.25))
				for k: int in range(steps + 1):
					var n: Dictionary = _nearest(a.lerp(b, float(k) / float(steps)))
					var gap: float = n["gap"]
					if gap < BODY_M and hit == "":
						hit = "%s (path at %s)" % [n["who"], a.lerp(b, float(k) / float(steps))]
			assert_eq(hit, "", "from %s to %s" % [start, goal])
	assert_true(walked > 10, "paths found (%d)" % walked)


func _is_new(box: Dictionary) -> bool:
	var name: String = box["name"]
	var at: Vector2 = box["at"]
	return name.begins_with("shed_") or name.begins_with("fallen_trunk_") or (name.begins_with("dry_wall_") and absf(at.y + 55.2) < 0.5)


func _on(field: HeightField, p: Vector2) -> Vector3:
	return Vector3(p.x, field.height_at(p.x, p.y), p.y)
