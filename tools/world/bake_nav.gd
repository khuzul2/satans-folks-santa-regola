class_name BakeNav
extends Node
## Bakes one navigation mesh per slice chunk from the terrain collision geometry (the same height
## samples and hole cuts as the HeightMapShape3D), saves it as c_{ix}_{iz}_nav.res next to the
## chunk, and makes the chunk scene refer to it through a NavigationRegion3D named "Nav".
## Neighbour chunks are fed in as border geometry and the bake is clipped to the chunk box, so
## neighbouring meshes meet on the chunk edge and merge by edge connection margin.
## P3-103: the solids of the instanced world (NavSolids) are baked in, and walkable islands on roofs, tables and in
## shut houses are taken out again (NavIslands).
## Run: tools/world/bake_village.sh (this, then export_places and bake_routes; after build_terrain; idempotent)

const AGENT_RADIUS: float = 0.4
const AGENT_HEIGHT: float = 1.75       # 7 voxels; what hangs higher does not block (1.8 would be rounded up to 2 m)
const AGENT_MAX_SLOPE: float = 45.0
const AGENT_MAX_CLIMB: float = 0.35
const CELL_SIZE: float = 0.25      # must equal the navigation map cell size (project default)
const CELL_HEIGHT: float = 0.25
const BORDER_SIZE: float = 2.0
const GEOMETRY_MARGIN: int = 6     # metres of neighbour terrain fed in around the chunk
const BOX_Y_MIN: float = -60.0
const BOX_Y_SIZE: float = 300.0

var _field: HeightField
var _solids: NavSolids
var _passages: Array[PackedVector3Array] = []   # [from, to] in world coordinates, on the ground
var _existing: Dictionary = {}
var _polys_total: int = 0
var _bytes_total: int = 0


func _ready() -> void:
	var started: int = Time.get_ticks_msec()
	var ok: bool = await _bake_all()
	print("[BAKE] nav ok=%s chunks=%d polygons=%d res_kb=%.1f time_ms=%d" % [
		ok, _existing.size(), _polys_total, _bytes_total / 1024.0, Time.get_ticks_msec() - started])
	get_tree().quit(0 if ok else 1)


func _bake_all() -> bool:
	_field = HeightField.load_default()
	if _field == null:
		return false
	var chunks: Array[Vector2i] = TerrainConsts.slice_chunks()
	for key: Vector2i in chunks:
		_existing[key] = true
	var keep: Array[Vector3] = await _collect_solids()
	var meshes: Dictionary[Vector2i, NavigationMesh] = {}
	for key: Vector2i in chunks:
		var mesh: NavigationMesh = _bake_chunk(key.x, key.y)
		if mesh == null or mesh.get_polygon_count() == 0:
			push_error("BakeNav: no navigation polygons for %s" % TerrainConsts.chunk_name(key.x, key.y))
			return false
		meshes[key] = mesh
	var islands: NavIslands = NavIslands.new()
	islands.prune(meshes, keep)
	islands.kept_areas.sort()
	islands.kept_areas.reverse()
	print("[BAKE] nav islands dropped=%d (%.0f m2) kept=%s" % [islands.dropped, islands.dropped_area,
			islands.kept_areas.map(func(a: float) -> int: return roundi(a))])
	for key: Vector2i in chunks:
		var mesh: NavigationMesh = meshes[key]
		var path: String = ChunkNav.nav_path(key.x, key.y)
		mesh.take_over_path(path)
		ResourceSaver.save(mesh, path)
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		_bytes_total += file.get_length()
		file.close()
		_polys_total += mesh.get_polygon_count()
		print("[BAKE] %s polygons=%d" % [TerrainConsts.chunk_name(key.x, key.y), mesh.get_polygon_count()])
	for key: Vector2i in chunks:
		if not _patch_scene(key.x, key.y):
			return false
	return true


## Instances the whole slice once, reads its colliders, and returns the points whose islands stay.
func _collect_solids() -> Array[Vector3]:
	var world: Node3D = (load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene).instantiate() as Node3D
	add_child(world)
	await get_tree().physics_frame
	_solids = NavSolids.new(_field)
	for part: String in ["Places", "Boundary"]:
		_solids.collect(world.get_node(part))
	print("[BAKE] nav solids shapes=%d obstructions=%d" % [_solids.shape_count, _solids.obstruction_count])
	var keep: Array[Vector3] = []
	var doors: Dictionary[StringName, VillagePlacesSource.Door3] = VillagePlacesSource.doors(world)
	for entry: Dictionary in VillagePlacesSource.read():
		if not JsonUtil.get_bool(entry, "island"):
			continue
		var at: Variant = VillagePlacesSource.resolve(entry, JsonUtil.get_array(entry, "at"), world, doors)
		if at != null:
			var p: Vector3 = at
			keep.append(Vector3(p.x, _field.height_at(p.x, p.z), p.z))
	for entry: Dictionary in VillagePlacesSource.read("passages"):
		var ends: PackedVector3Array = PackedVector3Array()
		for side: String in ["from", "to"]:
			var at: Variant = VillagePlacesSource.resolve(entry, JsonUtil.get_array(entry, side), world, doors)
			if at != null:
				var p: Vector3 = at
				ends.append(Vector3(p.x, _field.height_at(p.x, p.z), p.z))
		if ends.size() == 2:
			_passages.append(ends)
			keep.append_array(ends)      # what lies behind a passage is joined to the ground outside
	world.free()
	return keep


func _make_settings() -> NavigationMesh:
	var mesh: NavigationMesh = NavigationMesh.new()
	mesh.cell_size = CELL_SIZE
	mesh.cell_height = CELL_HEIGHT
	mesh.agent_radius = AGENT_RADIUS
	mesh.agent_height = AGENT_HEIGHT
	mesh.agent_max_slope = AGENT_MAX_SLOPE
	mesh.agent_max_climb = AGENT_MAX_CLIMB
	mesh.border_size = BORDER_SIZE
	# The baked mesh is trimmed by border_size on every side of this box, so grow it to land on the chunk edge.
	mesh.filter_baking_aabb = AABB(Vector3(-BORDER_SIZE, BOX_Y_MIN, -BORDER_SIZE),
		Vector3(TerrainConsts.CHUNK_SIZE + 2.0 * BORDER_SIZE, BOX_Y_SIZE, TerrainConsts.CHUNK_SIZE + 2.0 * BORDER_SIZE))
	mesh.filter_baking_aabb_offset = Vector3.ZERO
	mesh.region_min_size = 2.0
	mesh.region_merge_size = 20.0
	mesh.edge_max_length = 0.0
	mesh.edge_max_error = 1.3
	mesh.vertices_per_polygon = 6.0
	mesh.detail_sample_distance = 6.0
	mesh.detail_sample_max_error = 1.0
	return mesh


func _bake_chunk(ix: int, iz: int) -> NavigationMesh:
	var mesh: NavigationMesh = _make_settings()
	var data: NavigationMeshSourceGeometryData3D = NavigationMeshSourceGeometryData3D.new()
	data.add_faces(_chunk_faces(ix, iz), Transform3D.IDENTITY)
	var origin: Vector3 = TerrainConsts.chunk_origin(ix, iz)
	var margin: float = BORDER_SIZE + GEOMETRY_MARGIN
	_solids.feed(data, AABB(origin + Vector3(-margin, BOX_Y_MIN, -margin),
			Vector3(TerrainConsts.CHUNK_SIZE + 2.0 * margin, BOX_Y_SIZE, TerrainConsts.CHUNK_SIZE + 2.0 * margin)), origin)
	NavigationServer3D.bake_from_source_geometry_data(mesh, data)
	return mesh


## Triangles of the chunk and a margin of existing neighbours, in chunk-local coordinates.
func _chunk_faces(ix: int, iz: int) -> PackedVector3Array:
	var faces: PackedVector3Array = PackedVector3Array()
	var cells: int = TerrainConsts.CHUNK_CELLS
	var gi: int = ix * cells
	var gj: int = iz * cells
	for fj: int in range(gj - GEOMETRY_MARGIN, gj + cells + GEOMETRY_MARGIN):
		for fi: int in range(gi - GEOMETRY_MARGIN, gi + cells + GEOMETRY_MARGIN):
			if fi < 0 or fj < 0 or fi >= TerrainConsts.SAMPLES - 1 or fj >= TerrainConsts.SAMPLES - 1:
				continue
			var owner_key: Vector2i = Vector2i(floori(float(fi) / cells), floori(float(fj) / cells))
			if not _existing.has(owner_key) or _field.is_hole_quad(fi, fj):
				continue
			var x: float = float(fi - gi)
			var z: float = float(fj - gj)
			var a: Vector3 = Vector3(x, _field.vertex_height(fi, fj), z)
			var b: Vector3 = Vector3(x + 1.0, _field.vertex_height(fi + 1, fj), z)
			var c: Vector3 = Vector3(x, _field.vertex_height(fi, fj + 1), z + 1.0)
			var d: Vector3 = Vector3(x + 1.0, _field.vertex_height(fi + 1, fj + 1), z + 1.0)
			faces.append_array(PackedVector3Array([a, b, c, b, d, c]))
	return faces


## Makes the chunk scene hold the Nav region and the links of the passages that start in it.
func _patch_scene(ix: int, iz: int) -> bool:
	var scene_path: String = "%s%s.tscn" % [TerrainConsts.CHUNK_DIR, TerrainConsts.chunk_name(ix, iz)]
	var packed: PackedScene = ResourceLoader.load(scene_path, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
	if packed == null:
		push_error("BakeNav: cannot load %s (run build_terrain first)" % scene_path)
		return false
	var root: Node3D = packed.instantiate() as Node3D
	var changed: bool = false
	if root.get_node_or_null(ChunkNav.REGION_NAME) == null:
		changed = ChunkNav.add_region_if_baked(root, ix, iz)
	for child: Node in root.get_children():
		if child is NavigationLink3D:
			root.remove_child(child)
			child.free()
			changed = true
	var origin: Vector3 = TerrainConsts.chunk_origin(ix, iz)
	var count: int = 0
	for ends: PackedVector3Array in _passages:
		if floori((ends[0].x - origin.x) / TerrainConsts.CHUNK_SIZE) != 0 or floori((ends[0].z - origin.z) / TerrainConsts.CHUNK_SIZE) != 0:
			continue
		var link: NavigationLink3D = NavigationLink3D.new()
		link.name = "Passage%d" % count
		link.start_position = ends[0] - origin
		link.end_position = ends[1] - origin
		root.add_child(link)
		link.owner = root
		count += 1
		changed = true
	if changed:
		var repacked: PackedScene = PackedScene.new()
		repacked.pack(root)
		repacked.take_over_path(scene_path)
		ResourceSaver.save(repacked, scene_path)
		ChunkNav.normalise_scene_text(scene_path)
	root.free()
	return true
