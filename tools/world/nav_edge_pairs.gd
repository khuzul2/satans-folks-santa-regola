class_name NavEdgePairs
extends Node
## Finds which neighbouring chunk navigation meshes make the map report "edge error(s)" (PM1-R2-T): every pair of
## adjacent chunks goes into a map of its own; the warning lands in the log right after the "[PAIR]" line.
## Run: python tools/gd.py tool res://tools/world/nav_edge_pairs.tscn

func _ready() -> void:
	var tree: SceneTree = get_tree()
	var default_map: RID = tree.root.world_3d.navigation_map
	var margin: float = NavigationServer3D.map_get_edge_connection_margin(default_map)
	var cell: float = NavigationServer3D.map_get_cell_size(default_map)
	print("[PAIR] default map scale=%.3f margin=%.3f cell=%.3f" % [NavigationServer3D.map_get_merge_rasterizer_cell_scale(default_map), margin, cell])
	var chunks: Array[Vector2i] = TerrainConsts.slice_chunks()
	var meshes: Dictionary = {}
	for key: Vector2i in chunks:
		meshes[key] = load(ChunkNav.nav_path(key.x, key.y)) as NavigationMesh
	var pairs: Array[Array] = []
	for key: Vector2i in chunks:
		pairs.append([key])
	for key: Vector2i in chunks:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			if meshes.has(key + d):
				pairs.append([key, key + d])
	for pair: Array in pairs:
		var a: Vector2i = pair[0]
		var b: Vector2i = pair[pair.size() - 1]
		var map: RID = NavigationServer3D.map_create()
		NavigationServer3D.map_set_cell_size(map, cell)
		NavigationServer3D.map_set_edge_connection_margin(map, margin)
		NavigationServer3D.map_set_merge_rasterizer_cell_scale(map, TerrainConsts.NAV_MERGE_CELL_SCALE)
		NavigationServer3D.map_set_active(map, true)
		var regions: Array[RID] = []
		for key: Vector2i in pair:
			var region: RID = NavigationServer3D.region_create()
			NavigationServer3D.region_set_map(region, map)
			var nm: NavigationMesh = meshes[key]
			NavigationServer3D.region_set_navigation_mesh(region, nm)
			NavigationServer3D.region_set_transform(region, Transform3D(Basis.IDENTITY, TerrainConsts.chunk_origin(key.x, key.y)))
			regions.append(region)
		print("[PAIR] %s %s" % [a, b])
		NavigationServer3D.map_force_update(map)
		await tree.physics_frame
		await tree.physics_frame
		NavigationServer3D.map_force_update(map)
		await tree.physics_frame
		for r: RID in regions:
			NavigationServer3D.free_rid(r)
		NavigationServer3D.free_rid(map)
	print("[PAIR] done")
	tree.quit(0)
