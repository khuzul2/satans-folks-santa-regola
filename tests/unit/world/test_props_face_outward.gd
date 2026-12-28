extends TestCase
## P3-99: no prop is built inside out. Godot's front is clockwise: a closed shell whose corners run the other way shows only its
## far inner side, and a normal that points against its face takes the light from the wrong side.

const DRESSING: String = "res://scenes/world/props/dressing/"
const FORGED: String = "res://assets/forged/props/"
const WELD: float = 0.0001            # corners closer than this are one corner (m)
const FLAT: float = 0.0025            # a closed shell with less volume than this share of its area^1.5 is a sheet (a hanging hide, a flat
                                      # shard): which of its two sides is drawn moves the picture by its thickness only
const AGAINST: float = 0.25           # share of a shell's faces whose smoothed normal may lean away (the small sides of the dry walls' stones do)
const MIN_CLOSED: int = 600           # the small village props hold 640 closed shells since the pollards are trees of their own (P3-159): the test must not pass on nothing

var _closed: int = 0


func test_the_small_village_props_face_outward() -> void:
	_closed = 0
	_check_all(DRESSING, ".tscn", 50)
	assert_true(_closed > MIN_CLOSED, "%d closed shells judged" % _closed)


func test_the_forged_models_face_outward() -> void:
	_closed = 0
	_check_all(FORGED, ".glb", 30)
	assert_true(_closed > MIN_CLOSED, "%d closed shells judged" % _closed)


## The judge itself: a box passes, the same box wound the other way or lit from the wrong side does not.
func test_the_judge_knows_an_inside_out_box() -> void:
	var arrays: Array = BoxMesh.new().get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	assert_eq(_faults(points, normals, index).size(), 0, "a box faces outward")
	var inward: PackedVector3Array = PackedVector3Array()
	for n: Vector3 in normals:
		inward.append(-n)
	assert_eq(_faults(points, inward, index).size(), 1, "normals that point inward are found")
	index.reverse()
	assert_true(_faults(points, normals, index).size() > 0, "faces wound inward are found")


func _check_all(folder: String, ending: String, at_least: int) -> void:
	var seen: int = 0
	for file: String in ResourceLoader.list_directory(folder):
		if not file.ends_with(ending):
			continue
		seen += 1
		var root: Node = (load(folder + file) as PackedScene).instantiate()
		var parts: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D:
			parts.append(root)
		assert_true(parts.size() > 0, "%s has a mesh" % file)
		for node: Node in parts:
			var part: MeshInstance3D = node as MeshInstance3D
			assert_true(_turns_no_face(part, root), "%s: %s is not mirrored" % [file, part.name])
			for s: int in range(part.mesh.get_surface_count()):
				var arrays: Array = part.mesh.surface_get_arrays(s)
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
				var faults: PackedStringArray = _faults(points, normals, index)
				assert_true(faults.is_empty(), "%s, surface %d: %d faults, first: %s" % [file, s, faults.size(), faults[0] if not faults.is_empty() else ""])
		root.free()
	assert_true(seen >= at_least, "%d props in %s" % [seen, folder])


## A transform with a negative determinant turns every face of its mesh.
func _turns_no_face(part: Node3D, root: Node) -> bool:
	var det: float = 1.0
	var node: Node = part
	while node != null:
		if node is Node3D:
			det *= (node as Node3D).transform.basis.determinant()
		if node == root:
			break
		node = node.get_parent()
	return det > 0.0


## What is wrong with the shells (faces joined by edges) of one surface. Open sheets such as leaves, straw and cloth have no
## outside: for them only the normals are held against the faces.
func _faults(points: PackedVector3Array, normals: PackedVector3Array, index: PackedInt32Array) -> PackedStringArray:
	var corner_of: Dictionary[Vector3i, int] = {}
	var corner: PackedInt32Array = PackedInt32Array()
	for p: Vector3 in points:
		var key: Vector3i = Vector3i((p / WELD).round())
		if not corner_of.has(key):
			corner_of[key] = corner_of.size()
		corner.append(corner_of[key])
	var faces: PackedInt32Array = PackedInt32Array()         # first index of every face that has an area
	var edges: Dictionary[Vector2i, PackedInt32Array] = {}   # edge -> its faces, plus 1; negative where the face runs it backwards
	for t: int in range(0, index.size(), 3):
		var c: Array[int] = [corner[index[t]], corner[index[t + 1]], corner[index[t + 2]]]
		if c[0] == c[1] or c[1] == c[2] or c[2] == c[0]:
			continue
		faces.append(t)
		for k: int in range(3):
			var a: int = c[k]
			var b: int = c[(k + 1) % 3]
			var edge: Vector2i = Vector2i(mini(a, b), maxi(a, b))
			var users: PackedInt32Array = edges.get(edge, PackedInt32Array())
			users.append(faces.size() if a < b else -faces.size())
			edges[edge] = users
	var parent: PackedInt32Array = PackedInt32Array(range(faces.size()))
	for users: PackedInt32Array in edges.values():
		for k: int in range(1, users.size()):
			parent[_top(parent, absi(users[k]) - 1)] = _top(parent, absi(users[0]) - 1)
	var is_open: Dictionary[int, bool] = {}
	var torn: Dictionary[int, bool] = {}                     # two neighbours that face opposite ways
	for users: PackedInt32Array in edges.values():
		var shell: int = _top(parent, absi(users[0]) - 1)
		if users.size() != 2:
			is_open[shell] = true
		elif signi(users[0]) == signi(users[1]):
			torn[shell] = true
	var volume: Dictionary[int, float] = {}
	var area: Dictionary[int, float] = {}
	var count: Dictionary[int, int] = {}
	var against: Dictionary[int, int] = {}
	var middle: Dictionary[int, Vector3] = {}
	for f: int in range(faces.size()):
		var shell: int = _top(parent, f)
		var a: Vector3 = points[index[faces[f]]]
		var b: Vector3 = points[index[faces[f] + 1]]
		var c: Vector3 = points[index[faces[f] + 2]]
		if not middle.has(shell):
			middle[shell] = a
		var front: Vector3 = (c - a).cross(b - a)
		volume[shell] = JsonUtil.to_float(volume.get(shell, 0.0)) + (a - middle[shell]).dot(front) / 6.0
		area[shell] = JsonUtil.to_float(area.get(shell, 0.0)) + front.length() * 0.5
		count[shell] = JsonUtil.to_int(count.get(shell, 0)) + 1
		var lit: Vector3 = normals[index[faces[f]]] + normals[index[faces[f] + 1]] + normals[index[faces[f] + 2]]
		against[shell] = JsonUtil.to_int(against.get(shell, 0)) + (1 if lit.dot(front) <= 0.0 else 0)
	var out: PackedStringArray = PackedStringArray()
	for shell: int in count:
		var where: String = "shell of %d faces at %s" % [count[shell], str(middle[shell])]
		if not is_open.has(shell):
			_closed += 1
			if torn.has(shell):
				out.append("%s: some of its faces look in and some out" % where)
			elif volume[shell] < -FLAT * pow(area[shell], 1.5):
				out.append("%s: its faces look inward" % where)
		if float(against[shell]) > AGAINST * float(count[shell]):
			out.append("%s: %d normals point against their faces" % [where, against[shell]])
	return out


func _top(parent: PackedInt32Array, at: int) -> int:
	var i: int = at
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i
