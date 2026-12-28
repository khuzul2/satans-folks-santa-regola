extends TestCase
## VIS-17: a baked place casts through shadow-only pieces cut on the ground plan. The pieces must be the very triangles of the
## mesh, each facing the same way and culled the same way, or a shadow would change.

const DIR: String = "res://scenes/world/buildings/%s"


func test_every_baked_mesh_casts_the_same_triangles_from_its_saved_pieces() -> void:
	var seen: int = 0
	var split_up: int = 0
	var levels: int = 0
	for file: String in DirAccess.get_files_at(DIR % ""):
		if not file.ends_with(ShadowPieces.MESH_END):
			continue
		var source: ArrayMesh = load(DIR % file) as ArrayMesh
		var pieces: ShadowSet = load(ShadowPieces.pieces_path(DIR % file)) as ShadowSet
		assert_true(pieces != null, file + ": baked with its shadow pieces (tools/world/bake_buildings.gd)")
		if pieces == null:
			continue
		assert_true(_faces(pieces.pieces) == _faces([source]), file + ": same triangles, winding and culled side")
		var kept: Array[int] = _levels([source])
		assert_eq(_levels(pieces.pieces), kept, file + ": distance levels kept")
		levels += kept.size()
		seen += 1
		if pieces.pieces.size() > 1:
			split_up += 1
	assert_true(seen >= 20, "baked meshes found")
	assert_true(split_up >= 10, "wide meshes are cut up")
	assert_true(levels > 0, "the thatch has levels to keep")


func test_only_a_baked_building_mesh_is_taken_over() -> void:
	var root: Node3D = Node3D.new()
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.mesh = load(DIR % "poi_square__market_mesh.res")
	var glow: MeshInstance3D = MeshInstance3D.new()
	glow.mesh = load(DIR % "poi_church_glow.res")
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var other: MeshInstance3D = MeshInstance3D.new()
	other.mesh = BoxMesh.new()
	for child: MeshInstance3D in [mesh, glow, other]:
		root.add_child(child)
	ShadowPieces.apply(root)
	assert_eq(mesh.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "the drawn mesh casts no more")
	assert_true(mesh.get_child_count() > 1, "its pieces hang under it")
	for child: Node in mesh.get_children():
		assert_eq((child as MeshInstance3D).cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "pieces only cast")
	assert_eq(other.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "another mesh is left alone")
	assert_eq(glow.get_child_count() + other.get_child_count(), 0, "no pieces elsewhere")
	ShadowPieces.apply(root)
	assert_eq(mesh.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "a second pass does nothing")
	root.free()


## Every triangle as text: its corners in winding order (begun at the least), and the side its material culls. Sorted.
func _faces(meshes: Array) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for m: ArrayMesh in meshes:
		for s: int in m.get_surface_count():
			var arrays: Array = m.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var cull: int = BaseMaterial3D.CULL_BACK
			var base: BaseMaterial3D = m.surface_get_material(s) as BaseMaterial3D
			if base != null:
				cull = base.cull_mode
			for t: int in range(0, index.size(), 3):
				var c: PackedStringArray = [str(verts[index[t]]), str(verts[index[t + 1]]), str(verts[index[t + 2]])]
				var first: int = 0
				for k: int in [1, 2]:
					if c[k] < c[first]:
						first = k
				out.append("%d %s %s %s" % [cull, c[first], c[(first + 1) % 3], c[(first + 2) % 3]])
	out.sort()
	return out


## The corners of every distance level.
func _levels(meshes: Array) -> Array[int]:
	var out: Array[int] = []
	for m: ArrayMesh in meshes:
		for s: int in m.get_surface_count():
			var surface: Dictionary = RenderingServer.mesh_get_surface(m.get_rid(), s)
			var bytes: int = 2 if surface["vertex_count"] <= 65536 else 4
			for lod: Variant in surface.get("lods", []):
				var entry: Dictionary = lod
				var data: PackedByteArray = entry["index_data"]
				out.append(data.size() / bytes)
	out.sort()
	return out
