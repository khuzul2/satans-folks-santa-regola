extends TestCase
## Trial "exact cuts": the wounds of one body (ExactWounds): the limit of six, gravity in the rest space of the mesh per bone
## (standing, on the back, on the face, an arm hanging), runs that lengthen, reduced gore, and the copy of master_skin.

const MODEL: String = "res://assets/forged/characters/en_brigand/en_brigand.glb"

var _root: Node3D
var _model: Node3D
var _skeleton: Skeleton3D
var _body: MeshInstance3D
var _wounds: ExactWounds
var _reduced_before: bool = false


func before_each() -> void:
	_reduced_before = DismemberGuard.reduced_gore
	DismemberGuard.reduced_gore = false
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_root = Node3D.new()
	tree.root.add_child(_root)
	_model = (load(MODEL) as PackedScene).instantiate() as Node3D
	_root.add_child(_model)
	_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_body = _skeleton.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_wounds = ExactWounds.new()
	_wounds.setup(_skeleton, _body)


func after_each() -> void:
	DismemberGuard.reduced_gore = _reduced_before
	_root.free()


## A level gash across the chest (rest space; the figure faces +z).
func _gash(y: float = 1.3, bone_name: String = "spine_02") -> ExactWound:
	var w: ExactWound = ExactWound.new()
	w.points = PackedVector3Array([Vector3(-0.08, y, 0.12), Vector3(0.0, y, 0.13), Vector3(0.08, y, 0.12)])
	w.normals = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	w.half_width_m = 0.012
	w.depth = 0.7
	w.bone = _skeleton.find_bone(bone_name)
	return w


func _uniform_vectors(uniform_name: StringName) -> PackedVector4Array:
	return _wounds.material().get_shader_parameter(uniform_name)


func _longest_run() -> float:
	var longest: float = 0.0
	for run: Vector4 in _uniform_vectors(&"ew_run"):
		longest = maxf(longest, run.w)
	return longest


func _assert_down(got: Vector3, want: Vector3, msg: String) -> void:
	assert_true(got.distance_to(want) < 0.05, "%s: %s, wanted %s" % [msg, got, want])


func test_the_body_wears_the_exact_material_with_the_parameters_of_its_own() -> void:
	var own: ShaderMaterial = _body.mesh.surface_get_material(0) as ShaderMaterial
	var worn: ShaderMaterial = _body.get_active_material(0) as ShaderMaterial
	assert_eq(worn, _wounds.material())
	assert_eq(worn.shader.resource_path, ExactWounds.SHADER_PATH)
	assert_eq(worn.get_shader_parameter(&"albedo_tex"), own.get_shader_parameter(&"albedo_tex"))
	assert_eq(worn.get_shader_parameter(&"porosity"), own.get_shader_parameter(&"porosity"))


## The code of a shader, one entry per line: comments and blank lines gone. In `marked` (exact_skin) each block between
## "//[exact]" and "//[/exact]" is replaced by its "//[master] " lines: what is left has to be master_skin.
static func _code(text: String, marked: bool) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var inside: bool = false
	for raw: String in text.split("\n"):
		var line: String = raw.strip_edges()
		if marked:
			if line == "//[exact]":
				inside = true
				continue
			if line == "//[/exact]":
				inside = false
				continue
			if inside:
				if not line.begins_with("//[master] "):
					continue
				line = line.trim_prefix("//[master] ")
		line = line.get_slice("//", 0).strip_edges()
		if not line.is_empty():
			out.append(line)
	return out


## "" when `exact` is `master` apart from its marked blocks, else where they first part.
static func _drift(master: String, exact: String) -> String:
	var want: PackedStringArray = _code(master, false)
	var got: PackedStringArray = _code(exact, true)
	for i: int in range(maxi(want.size(), got.size())):
		var a: String = want[i] if i < want.size() else "(end)"
		var b: String = got[i] if i < got.size() else "(end)"
		if a != b:
			return "exact_skin has drifted from master_skin at code line %d. master_skin: '%s'. exact_skin: '%s'. Make the same change in shaders/exact_skin.gdshader (or mark an intended difference with //[exact])." % [i + 1, a, b]
	return ""


func test_exact_skin_is_master_skin_but_for_its_marked_blocks() -> void:
	var master: String = FileAccess.get_file_as_string(SkinMaterial.SHADER_PATH)
	var exact: String = FileAccess.get_file_as_string(ExactWounds.SHADER_PATH)
	assert_true(_code(master, false).size() > 150, "master_skin was read")
	assert_eq(_drift(master, exact), "")
	# the check itself: a changed number, an added line and a removed line in master_skin are each noticed
	assert_ne(_drift(master.replace("saturation : hint_range(0.0, 1.5) = 0.6", "saturation : hint_range(0.0, 1.5) = 0.7"), exact), "")
	assert_ne(_drift(master.replace("v_tint = COLOR.rgb;", "v_tint = COLOR.rgb;\n\tv_tint *= 0.5;"), exact), "")
	assert_ne(_drift(master.replace("METALLIC = metal;", ""), exact), "")


func test_no_more_than_six_wounds_and_the_oldest_goes_first() -> void:
	for i: int in range(8):
		_wounds.add(_gash(1.0 + 0.05 * float(i)))
	assert_eq(_wounds.count(), ExactWounds.MAX_WOUNDS)
	assert_almost(_wounds.wounds()[0].points[0].y, 1.10, 0.0001, "the first two went")
	assert_almost(_wounds.wounds()[5].points[0].y, 1.35, 0.0001)
	var shown: int = _wounds.material().get_shader_parameter(&"wound_count")
	assert_eq(shown, 6)


func test_more_than_eight_points_are_thinned_and_one_point_becomes_a_short_gash() -> void:
	var w: ExactWound = _gash()
	w.points.clear()
	w.normals.clear()
	for i: int in range(12):
		w.points.append(Vector3(0.01 * float(i), 1.3, 0.12))
		w.normals.append(Vector3.BACK)
	_wounds.add(w)
	assert_eq(_wounds.wounds()[0].points.size(), ExactWounds.MAX_POINTS)
	assert_almost(_wounds.wounds()[0].points[7].x, 0.11, 0.0001, "both ends stay")
	var stab: ExactWound = _gash()
	stab.points = PackedVector3Array([Vector3(0.0, 1.1, 0.12)])
	stab.normals = PackedVector3Array([Vector3.BACK])
	_wounds.add(stab)
	assert_eq(_wounds.wounds()[1].points.size(), 2)


func test_gravity_in_rest_space_standing_on_the_back_and_on_the_face() -> void:
	var bone: int = _skeleton.find_bone("spine_02")
	_assert_down(_wounds.rest_gravity(bone), Vector3.DOWN, "standing")
	_model.rotation.y = PI
	_assert_down(_wounds.rest_gravity(bone), Vector3.DOWN, "standing, turned round")
	_model.rotation = Vector3(-PI / 2.0, 0.0, 0.0)          # the front to the sky: gravity goes in at the chest, out at the back
	_assert_down(_wounds.rest_gravity(bone), Vector3.FORWARD, "on the back")
	_model.rotation = Vector3(PI / 2.0, 0.0, 0.0)
	_assert_down(_wounds.rest_gravity(bone), Vector3.BACK, "on the face")


func test_gravity_follows_the_wounds_own_bone() -> void:
	var arm: int = _skeleton.find_bone("upperarm_l")
	var pose: Transform3D = _skeleton.get_bone_global_pose(arm)
	var lowered: Basis = Basis(Vector3.BACK, -PI / 2.0) * pose.basis       # the left arm from level to hanging
	_skeleton.set_bone_global_pose(arm, Transform3D(lowered, pose.origin))
	_assert_down(_wounds.rest_gravity(arm), Vector3.RIGHT, "down the hanging arm is toward the hand at rest")
	_assert_down(_wounds.rest_gravity(_skeleton.find_bone("spine_02")), Vector3.DOWN, "the trunk did not move")


func test_runs_lengthen_and_turn_when_the_body_falls() -> void:
	_wounds.add(_gash())
	assert_almost(_longest_run(), 0.0, 0.001, "a fresh cut has not run yet")
	_wounds.tick(2.0)
	var early: float = _longest_run()
	_wounds.tick(18.0)
	var late: float = _longest_run()
	assert_true(early > 0.02 and late > early * 2.0, "%f then %f" % [early, late])
	assert_almost(_wounds.wounds()[0].age_s, 20.0, 0.0001)
	assert_true(_uniform_vectors(&"ew_down")[0].y < -0.99, "down the chest")
	_model.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	_wounds.tick(0.1)
	assert_almost(_uniform_vectors(&"ew_down")[0].w, 0.0, 0.001, "a wound that faces the sky pools")
	assert_almost(_longest_run(), 0.0, 0.001)
	_model.rotation = Vector3(0.0, 0.0, PI / 2.0)          # on a side
	_wounds.tick(0.1)
	assert_true(absf(_uniform_vectors(&"ew_down")[0].x) > 0.99, "the runs turned with the body")


func test_blood_dries_after_the_wet_time() -> void:
	_wounds.add(_gash())
	_wounds.tick(60.0)
	assert_almost(_uniform_vectors(&"ew_info")[0].w, 0.0, 0.001)
	_wounds.tick(200.0)
	assert_almost(_uniform_vectors(&"ew_info")[0].w, 1.0, 0.001)


func test_reduced_gore_draws_a_line_and_no_runs() -> void:
	DismemberGuard.reduced_gore = true
	_wounds.add(_gash())
	_wounds.tick(20.0)
	var reduced: bool = _wounds.material().get_shader_parameter(&"ew_reduced")
	assert_true(reduced)
	assert_almost(_longest_run(), 0.0, 0.001)
	var cap: ShaderMaterial = ExactWounds.cap_material(0)
	var flat: bool = cap.get_shader_parameter(&"reduced_gore")
	assert_true(flat)


func test_tick_writes_at_ten_hertz_and_rests() -> void:
	_wounds.add(_gash())
	var had: int = _wounds.pushes
	for i: int in range(60):
		_wounds.tick(1.0 / 60.0)
	var written: int = _wounds.pushes - had
	assert_true(written >= 8 and written <= 11, "%d writes in a second" % written)
	for i: int in range(40):
		_wounds.tick(1.0)                      # the runs are full
	had = _wounds.pushes
	for i: int in range(60):
		_wounds.tick(1.0 / 60.0)
	assert_eq(_wounds.pushes, had, "a still body with full runs is not written again")
	_skeleton.rotation.x = PI * 0.5
	for i: int in range(30):
		_wounds.tick(1.0 / 60.0)
	assert_true(_wounds.pushes > had, "it falls: the runs turn")


func test_a_gash_on_top_of_a_gash_makes_one_deeper_wound() -> void:
	_wounds.add(_gash(1.3))
	_wounds.add(_gash(1.2))
	assert_eq(_wounds.count(), 2, "10 cm apart: two wounds")
	_wounds.add(_gash(1.305))
	assert_eq(_wounds.count(), 2, "half a centimetre apart: one of them again")
	assert_eq(_wounds.merges, 1)
	var deepest: float = 0.0
	for w: ExactWound in _wounds.wounds():
		deepest = maxf(deepest, w.depth)
	assert_true(deepest > 0.9, "deeper than either: %.2f" % deepest)


func test_the_seventh_wound_takes_the_place_of_the_smallest() -> void:
	for i: int in range(6):
		var w: ExactWound = _gash(1.0 + 0.07 * float(i))
		if i == 3:
			w.half_width_m = 0.004
		_wounds.add(w)
	_wounds.add(_gash(1.5))
	assert_eq(_wounds.count(), 6)
	var heights: PackedFloat32Array = PackedFloat32Array()
	for w: ExactWound in _wounds.wounds():
		heights.append(snappedf(w.points[0].y, 0.01))
	assert_false(heights.has(snappedf(1.21, 0.01)), "the small one went: %s" % str(heights))
	assert_true(heights.has(1.0), "not the oldest: %s" % str(heights))
