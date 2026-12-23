extends TestCase
## P3-V: the viewmodel keeps its own depth order: of two points of a hand the nearer one must keep the greater depth (the engine's depth buffer is reversed: 1 is
## the near plane), or the far side of the hand is drawn over its near side. A unit test cannot run a shader, so the depth statements are read from
## shaders/inc/viewmodel.gdshaderinc and evaluated here with Expression; what is mirrored by hand is only the reversed projection of a camera and the set-back
## point (`c = proj * vec4(v.xy, v.z - vm.y * (f - 1.0), 1.0)`, asserted to be in the file). `gd.py capture vm_depth_check` draws the same thing with the real shader.

const SHADER: String = "res://shaders/inc/viewmodel.gdshaderinc"
const NEAR: float = 0.03
const FAR: float = 400.0
const PUSH: float = 0.27          # vm_ref_depth_m x (f - 1) at the game's camera


func mix(a: float, b: float, w: float) -> float:
	return lerpf(a, b, w)


## Clip z and w of a point `dist` metres ahead, reversed depth.
func _clip(dist: float) -> Vector2:
	return Vector2(NEAR * (FAR - dist) / (FAR - NEAR), dist)


## The depth the shader writes for a point `dist` metres ahead with the z squash `squash`.
func _depth(dist: float, squash: float) -> float:
	var source: String = FileAccess.get_file_as_string(SHADER)
	assert_true(source.contains("vec4 c = proj * vec4(v.xy, v.z - vm.y * (f - 1.0), 1.0);"), "the set-back point the test mirrors")
	var real: Vector2 = _clip(dist)
	var c: Vector2 = _clip(dist + PUSH)
	var found: int = 0
	for line: String in source.split("\n"):
		var text: String = line.strip_edges()
		if not text.begins_with("c.z = "):
			continue
		found += 1
		var formula: String = text.trim_prefix("c.z = ").get_slice(";", 0)
		for part: String in ["real.z", "real.w", "c.z", "c.w", "vm.z"]:
			formula = formula.replace(part, part.replace(".", "_"))
		var e: Expression = Expression.new()
		assert_eq(e.parse(formula, ["real_z", "real_w", "c_z", "c_w", "vm_z"]), OK, "the depth statement reads: " + formula)
		var value: Variant = e.execute([real.x, real.y, c.x, c.y, squash], self)
		assert_false(e.has_execute_failed(), "it evaluates: " + formula)
		var z: float = value
		c.x = z
	assert_true(found > 0, "the shader still sets c.z")
	return c.x / c.y


func test_the_nearer_point_of_the_viewmodel_keeps_the_greater_depth() -> void:
	var feel: CombatFeel = CombatFeel.new()
	for squash: float in [0.0, feel.vm_squash, 1.0]:
		for pair: Vector2 in [Vector2(0.20, 0.21), Vector2(0.30, 0.45), Vector2(0.45, 1.2)]:
			var near_d: float = _depth(pair.x, squash)
			var far_d: float = _depth(pair.y, squash)
			assert_true(near_d > far_d, "squash %.2f: %.2f m (%.6f) is in front of %.2f m (%.6f)" % [squash, pair.x, near_d, pair.y, far_d])
			assert_true(near_d < 1.0 and far_d > 0.0, "inside the depth range")


func test_the_viewmodel_is_drawn_in_front_of_the_world() -> void:
	var feel: CombatFeel = CombatFeel.new()
	var wall: Vector2 = _clip(0.15)
	assert_true(_depth(1.2, feel.vm_squash) > wall.x / wall.y, "a blade tip 1.2 m out still covers a wall 0.15 m from the eye")
