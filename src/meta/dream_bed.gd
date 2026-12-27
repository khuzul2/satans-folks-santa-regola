class_name DreamBed
extends Node3D
## The dressing of the bed for the dead (game-design.md 12.4, 12.5), put on the rented room's one bed by night: a white linen
## sheet and pillow over the straw tick, and a bowl of water on a stool at its head. A child of the bed's SleepSpot; all
## places are from the floor under the middle of the bed, the head toward -Z.

const STOOL: String = "res://assets/library/quaternius-fantasy-props-megakit/models/furniture/quaternius-fantasy-props-megakit/lowpoly_furniture_quaternius-fantasy-props-megakit_stool_unrigged.glb"
## The SleepSpot stands this far over the floor (build_inn).
const SPOT_HEIGHT_M: float = 0.6
## The top of the straw tick and its blanket over the floor, and half its width and length.
const TICK_TOP_M: float = 0.555
const HALF: Vector2 = Vector2(0.6, 1.0)
const DROP_M: float = 0.26
const STOOL_AT: Vector3 = Vector3(-0.92, 0.0, -0.78)


static func make(spot: Node3D) -> DreamBed:
	var bed: DreamBed = DreamBed.new()
	bed.name = "BedForDead"
	spot.add_child(bed)
	bed.position = Vector3(0.0, -SPOT_HEIGHT_M, 0.0)
	bed._build()
	return bed


func _build() -> void:
	var linen: StandardMaterial3D = StandardMaterial3D.new()
	linen.albedo_color = Color(0.66, 0.65, 0.6)
	linen.roughness = 0.95
	linen.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add(_sheet(), linen, Vector3.ZERO)
	_add(_pillow(), linen, Vector3(0.02, TICK_TOP_M + 0.055, -0.72))
	var stool: Node3D = (load(STOOL) as PackedScene).instantiate() as Node3D
	add_child(stool)
	stool.position = STOOL_AT
	var top: float = _top_of(stool, Transform3D.IDENTITY)
	_on_room_layer(stool)
	var clay: StandardMaterial3D = StandardMaterial3D.new()
	clay.albedo_color = Color(0.2, 0.11, 0.07)
	clay.roughness = 0.55
	var bowl: ArrayMesh = DreamCandle._lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.055, 0.0), Vector2(0.11, 0.035), Vector2(0.135, 0.085),
			Vector2(0.124, 0.087), Vector2(0.1, 0.042), Vector2(0.0, 0.022)]))
	_add(bowl, clay, STOOL_AT + Vector3(0.0, top, 0.0))
	var water: StandardMaterial3D = StandardMaterial3D.new()
	water.albedo_color = Color(0.03, 0.05, 0.07)
	water.roughness = 0.04
	water.metallic_specular = 1.0
	_add(DreamCandle._lathe(PackedVector2Array([Vector2(0.114, 0.066), Vector2(0.0, 0.066)])), water, STOOL_AT + Vector3(0.0, top, 0.0))


## A filled linen slip: a squared cushion, plumper in the middle, its corners drawn out.
func _pillow() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var n: int = 16
	for face: float in [1.0, -1.0]:
		for j: int in range(n):
			for i: int in range(n):
				var quad: Array[Vector2i] = [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i, j + 1), Vector2i(i + 1, j), Vector2i(i + 1, j + 1),
						Vector2i(i, j + 1)]
				if face < 0.0:
					quad.reverse()
				for q: Vector2i in quad:
					var u: float = float(q.x) / float(n) * 2.0 - 1.0
					var v: float = float(q.y) / float(n) * 2.0 - 1.0
					var full: float = pow(maxf((1.0 - u * u) * (1.0 - v * v), 0.0), 0.4)
					var crease: float = 0.006 * sin(u * 9.0 + v * 5.0) * full
					st.add_vertex(Vector3(u * 0.31 * (0.93 + 0.07 * v * v), face * 0.062 * full + crease, v * 0.17 * (0.9 + 0.1 * u * u)))
	st.index()
	st.generate_normals()
	return st.commit()


## A sheet laid over the tick: nearly flat on top with a few creases, hanging down at the sides and the foot.
func _sheet() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var nx: int = 24
	var nz: int = 36
	var points: PackedVector3Array = PackedVector3Array()
	for j: int in range(nz + 1):
		for i: int in range(nx + 1):
			var u: float = float(i) / float(nx) * 2.0 - 1.0
			var v: float = float(j) / float(nz)
			var x: float = u * HALF.x
			var z: float = lerpf(-HALF.y + 0.06, HALF.y + 0.04, v)
			var side: float = smoothstep(0.82, 1.0, absf(u))
			var foot: float = smoothstep(0.93, 1.0, v)
			var fall: float = maxf(side, foot)
			var crease: float = 0.012 * sin(x * 17.0 + z * 6.0) * sin(z * 9.0 - x * 4.0) + 0.006 * sin(z * 31.0 + x * 11.0)
			var y: float = TICK_TOP_M - 0.045 * u * u - DROP_M * fall + crease + fall * 0.03 * sin(z * 23.0 + x * 19.0)
			points.append(Vector3(x, y, z))
	for j: int in range(nz):
		for i: int in range(nx):
			var a: int = j * (nx + 1) + i
			var b: int = a + nx + 1
			for k: int in [a, a + 1, b, a + 1, b + 1, b]:
				st.add_vertex(points[k])
	st.index()
	st.generate_normals()
	return st.commit()


func _add(mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	mi.layers = RoomFlames.ROOM_LAYER
	add_child(mi)
	return mi


func _on_room_layer(node: Node) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null:
		mi.layers = RoomFlames.ROOM_LAYER
	for c: Node in node.get_children():
		_on_room_layer(c)


func _top_of(node: Node, to_root: Transform3D) -> float:
	var at: Transform3D = to_root
	if node is Node3D and node.get_parent() != self:
		at = to_root * (node as Node3D).transform
	var top: float = 0.0
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		top = (at * mi.mesh.get_aabb()).end.y
	for c: Node in node.get_children():
		top = maxf(top, _top_of(c, at))
	return top
