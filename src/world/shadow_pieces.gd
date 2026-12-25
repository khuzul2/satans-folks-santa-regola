class_name ShadowPieces
extends RefCounted
## VIS-17: a baked place is one merged mesh, so every sun cascade and every lamp that touches it drew all of it (the market:
## four times its 52 k triangles). Here the mesh stops casting and gets shadow-only copies of the same triangles, cut into
## pieces on the ground plan, so each shadow pass takes only what it reaches. The camera pass is not touched.
## Opaque, back-culled surfaces share one plain material per piece (depth needs no more), and so do opaque two-sided ones;
## cut-out and other materials keep their own. A surface with distance levels (the thatch) stays whole, with its levels and
## the bounds of the whole mesh, so that a shadow pass picks the same level as before.

const PIECE_M: float = 10.0
const BAKED_DIR: String = "res://scenes/world/buildings/"
const MASTER_WORLD: String = "res://shaders/master_world.gdshader"     # cull_back, opaque, moves no vertex of a house

static var _plain: Dictionary[int, StandardMaterial3D] = {}           # cull mode -> the shared depth material
static var _cache: Dictionary[Mesh, Array] = {}                       # source mesh -> its pieces (ArrayMesh)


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
	return path.begins_with(BAKED_DIR) and path.ends_with("_mesh.res")


static func _split(mi: MeshInstance3D) -> void:
	var source: ArrayMesh = mi.mesh as ArrayMesh
	if not _cache.has(source):
		_cache[source] = pieces_of(source)
	var pieces: Array = _cache[source]
	for i: int in range(pieces.size()):
		var entry: Dictionary = pieces[i]
		var piece: MeshInstance3D = MeshInstance3D.new()
		piece.name = "ShadowPiece_%d" % i
		piece.mesh = entry["mesh"]
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		piece.layers = mi.layers
		if entry["whole"]:
			piece.custom_aabb = source.get_aabb()
		mi.add_child(piece)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The shadow meshes of `source`: [{mesh: ArrayMesh, whole: bool}]; `whole` marks the one that kept its distance levels.
static func pieces_of(source: ArrayMesh) -> Array:
	var box: AABB = source.get_aabb()
	var nx: int = maxi(1, ceili(box.size.x / PIECE_M))
	var nz: int = maxi(1, ceili(box.size.z / PIECE_M))
	var buckets: Dictionary = {}       # Vector2i cell -> {Material -> arrays}
	var whole: ArrayMesh = ArrayMesh.new()
	for s: int in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(s)
		var material: Material = source.surface_get_material(s)
		var lods: Dictionary = _lods_of(source, s)
		var depth: Material = _depth_material(material)
		if not lods.is_empty():
			whole.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
			whole.surface_set_material(whole.get_surface_count() - 1, depth)
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = PackedVector2Array()
		if depth == material and arrays[Mesh.ARRAY_TEX_UV] != null:
			uvs = arrays[Mesh.ARRAY_TEX_UV]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var remap: Dictionary = {}     # cell -> PackedInt32Array: source vertex -> 1 + vertex of the piece
		for t: int in range(0, index.size(), 3):
			var mid: Vector3 = (verts[index[t]] + verts[index[t + 1]] + verts[index[t + 2]]) / 3.0 - box.position
			var cell: Vector2i = Vector2i(clampi(int(mid.x / box.size.x * nx) if box.size.x > 0.0 else 0, 0, nx - 1),
					clampi(int(mid.z / box.size.z * nz) if box.size.z > 0.0 else 0, 0, nz - 1))
			if not buckets.has(cell):
				buckets[cell] = {}
			var per: Dictionary = buckets[cell]
			if not per.has(depth):
				per[depth] = _Surface.new()
			var out: _Surface = per[depth]
			if not remap.has(cell):
				var fresh: PackedInt32Array = PackedInt32Array()
				fresh.resize(verts.size())
				remap[cell] = fresh
			var seen: PackedInt32Array = remap[cell]
			for k: int in 3:
				var v: int = index[t + k]
				if seen[v] == 0:
					out.verts.append(verts[v])
					out.normals.append(normals[v])
					if not uvs.is_empty():
						out.uvs.append(uvs[v])
					seen[v] = out.verts.size()
				out.indices.append(seen[v] - 1)
			remap[cell] = seen
	var result: Array = []
	for cell: Vector2i in buckets:
		var mesh: ArrayMesh = ArrayMesh.new()
		var per: Dictionary = buckets[cell]
		for depth: Material in per:
			var out: _Surface = per[depth]
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = out.verts
			arrays[Mesh.ARRAY_NORMAL] = out.normals
			if not out.uvs.is_empty():
				arrays[Mesh.ARRAY_TEX_UV] = out.uvs
			arrays[Mesh.ARRAY_INDEX] = out.indices
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, depth)
		result.append({"mesh": mesh, "whole": false})
	if whole.get_surface_count() > 0:
		result.append({"mesh": whole, "whole": true})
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
	if cull < 0:
		return material
	if not _plain.has(cull):
		var plain: StandardMaterial3D = StandardMaterial3D.new()
		plain.cull_mode = cull as BaseMaterial3D.CullMode
		_plain[cull] = plain
	return _plain[cull]


## The distance levels of one surface, as add_surface_from_arrays takes them (the engine gives them back only as bytes).
static func _lods_of(mesh: ArrayMesh, surface: int) -> Dictionary:
	var data: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	var out: Dictionary = {}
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


class _Surface:
	extends RefCounted
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
