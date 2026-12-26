class_name RepairDoorLeaf
extends Node
## Writes the round village door's leaf with its crack closed (P3-106). The kit's leaf has a 28 x 4 mm gap between the
## boards and the top iron strap: a small two-sided strip of the same wood, inside the leaf's thickness, closes it. The
## strip is part of the wood surface, so the door costs no extra draw call and the strip turns with it.
## Run: godot --headless --path . res://tools/world/repair_door_leaf.tscn

const SOURCE: String = "res://assets/library/quaternius-medieval-village-megakit/models/structures/quaternius-medieval-village-megakit/lowpoly_structure_quaternius-medieval-village-megakit_door-4-round_unrigged.glb"
const OUT: String = "res://scenes/world/props/village_door_round_leaf.res"
## The strip in the mesh's own frame (metres): it overlaps the wood around the gap by 1 cm on each side.
const STRIP: Rect2 = Rect2(0.490, 2.254, 0.060, 0.022)
const DEPTH: float = 0.004                  # its two faces stand this far from the leaf's middle plane
const WOOD_UV_AT: Vector2 = Vector2(0.520, 2.20)   # the strip takes the grain of the board below the gap
const LOD_MERGE_DEG: float = 60.0
const LOD_SPLIT_DEG: float = 25.0


func _ready() -> void:
	var ok: bool = _build()
	print("[BUILD] door leaf ok=%s" % ok)
	get_tree().quit(0 if ok else 1)


func _build() -> bool:
	var root: Node = (load(SOURCE) as PackedScene).instantiate()
	var found: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	var source: Mesh = (found[0] as MeshInstance3D).mesh
	print("[BUILD] leaf node %s" % root.get_path_to(found[0]))
	var out: ImporterMesh = ImporterMesh.new()
	var patched: bool = false
	for s: int in range(source.get_surface_count()):
		var arrays: Array = source.surface_get_arrays(s)
		var material: Material = source.surface_get_material(s)
		if s == 0:
			patched = _add_strip(arrays)
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, material, material.resource_name)
	root.free()
	if not patched:
		push_error("RepairDoorLeaf: no wood face under the strip")
		return false
	out.generate_lods(LOD_MERGE_DEG, LOD_SPLIT_DEG, [])
	return ResourceSaver.save(out.get_mesh(), OUT, ResourceSaver.FLAG_COMPRESS) == OK


## Appends the strip to the surface's arrays, its texture mapping carried on from the front face at WOOD_UV_AT.
func _add_strip(arrays: Array) -> bool:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uvs2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var face: int = -1
	for i: int in range(0, indices.size(), 3):
		var a: Vector3 = verts[indices[i]]
		var b: Vector3 = verts[indices[i + 1]]
		var c: Vector3 = verts[indices[i + 2]]
		if normals[indices[i]].z > 0.8 and Geometry2D.point_is_inside_triangle(WOOD_UV_AT, Vector2(a.x, a.y),
				Vector2(b.x, b.y), Vector2(c.x, c.y)):
			face = i
			break
	if face < 0:
		return false
	for side: float in [1.0, -1.0]:
		var base: int = verts.size()
		for corner: Vector2 in [STRIP.position, Vector2(STRIP.end.x, STRIP.position.y), STRIP.end,
				Vector2(STRIP.position.x, STRIP.end.y)]:
			verts.append(Vector3(corner.x, corner.y, side * DEPTH))
			normals.append(Vector3(0.0, 0.0, side))
			tangents.append_array(PackedFloat32Array([side, 0.0, 0.0, 1.0]))
			var moved: Vector2 = corner - STRIP.get_center() + WOOD_UV_AT
			uvs.append(_uv_at(moved, face, verts, uvs, indices))
			uvs2.append(_uv_at(moved, face, verts, uvs2, indices))
		# Clockwise seen from the face's own side is the front.
		var order: PackedInt32Array = PackedInt32Array([0, 2, 1, 0, 3, 2] if side > 0.0 else [0, 1, 2, 0, 2, 3])
		for k: int in order:
			indices.append(base + k)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uvs2
	arrays[Mesh.ARRAY_INDEX] = indices
	return true


## The texture coordinate the face starting at indices[face] would have at `p` (x, y of the mesh).
static func _uv_at(p: Vector2, face: int, verts: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array) -> Vector2:
	var a: Vector3 = verts[indices[face]]
	var b: Vector3 = verts[indices[face + 1]]
	var c: Vector3 = verts[indices[face + 2]]
	var den: float = (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
	var wa: float = ((b.y - c.y) * (p.x - c.x) + (c.x - b.x) * (p.y - c.y)) / den
	var wb: float = ((c.y - a.y) * (p.x - c.x) + (a.x - c.x) * (p.y - c.y)) / den
	return uvs[indices[face]] * wa + uvs[indices[face + 1]] * wb + uvs[indices[face + 2]] * (1.0 - wa - wb)
