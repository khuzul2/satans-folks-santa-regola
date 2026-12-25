class_name CandleStub
extends Object
## MOOD-17: the tallow candle in a single holder that holds a flame. It is the middle candle of the three-armed stick (same
## mesh, same wax and wick materials), cut out of the model at run time: no place is rebuilt for it.

const MODEL: String = "res://assets/library/quaternius-fantasy-props-megakit/models/props/quaternius-fantasy-props-megakit/lowpoly_prop_quaternius-fantasy-props-megakit_candle-stick-triple_unrigged.glb"
const BASE: Vector3 = Vector3(0.0029, 0.3578, 0.001)    # the middle candle's foot in the model
const REACH_M: float = 0.036                            # its sides from its axis; the metal under it is narrower in height
const WICK: Vector3 = Vector3(-0.0009, 0.0998, 0.00025) # the wick's top above that foot

static var _mesh: ArrayMesh


## The candle and its wick, origin at the candle's foot.
static func mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var model: Node3D = (load(MODEL) as PackedScene).instantiate() as Node3D
	var highest: float = -INF
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		var frame: Transform3D = Transform3D.IDENTITY
		var up: Node = mi
		while up != model:
			var spatial: Node3D = up as Node3D
			if spatial != null:
				frame = spatial.transform * frame
			up = up.get_parent()
		for surface: int in range(mi.mesh.get_surface_count()):
			var cut: Array = _cut(mi.mesh.surface_get_arrays(surface), frame)
			if cut.is_empty():
				continue
			var made: ArrayMesh = ArrayMesh.new()
			made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cut)
			made.surface_set_material(0, mi.get_active_material(surface))
			# the metal under the candle is in reach too: the wax is the part that stands highest
			if made.get_aabb().end.y > highest:
				highest = made.get_aabb().end.y
				_mesh = made
	model.free()
	return _mesh


## The triangles round the middle candle, moved to its foot; empty when there are none.
static func _cut(arrays: Array, frame: Transform3D) -> Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = PackedVector2Array()
	if arrays[Mesh.ARRAY_TEX_UV] != null:
		uvs = arrays[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var out_verts: PackedVector3Array = PackedVector3Array()
	var out_norms: PackedVector3Array = PackedVector3Array()
	var out_uvs: PackedVector2Array = PackedVector2Array()
	for t: int in range(0, index.size() - 2, 3):
		var inside: bool = true
		for corner: int in range(3):
			var v: Vector3 = frame * verts[index[t + corner]]
			inside = inside and v.y > BASE.y - 0.003 and Vector2(v.x - BASE.x, v.z - BASE.z).length() <= REACH_M
		if not inside:
			continue
		for corner: int in range(3):
			var i: int = index[t + corner]
			out_verts.append(frame * verts[i] - BASE)
			out_norms.append((frame.basis * norms[i]).normalized())
			if not uvs.is_empty():
				out_uvs.append(uvs[i])
	if out_verts.is_empty():
		return []
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = out_verts
	out[Mesh.ARRAY_NORMAL] = out_norms
	if not out_uvs.is_empty():
		out[Mesh.ARRAY_TEX_UV] = out_uvs
	return out


## A node at the foot of the candle, `size` times the model's: the candle under it.
static func make(at: Vector3, size: float) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "CandleStub"
	root.position = at
	var candle: MeshInstance3D = MeshInstance3D.new()
	candle.name = "Wax"
	candle.mesh = mesh()
	candle.scale = Vector3.ONE * size
	root.add_child(candle)
	return root
