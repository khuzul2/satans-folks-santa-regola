class_name ShadowPieces
extends RefCounted
## VIS-17: a baked place is one merged mesh, so every sun cascade and every lamp that touches it drew all of it (the market:
## four times its 52 k triangles). Here the mesh stops casting and gets shadow-only copies of the same triangles, cut into
## pieces on the ground plan, so each shadow pass takes only what it reaches. The camera pass is not touched.
## Opaque, back-culled surfaces share one plain material per piece (depth needs no more), and so do opaque two-sided ones;
## cut-out and other materials keep their own. A surface with distance levels (the thatch) stays whole, with its levels and
## the bounds of the whole mesh, so that a shadow pass picks the same level as before.
## The copies are cut when a building is baked and saved next to its mesh (ShadowSet).

const PIECE_M: float = 10.0
const BAKED_DIR: String = "res://scenes/world/buildings/"
const MESH_END: String = "_mesh.res"
const SET_END: String = "_shadow.res"
## The shared depth materials: they are files, so that every building's pieces name the same two.
const PLAIN: Dictionary[int, String] = {
	BaseMaterial3D.CULL_BACK: "res://scenes/world/buildings/shadow_plain.tres",
	BaseMaterial3D.CULL_DISABLED: "res://scenes/world/buildings/shadow_plain_both.tres",
}
const MASTER_WORLD: String = "res://shaders/master_world.gdshader"     # cull_back, opaque, moves no vertex of a house


## Applies the rule to every baked building mesh at or under `root`.
static func apply(root: Node) -> void:
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if wants(mi):
			_split(mi)


static func wants(mi: MeshInstance3D) -> bool:
	if mi.mesh == null or mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON or mi.material_override != null:
		return false
	for s: int in mi.get_surface_override_material_count():
		if mi.get_surface_override_material(s) != null:
			return false
	var path: String = mi.mesh.resource_path
	return path.begins_with(BAKED_DIR) and path.ends_with(MESH_END)


static func _split(mi: MeshInstance3D) -> void:
	var source: ArrayMesh = mi.mesh as ArrayMesh
	var cut: ShadowSet = load(pieces_path(source.resource_path)) as ShadowSet
	if cut == null:
		return                       # the building casts as one mesh
	for i: int in cut.pieces.size():
		var piece: MeshInstance3D = MeshInstance3D.new()
		piece.name = "ShadowPiece_%d" % i
		piece.mesh = cut.pieces[i]
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		piece.layers = mi.layers
		if i == cut.whole:
			piece.custom_aabb = source.get_aabb()
		mi.add_child(piece)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Where the pieces of the building mesh at `mesh_path` lie.
static func pieces_path(mesh_path: String) -> String:
	return mesh_path.trim_suffix(MESH_END) + SET_END


## Cuts the shadow meshes of `source`.
static func pieces_of(source: ArrayMesh) -> ShadowSet:
	var box: AABB = source.get_aabb()
	var nx: int = maxi(1, ceili(box.size.x / PIECE_M))
	var nz: int = maxi(1, ceili(box.size.z / PIECE_M))
	var buckets: Dictionary[Vector2i, Dictionary] = {}       # cell -> {Material -> _Surface}
	var whole: ArrayMesh = ArrayMesh.new()
	for s: int in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(s)
		var material: Material = source.surface_get_material(s)
		var depth: Material = _depth_material(material)
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var lods: Dictionary[float, PackedInt32Array] = _lods_of(source, s)
		if not lods.is_empty():
			var all: _Surface = _Surface.new()
			all.take(arrays, index, depth != material)
			for edge: float in lods:
				lods[edge] = all.known(lods[edge])
			all.add_to(whole, depth, lods)
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var parts: Dictionary[Vector2i, PackedInt32Array] = {}     # cell -> the indices of its triangles
		for t: int in range(0, index.size(), 3):
			var mid: Vector3 = (verts[index[t]] + verts[index[t + 1]] + verts[index[t + 2]]) / 3.0 - box.position
			var cell: Vector2i = Vector2i(clampi(int(mid.x / box.size.x * nx) if box.size.x > 0.0 else 0, 0, nx - 1),
					clampi(int(mid.z / box.size.z * nz) if box.size.z > 0.0 else 0, 0, nz - 1))
			if not parts.has(cell):
				parts[cell] = PackedInt32Array()
			var part: PackedInt32Array = parts[cell]
			part.append_array(index.slice(t, t + 3))
			parts[cell] = part
		for cell: Vector2i in parts:
			if not buckets.has(cell):
				var none: Dictionary[Material, _Surface] = {}
				buckets[cell] = none
			var per: Dictionary[Material, _Surface] = buckets[cell]
			if not per.has(depth):
				per[depth] = _Surface.new()
			per[depth].take(arrays, parts[cell], depth != material)
	var result: ShadowSet = ShadowSet.new()
	for cell: Vector2i in buckets:
		var mesh: ArrayMesh = ArrayMesh.new()
		var per: Dictionary[Material, _Surface] = buckets[cell]
		for depth: Material in per:
			per[depth].add_to(mesh, depth)
		result.pieces.append(mesh)
	if whole.get_surface_count() > 0:
		result.whole = result.pieces.size()
		result.pieces.append(whole)
	return result


## The material a shadow pass needs for `material`: a shared plain one where only the triangles matter, else itself.
static func _depth_material(material: Material) -> Material:
	var cull: int = -1
	var shaded: ShaderMaterial = material as ShaderMaterial
	var base: BaseMaterial3D = material as BaseMaterial3D
	if shaded != null and shaded.shader != null and shaded.shader.resource_path == MASTER_WORLD:
		cull = BaseMaterial3D.CULL_BACK
	elif base != null and base.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not base.grow \
			and base.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED:
		cull = base.cull_mode
	return load(PLAIN[cull]) as Material if PLAIN.has(cull) else material


## The distance levels of one surface, as add_surface_from_arrays takes them (the engine gives them back only as bytes).
static func _lods_of(mesh: ArrayMesh, surface: int) -> Dictionary[float, PackedInt32Array]:
	var data: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	var out: Dictionary[float, PackedInt32Array] = {}
	var count: int = data.get("vertex_count", 0)
	var short: bool = count <= 65536
	for entry: Variant in data.get("lods", []):
		var lod: Dictionary = entry
		var bytes: PackedByteArray = lod["index_data"]
		var index: PackedInt32Array = PackedInt32Array()
		if short:
			index.resize(bytes.size() / 2)
			for i: int in index.size():
				index[i] = bytes.decode_u16(i * 2)
		else:
			index = bytes.to_int32_array()
		out[lod["edge_length"]] = index
	return out


## One surface of a piece. For a plain material corners at the same place are one vertex: depth needs nothing but the place, and
## the meshes come to a fraction of the size.
class _Surface:
	extends RefCounted
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var _at: Dictionary[Vector3, int] = {}               # place -> vertex, over everything taken
	var _seen: Dictionary[int, int] = {}                 # vertex of the source surface taken last -> vertex
	var _from: PackedVector3Array = PackedVector3Array()             # that surface's own corners
	var _from_normals: PackedVector3Array = PackedVector3Array()     # empty where the places are enough
	var _from_uvs: PackedVector2Array = PackedVector2Array()

	## Takes the triangles `index` of a source surface over. `bare`: places only, else normals and UVs too.
	func take(arrays: Array, index: PackedInt32Array, bare: bool) -> void:
		_from = arrays[Mesh.ARRAY_VERTEX]
		_from_normals = PackedVector3Array() if bare else arrays[Mesh.ARRAY_NORMAL]
		_from_uvs = PackedVector2Array() if bare or arrays[Mesh.ARRAY_TEX_UV] == null else arrays[Mesh.ARRAY_TEX_UV]
		_seen.clear()
		indices.append_array(known(index))

	## The indices `index` of the surface taken last, for the vertices here. A distance level may stand on corners of its own that
	## the full surface never uses (HouseShell's do): those are taken over with it.
	func known(index: PackedInt32Array) -> PackedInt32Array:
		var out: PackedInt32Array = PackedInt32Array()
		out.resize(index.size())
		for i: int in index.size():
			var v: int = index[i]
			if not _seen.has(v):
				_seen[v] = _vertex(v)
			out[i] = _seen[v]
		return out

	func _vertex(v: int) -> int:
		var place: Vector3 = _from[v]
		if _from_normals.is_empty():
			if not _at.has(place):
				_at[place] = verts.size()
				verts.append(place)
			return _at[place]
		verts.append(place)
		normals.append(_from_normals[v])
		if not _from_uvs.is_empty():
			uvs.append(_from_uvs[v])
		return verts.size() - 1

	func add_to(mesh: ArrayMesh, material: Material, lods: Dictionary = {}) -> void:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		if not normals.is_empty():
			arrays[Mesh.ARRAY_NORMAL] = normals
		if not uvs.is_empty():
			arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
