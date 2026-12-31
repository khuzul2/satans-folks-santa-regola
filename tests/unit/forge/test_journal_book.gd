extends TestCase
## M3-17: the journal in both hands (HeldBook): its page slots, its hands, its moves.

const TRIANGLES: int = 12000
const SHEET: int = 2048
const DT: float = 1.0 / 60.0
const SKIN_GIVES_M: float = 0.0022          # what a fingertip may be flattened by
const SLOTS: Array[StringName] = [&"page_left", &"page_right", &"leaf_front", &"leaf_back"]

var _camera: Camera3D
var _rig: FpRig
var _book: HeldBook
var _heard: Array[String] = []


func before_each() -> void:
	_camera = Camera3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_camera)
	_camera.global_transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(3.0, 1.6, -2.0))
	_rig = FpRig.new()
	_camera.add_child(_rig)
	_rig.setup()
	_book = (load(HeldBook.SCENE) as PackedScene).instantiate() as HeldBook
	_book.attach(_rig)
	_book.set_process(false)
	_heard = []
	_book.opened.connect(func() -> void: _heard.append("opened"))
	_book.closed.connect(func() -> void: _heard.append("closed"))
	_book.turned.connect(func(way: int) -> void: _heard.append("turned %d" % way))


func after_each() -> void:
	_camera.queue_free()


func _step(seconds: float) -> void:
	for i: int in range(ceili(seconds / DT)):
		_book._process(DT)


func _meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node: Node in _book.find_children("*", "MeshInstance3D", true, false):
		out.append(node as MeshInstance3D)
	return out


## [mesh instance, surface index] of a slot.
func _surface(slot: StringName) -> Array:
	for mi: MeshInstance3D in _meshes():
		for k: int in range(mi.mesh.get_surface_count()):
			if StringName((mi.mesh as ArrayMesh).surface_get_name(k)) == slot:
				return [mi, k]
	return []


func test_stays_in_its_budget() -> void:
	var n: int = 0
	for mi: MeshInstance3D in _meshes():
		for k: int in range(mi.mesh.get_surface_count()):
			n += floori((mi.mesh as ArrayMesh).surface_get_array_index_len(k) / 3.0)
	assert_true(n > 4000 and n <= TRIANGLES, "%d triangles" % n)
	for path: String in ["tex_held_journal/albedo.webp", "tex_held_page/albedo.webp", "tex_held_page/normal.webp"]:
		var tex: Texture2D = load("res://assets/forged/textures/" + path) as Texture2D
		assert_true(tex.get_width() <= SHEET and tex.get_height() <= SHEET, path)


func test_each_page_side_is_a_slot_with_a_whole_picture() -> void:
	var seen: Array[Material] = []
	for slot: StringName in SLOTS:
		var at: Array = _surface(slot)
		assert_eq(at.size(), 2, "%s is a surface" % slot)
		var mi: MeshInstance3D = at[0]
		var k: int = at[1]
		var arrays: Array = mi.mesh.surface_get_arrays(k)
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var lo: Vector2 = Vector2.ONE
		var hi: Vector2 = Vector2.ZERO
		for p: Vector2 in uv:
			lo = lo.min(p)
			hi = hi.max(p)
		assert_true(lo.length() < 0.03 and hi.distance_to(Vector2.ONE) < 0.03, "%s: the picture fills it, %s to %s" % [slot, lo, hi])
		var row: Array[Vector2] = []                      # the middle row, from the fold outwards: how long the paper is along its curve
		for i: int in range(points.size()):
			if absf(uv[i].y - 0.55) < 0.001:
				row.append(Vector2(absf(points[i].x), points[i].y))
		row.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var wide: float = 0.0
		for i: int in range(1, row.size()):
			wide += row[i].distance_to(row[i - 1])
		assert_true(row.size() > 12, "%s has a middle row" % slot)
		assert_almost(wide / 0.2, HeldBook.PAGE_ASPECT, 0.02, "%s: width by height" % slot)
		var m: ShaderMaterial = _book.page_material(slot)
		assert_eq(mi.get_surface_override_material(k), m, "%s wears its own material" % slot)
		assert_false(m in seen, "%s shares no material" % slot)
		seen.append(m)
	assert_almost(float(HeldBook.INK_SIZE.x) / float(HeldBook.INK_SIZE.y), HeldBook.PAGE_ASPECT, 0.0001)


## The binding wears its own sheet the right way up: no face lies on the bare ground between the parts, and the cut leaves are lighter than the leather.
func test_the_binding_wears_its_sheet_the_right_way_up() -> void:
	var sheet: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/forged/textures/tex_held_journal/albedo.webp"))
	var ground: Color = Color8(30, 22, 16)
	var at: Array = _surface(&"held_journal")
	assert_eq(at.size(), 2, "the binding is a surface")
	var mi: MeshInstance3D = at[0]
	var surface: int = at[1]
	var arrays: Array = mi.mesh.surface_get_arrays(surface)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bare: int = 0
	var leaves: PackedFloat32Array = PackedFloat32Array()
	var leather: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(0, index.size(), 3):
		var u: Vector2 = (uv[index[i]] + uv[index[i + 1]] + uv[index[i + 2]]) / 3.0
		var p: Vector3 = (points[index[i]] + points[index[i + 1]] + points[index[i + 2]]) / 3.0
		var c: Color = sheet.get_pixelv(Vector2i(u * Vector2(sheet.get_size())))
		if Vector3(c.r - ground.r, c.g - ground.g, c.b - ground.b).length() < 0.012:
			bare += 1
		if absf(p.x) > 0.137 and absf(p.x) < 0.143 and absf(p.z) < 0.09 and p.y > 0.022:
			leaves.append(c.get_luminance())
		elif absf(p.x) > 0.05 and absf(p.x) < 0.13 and absf(p.z) < 0.08 and p.y < 0.012:
			leather.append(c.get_luminance())
	assert_true(bare < floori(index.size() / 3.0 * 0.02), "%d of %d faces lie beside their paint" % [bare, floori(index.size() / 3.0)])
	assert_true(leaves.size() > 40 and leather.size() > 40, "%d faces of leaves, %d of leather" % [leaves.size(), leather.size()])
	assert_true(_mean(leaves) > 1.6 * _mean(leather), "leaves %.2f, leather %.2f" % [_mean(leaves), _mean(leather)])


func _mean(a: PackedFloat32Array) -> float:
	var sum: float = 0.0
	for x: float in a:
		sum += x
	return sum / maxf(float(a.size()), 1.0)


func test_moves_take_as_long_as_they_should() -> void:
	assert_almost(HeldBook.move_length(&"open"), 0.9, 0.05)
	assert_almost(HeldBook.move_length(&"turn"), 0.5, 0.06)
	assert_almost(HeldBook.move_length(&"close"), 0.6, 0.05)
	assert_almost(HeldBook.move_length(&"close_quick"), 0.25, 0.02)


func test_opens_turns_and_closes() -> void:
	assert_false(_book.turn(1), "a shut book has no leaf to turn")
	assert_true(_book.open())
	assert_false(_book.open(), "it is out already")
	assert_true(_book.visible and _rig.visible)
	_step(0.8)
	assert_eq(_heard, [] as Array[String])
	_step(0.2)
	assert_eq(_heard, ["opened"] as Array[String])
	assert_true(_book.turn(1))
	assert_false(_book.turn(1), "one leaf at a time")
	_step(0.7)
	assert_true(_book.turn(-1))
	_step(0.7)
	assert_true(_book.close())
	_step(0.7)
	assert_eq(_heard, ["opened", "turned 1", "turned -1", "closed"] as Array[String])
	assert_false(_book.visible)
	assert_eq(_book.state, HeldBook.State.AWAY)


func test_a_blow_shuts_it_at_once() -> void:
	_book.open()
	_step(0.4)
	assert_true(_book.close(true), "while it opens")
	_step(0.27)
	assert_eq(_heard, ["closed"] as Array[String])
	_book.open()
	_step(1.0)
	_book.turn(1)
	_step(0.2)
	assert_true(_book.close(true), "with a leaf in the air")
	_step(0.27)
	assert_eq(_heard, ["closed", "opened", "turned 1", "closed"] as Array[String])


func test_the_ink_stays_on_its_leaf() -> void:
	var ink: Array[Texture2D] = []
	for i: int in range(6):
		ink.append(PlaceholderTexture2D.new())
	_book.set_page_textures(ink[0], ink[1])
	_book.open()
	_step(1.0)
	_book.set_turn_textures(ink[2], ink[3])
	assert_eq(_drawn(&"page_right"), ink[1], "nothing changes before the leaf is turned")
	_book.turn(1)
	assert_eq([_drawn(&"page_left"), _drawn(&"leaf_front"), _drawn(&"leaf_back"), _drawn(&"page_right")], [ink[0], ink[1], ink[2], ink[3]])
	var paper: int = _book.page_material(&"leaf_back").get_shader_parameter(&"look")
	_step(0.7)
	assert_eq([_drawn(&"page_left"), _drawn(&"page_right")], [ink[2], ink[3]])
	assert_eq(_book.page_material(&"page_left").get_shader_parameter(&"look"), paper, "the leaf lies there on the same paper")
	_book.set_turn_textures(ink[0], ink[1])
	_book.turn(-1)
	assert_eq([_drawn(&"page_left"), _drawn(&"leaf_back"), _drawn(&"leaf_front"), _drawn(&"page_right")], [ink[0], ink[2], ink[1], ink[3]])
	_step(0.7)
	assert_eq([_drawn(&"page_left"), _drawn(&"page_right")], [ink[0], ink[1]])


func _drawn(slot: StringName) -> Texture2D:
	var tex: Texture2D = _book.page_material(slot).get_shader_parameter(&"ink_tex")
	return tex


## Both hands lie on the open book and none is in it. Told in the book's own frame: a point of the skin with book above and below it is inside.
func test_hands_hold_the_book_and_do_not_pass_through_it() -> void:
	_book.open()
	_step(1.0)
	var skeleton: Skeleton3D = _book.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var to_book: Transform3D = skeleton.global_transform.affine_inverse()
	var solid: Array[TriangleMesh] = []
	for mi: MeshInstance3D in _meshes():
		if mi.name != &"Leaf":
			solid.append_array(_as_posed(mi, skeleton))
	var arms: FpArms = _rig.arms
	var skin: PackedVector3Array = _posed(arms.mesh, 0, arms.skeleton)
	var from_skin: Transform3D = to_book * arms.skeleton.global_transform
	var near: int = 0
	var deepest: float = 0.0
	for v: Vector3 in skin:
		var p: Vector3 = from_skin * v
		if absf(p.x) > 0.18 or absf(p.z) > 0.12 or absf(p.y) > 0.05:
			continue
		near += 1
		var over: float = _nearest(solid, p, Vector3.UP)
		var under: float = _nearest(solid, p, Vector3.DOWN)
		if over < 1.0 and under < 1.0:
			deepest = maxf(deepest, minf(over, under))
	assert_true(near > 1500, "%d points of the hands are at the book" % near)
	assert_true(deepest * skeleton.global_basis.get_scale().x < SKIN_GIVES_M, "a hand is %.1f mm in the book" % (deepest * 1000.0))
	for i: int in range(2):
		var s: StringName = FpArms.SIDES[i]
		var pad: Vector3 = to_book * arms.pad_world(s, "thumb")
		assert_true(pad.z > 0.04 and pad.z < 0.1 and (pad.x > 0.0) == (i == 1), "the %s thumb lies on its page's lower margin: %s" % [s, pad])
		var gap: float = _nearest(solid, pad, Vector3.DOWN)
		assert_true(gap < 0.024, "the bone of the %s thumb is a thumb above the page (%.0f mm)" % [s, gap * 1000.0])
		var up: Vector3 = arms.skeleton.global_basis.orthonormalized().inverse() * _camera.global_basis.y
		assert_eq(FpWrist.problem(FpWrist.measure(arms.sides[s], up)), "", "the %s wrist" % s)
		assert_true(arms.sides[s].grip_gap < 0.002, "the %s arm reaches" % s)


## The points of a skinned surface as its bones stand now, in the skeleton's space (nothing is drawn without a window, so the renderer cannot be asked).
func _posed(mi: MeshInstance3D, surface: int, skeleton: Skeleton3D) -> PackedVector3Array:
	var arrays: Array = mi.mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var moves: Array[Transform3D] = []
	for i: int in range(mi.skin.get_bind_count()):
		var bone: int = skeleton.find_bone(mi.skin.get_bind_name(i)) if mi.skin.get_bind_name(i) != &"" else mi.skin.get_bind_bone(i)
		moves.append(skeleton.get_bone_global_pose(bone) * mi.skin.get_bind_pose(i))
	var each: int = floori(float(bones.size()) / float(points.size()))
	var out: PackedVector3Array = PackedVector3Array()
	out.resize(points.size())
	for v: int in range(points.size()):
		var p: Vector3 = Vector3.ZERO
		for k: int in range(each):
			var w: float = weights[v * each + k]
			if w > 0.0:
				p += moves[bones[v * each + k]] * points[v] * w
		out[v] = p
	return out


func _as_posed(mi: MeshInstance3D, skeleton: Skeleton3D) -> Array[TriangleMesh]:
	var out: Array[TriangleMesh] = []
	for k: int in range(mi.mesh.get_surface_count()):
		var points: PackedVector3Array = _posed(mi, k, skeleton)
		var index: PackedInt32Array = mi.mesh.surface_get_arrays(k)[Mesh.ARRAY_INDEX]
		var faces: PackedVector3Array = PackedVector3Array()
		for i: int in index:
			faces.append(points[i])
		var t: TriangleMesh = TriangleMesh.new()
		t.create_from_faces(faces)
		out.append(t)
	return out


func _nearest(solid: Array[TriangleMesh], p: Vector3, way: Vector3) -> float:
	var best: float = 1.0
	for m: TriangleMesh in solid:
		var hit: Dictionary = m.intersect_ray(p, way)
		if not hit.is_empty():
			var at: Vector3 = hit["position"]
			best = minf(best, p.distance_to(at))
	return best
