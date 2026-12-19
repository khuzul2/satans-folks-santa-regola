class_name NavEdgeProbe
extends Node
## Loads the static slice, lets the navigation map merge its regions, and prints where the path from the arrival point
## to each POI ends when it cannot reach it (PM1-R2-T debugging).
## Run: python tools/gd.py tool res://tools/world/nav_edge_probe.tscn

func _ready() -> void:
	var tree: SceneTree = get_tree()
	var field: HeightField = HeightField.load_default()
	var world: Node3D = (load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene).instantiate() as Node3D
	add_child(world)
	var map: RID = tree.root.world_3d.navigation_map
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(map, TerrainConsts.NAV_MERGE_CELL_SCALE)
	for k: int in range(300):
		NavigationServer3D.map_force_update(map)
		await tree.physics_frame
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content_src/world/pois.json"))
	var root: Dictionary = parsed
	var list: Array = root["pois"]
	var start: Vector3 = Vector3(0.0, field.height_at(0.0, 470.0), 470.0)
	for entry: Dictionary in list:
		var x: float = entry["x"]
		var z: float = entry["z"]
		if x < -128.0 or x > 256.0 or z < -128.0 or z > 320.0:
			continue
		var goal: Vector3 = Vector3(x, field.height_at(x, z), z)
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, start, goal, true)
		var last: Vector3 = path[path.size() - 1]
		var miss: float = Vector2(last.x, last.z).distance_to(Vector2(x, z))
		if miss > 1.5:
			print("[NAVPROBE] %s misses by %.1f, path ends at (%.1f, %.1f, %.1f)" % [str(entry["id"]), miss, last.x, last.y, last.z])
	var pts: Array[Vector2] = [Vector2(-62.0, -60.0), Vector2(-56.0, -60.0), Vector2(-62.0, -50.0), Vector2(-52.0, -50.0), Vector2(-62.0, -44.0), Vector2(-52.0, -44.0)]
	for pt: Vector2 in pts:
		var g: Vector3 = Vector3(pt.x, field.height_at(pt.x, pt.y), pt.y)
		var owner: RID = NavigationServer3D.map_get_closest_point_owner(map, g)
		var pth: PackedVector3Array = NavigationServer3D.map_get_path(map, start, g, true)
		var e: Vector3 = pth[pth.size() - 1]
		var reg: Node = null
		for node: Node in get_tree().root.find_children("Nav", "NavigationRegion3D", true, false):
			if (node as NavigationRegion3D).get_rid() == owner:
				reg = node.get_parent()
		print("[NAVPROBE] pt=%s region=%s reach_end=(%.1f,%.1f)" % [str(pt), str(reg.name) if reg != null else "?", e.x, e.z])
	print("[NAVPROBE] done")
	tree.quit(0)
