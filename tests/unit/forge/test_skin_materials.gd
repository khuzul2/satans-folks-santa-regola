extends TestCase
## M2-E: the forged bodies and creatures wear master_skin (through the .glb.import remap, so the .glb keeps its slot name), every
## segment of a body can be severed with the right vertices collapsing and stump caps appearing, creatures carry UV2 that never collapses,
## and BloodFx.stain reaches every mesh.

const BODIES: Array[String] = ["en_villager", "en_villager_b", "en_villager_c", "en_villager_f", "en_villager_f_b", "en_watchman"]
const CREATURES: Array[String] = ["en_wolf", "en_dog", "en_dog_grey", "en_dog_dark", "en_hen", "en_crow"]
const FILM_CREATURES: Array[String] = ["en_wolf"]     # built by tools/forge/beasts
const SHADER_PATH: String = "res://shaders/master_skin.gdshader"
const FILM_SHADER_PATH: String = "res://shaders/film_skin.gdshader"

var _holder: Node3D


func before_each() -> void:
	_holder = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_holder)


func after_each() -> void:
	_holder.queue_free()


func _body(id: String) -> Node3D:
	var node: Node3D = (load("res://assets/forged/characters/%s/%s.glb" % [id, id]) as PackedScene).instantiate() as Node3D
	_holder.add_child(node)
	return node


func _creature(id: String) -> Node3D:
	var node: Node3D = (load("res://scenes/props/creatures/%s.tscn" % id) as PackedScene).instantiate() as Node3D
	_holder.add_child(node)
	return node


func _meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		out.append(n as MeshInstance3D)
	return out


func _glb_material_names(path: String) -> PackedStringArray:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	f.seek(12)
	var length: int = f.get_32()
	f.get_32()
	var json_text: String = f.get_buffer(length).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(json_text)
	var names: PackedStringArray = PackedStringArray()
	if parsed is Dictionary:
		var d: Dictionary = parsed
		var mats: Array = d.get("materials", [])
		for m: Variant in mats:
			var md: Dictionary = m
			names.append(str(md.get("name", "")))
	return names


func test_bodies_use_master_skin_and_keep_the_slot_name() -> void:
	for id: String in BODIES:
		var names: PackedStringArray = _glb_material_names("res://assets/forged/characters/%s/%s.glb" % [id, id])
		assert_eq(names.size(), 1, id + ": one material in the glb")
		assert_eq(names[0], "mat_%s_plain" % id, id + ": the glb keeps its slot name")
		var meshes: Array[MeshInstance3D] = _meshes(_body(id))
		assert_eq(meshes.size(), 1, id + ": one mesh")
		var mat: ShaderMaterial = meshes[0].mesh.surface_get_material(0) as ShaderMaterial
		assert_not_null(mat, id + ": ShaderMaterial on the surface")
		if mat == null:
			continue
		assert_eq(mat.shader.resource_path, SHADER_PATH, id + ": master_skin")
		assert_not_null(mat.get_shader_parameter(&"albedo_tex"), id + ": baked albedo")
		assert_not_null(mat.get_shader_parameter(&"roughness_tex"), id + ": baked roughness")
		assert_not_null(mat.get_shader_parameter(&"normal_tex"), id + ": baked normal")
		assert_not_null(mat.get_shader_parameter(&"tex_hatch"), id + ": hatch texture")
		var wear: float = mat.get_shader_parameter(&"wear_amount")
		assert_true(wear > 0.3, id + ": worn, not clean")


func test_every_segment_severs_on_the_real_body() -> void:
	for id: String in BODIES:
		var mi: MeshInstance3D = _meshes(_body(id))[0]
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		for seg: int in range(SkinTestBody.SEGMENTS):
			var bits: int = SkinTestBody.with_children(seg)
			mi.set_instance_shader_parameter(&"severed_mask", bits)
			var got: int = mi.get_instance_shader_parameter(&"severed_mask")
			assert_eq(got, bits, "%s segment %d: severed_mask set" % [id, seg])
			var hidden_walls: int = 0
			var shown_caps: int = 0
			for uv: Vector2 in uv2:
				var vseg: int = clampi(floori(uv.x * 16.0), 0, 15)
				var gone: bool = SkinTestBody.is_hidden(uv, bits, 0)
				if uv.y < 0.95:
					assert_eq(gone, ((bits >> vseg) & 1) == 1, "%s: wall vertex of segment %d follows the mask" % [id, vseg])
					if gone:
						hidden_walls += 1
				elif not gone:
					shown_caps += 1
					var partner: int = clampi(floori((uv.y - 1.0) * 16.0), 0, 15)
					assert_true(((bits >> partner) & 1) == 1 and ((bits >> vseg) & 1) == 0, "%s: a visible cap faces a cut-off segment" % id)
			assert_true(hidden_walls > 0, "%s segment %d: vertices collapse" % [id, seg])
			if seg != 0:
				assert_true(shown_caps > 0, "%s segment %d: a stump cap shows on the body" % [id, seg])
		mi.set_instance_shader_parameter(&"severed_mask", 0)
		for uv: Vector2 in uv2:
			assert_true(uv.y < 0.95 or SkinTestBody.is_hidden(uv, 0, 0), id + ": no cap shows on a whole body")


func test_keep_only_isolates_a_severed_limb() -> void:
	var mi: MeshInstance3D = _meshes(_body("en_villager"))[0]
	var arm: int = SkinTestBody.with_children(3)
	mi.set_instance_shader_parameter(&"keep_only", arm)
	var got: int = mi.get_instance_shader_parameter(&"keep_only")
	assert_eq(got, arm)
	var uv2: PackedVector2Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var visible_walls: int = 0
	for uv: Vector2 in uv2:
		if uv.y < 0.95 and not SkinTestBody.is_hidden(uv, 0, arm):
			visible_walls += 1
			assert_true(((arm >> clampi(floori(uv.x * 16.0), 0, 15)) & 1) == 1, "only arm segments stay")
	assert_true(visible_walls > 50, "the arm keeps its surface")


func test_creatures_use_master_skin_with_safe_uv2() -> void:
	for id: String in CREATURES:
		var meshes: Array[MeshInstance3D] = _meshes(_creature(id))
		assert_true(meshes.size() > 0, id + ": has a mesh")
		for mi: MeshInstance3D in meshes:
			for s: int in range(mi.mesh.get_surface_count()):
				var mat: ShaderMaterial = mi.mesh.surface_get_material(s) as ShaderMaterial
				assert_not_null(mat, "%s surface %d: ShaderMaterial" % [id, s])
				if mat != null:
					var film: bool = FILM_CREATURES.has(id)          # a coat of locks: cut-out hair, both faces drawn
					assert_eq(mat.shader.resource_path, FILM_SHADER_PATH if film else SHADER_PATH, id + ": its shader")
					assert_true(mat.resource_name.begins_with("mat_%s_film" % id if film else "cr_"), id + ": material " + mat.resource_name)
			var arrays: Array = mi.mesh.surface_get_arrays(0)
			var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			assert_eq(uv2.size(), verts.size(), id + ": UV2 on every vertex")
			for uv: Vector2 in uv2:
				assert_almost(uv.x * 16.0, 0.5, 0.001, id + ": segment 0")
				assert_true(uv.y >= 0.0 and uv.y <= 0.9001, id + ": wear mask in range, no cap marker")
				assert_false(SkinTestBody.is_hidden(uv, 0, 0), id + ": never collapses")


func test_blood_stain_reaches_bodies_and_creatures() -> void:
	var targets: Array[Node3D] = []
	for id: String in BODIES:
		targets.append(_body(id))
	for id: String in CREATURES:
		targets.append(_creature(id))
	for t: Node3D in targets:
		BloodFx.stain(t, 0.5)
		for mi: MeshInstance3D in _meshes(t):
			var amount: float = mi.get_instance_shader_parameter(&"blood_amount")
			assert_almost(amount, 0.5, 0.001, t.name + ": blood_amount")
		BloodFx.wash(t, 1.0)
