extends TestCase
## M1-18: master_skin and the segment encoding of architecture.md 6.4, proven on the procedural test body (the forged
## body must give the same results: same UV2 rules, same shader).


func _uv2(mesh: ArrayMesh) -> PackedVector2Array:
	var arrays: Array = mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	return uv


func test_shader_loads_and_declares_the_contract() -> void:
	var shader: Shader = load("res://shaders/master_skin.gdshader") as Shader
	assert_not_null(shader)
	if shader == null:
		return
	for part: String in ["instance uniform int severed_mask", "instance uniform int keep_only", "UV2", "woodcut.gdshaderinc", "blood.gdshaderinc", "g_wetness", "uniform bool use_vertex_tint", "instance uniform vec4 wound_a", "instance uniform vec4 wound_d", "instance uniform vec4 wound_age", "blood_apply_splats"]:
		assert_true(shader.code.contains(part), part)
	var inc: String = FileAccess.get_file_as_string("res://shaders/inc/blood.gdshaderinc")
	assert_true(inc.contains("instance uniform float blood_amount") and inc.contains("instance uniform float blood_dry"), "blood uniforms")


func test_test_body_is_one_surface_within_budget() -> void:
	var mesh: ArrayMesh = SkinTestBody.build()
	assert_eq(mesh.get_surface_count(), 1)
	var idx: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var tris: int = idx.size() / 3
	assert_true(tris <= 4000, "triangles %d" % tris)
	assert_true(tris > 500, "triangles %d" % tris)


func test_uv2_encodes_all_13_segments_and_caps() -> void:
	var uv: PackedVector2Array = _uv2(SkinTestBody.build())
	var seen: Dictionary = {}
	var caps: Dictionary = {}
	for v: Vector2 in uv:
		var seg: int = floori(v.x * 16.0)
		assert_true(seg >= 0 and seg < SkinTestBody.SEGMENTS, "segment id %d" % seg)
		assert_almost(v.x * 16.0 - float(seg), 0.5, 0.001, "x is (seg + 0.5) / 16")
		seen[seg] = true
		if v.y > 0.95:
			var partner: int = floori((v.y - 1.0) * 16.0)
			assert_almost((v.y - 1.0) * 16.0 - float(partner), 0.5, 0.001, "cap y is 1 + (partner + 0.5) / 16")
			caps["%d>%d" % [seg, partner]] = true
		else:
			assert_true(v.y >= 0.0 and v.y <= 0.9001, "wear %f" % v.y)
	assert_eq(seen.size(), 13)
	for j: Vector2i in SkinTestBody.JOINTS:
		assert_true(caps.has("%d>%d" % [j.x, j.y]), "cap %d facing %d" % [j.x, j.y])
		assert_true(caps.has("%d>%d" % [j.y, j.x]), "cap %d facing %d" % [j.y, j.x])
	assert_eq(caps.size(), SkinTestBody.JOINTS.size() * 2)


func test_hiding_each_segment_hides_exactly_its_vertices_and_shows_partner_caps() -> void:
	var uv: PackedVector2Array = _uv2(SkinTestBody.build())
	for s: int in range(SkinTestBody.SEGMENTS):
		var mask: int = SkinTestBody.segment_bit(s)
		for v: Vector2 in uv:
			var seg: int = floori(v.x * 16.0)
			var hidden: bool = SkinTestBody.is_hidden(v, mask, 0)
			if v.y <= 0.95:
				assert_eq(hidden, seg == s, "body vertex of %d with %d hidden" % [seg, s])
			else:
				var partner: int = floori((v.y - 1.0) * 16.0)
				# a cap shows only when its own segment stays and its partner is the hidden one
				assert_eq(hidden, not (partner == s and seg != s), "cap %d>%d with %d hidden" % [seg, partner, s])


func test_nothing_hidden_hides_no_caps_but_caps_still_collapse() -> void:
	var uv: PackedVector2Array = _uv2(SkinTestBody.build())
	for v: Vector2 in uv:
		if v.y > 0.95:
			assert_true(SkinTestBody.is_hidden(v, 0, 0), "caps are hidden while the body is whole")
		else:
			assert_false(SkinTestBody.is_hidden(v, 0, 0), "body shows")


func test_severed_arm_and_keep_only_limb_are_complementary() -> void:
	var arm: int = SkinTestBody.with_children(3)
	assert_eq(arm, (1 << 3) | (1 << 4) | (1 << 5))
	var uv: PackedVector2Array = _uv2(SkinTestBody.build())
	var cap_on_body: int = 0
	var cap_on_limb: int = 0
	for v: Vector2 in uv:
		var seg: int = floori(v.x * 16.0)
		var body_hidden: bool = SkinTestBody.is_hidden(v, arm, 0)
		var limb_hidden: bool = SkinTestBody.is_hidden(v, 0, arm)
		if v.y <= 0.95:
			assert_true(body_hidden != limb_hidden, "every body vertex shows on exactly one of body and limb")
		elif not body_hidden:
			cap_on_body += 1
			assert_eq(seg, 0, "the stump cap on the body belongs to the torso")
		elif not limb_hidden:
			cap_on_limb += 1
			assert_eq(seg, 3, "the cap on the limb belongs to the upper arm")
	assert_true(cap_on_body > 0 and cap_on_limb > 0, "both sides of the cut show a cap")


func test_skin_material_builds() -> void:
	var mat: ShaderMaterial = SkinMaterial.make({"tint": Color(0.8, 0.6, 0.5)})
	assert_not_null(mat.shader)
	assert_not_null(mat.get_shader_parameter(&"tex_hatch"))


func test_vertex_tint_is_off_by_default_and_blood_mask_scale_is_one() -> void:
	var shader: Shader = load("res://shaders/master_skin.gdshader") as Shader
	assert_true(shader.code.contains("uniform bool use_vertex_tint = false"), "bodies keep their baked albedo")
	assert_true(shader.code.contains("COLOR.rgb"), "vertex colour is read")
	var inc: String = FileAccess.get_file_as_string("res://shaders/inc/blood.gdshaderinc")
	assert_true(inc.contains("uniform float blood_mask_scale : hint_range(0.0, 1.0) = 1.0"), "default: takes blood")


func test_instance_uniform_budget() -> void:
	# Godot allows 16 instance uniform slots per instance: severed_mask, keep_only, blood_amount, blood_dry, 5 vec4 of
	# wounds, 4 vec4 of the skirt settle (P3-71) and vm_params; the eyes' eye_level takes the last slot
	var shader: Shader = load("res://shaders/master_skin.gdshader") as Shader
	var count: int = 0
	for line: String in (shader.code + FileAccess.get_file_as_string("res://shaders/inc/blood.gdshaderinc")).split("\n"):
		if line.begins_with("instance uniform"):
			count += 1
	assert_eq(count, 13)


func test_both_skin_shaders_glow_only_where_the_material_asks() -> void:
	for path: String in [SkinMaterial.SHADER_PATH, ExactWounds.SHADER_PATH]:
		var code: String = FileAccess.get_file_as_string(path)
		assert_true(code.contains("uniform float ember_amount : hint_range(0.0, 4.0) = 0.0;"), path + ": off by default")
		var from: int = code.find("if (ember_amount > 0.0) {")
		var to: int = code.find("\n\t}\n", from)
		var read: int = code.find("surface.b")
		assert_true(from > 0 and read > from and read < to, path + ": blue is read behind ember_amount")
		assert_eq(code.count("surface.b"), 1, path + ": and nowhere else")
		assert_eq(code.count("texture(roughness_tex"), 1, path + ": no second read of the map")

