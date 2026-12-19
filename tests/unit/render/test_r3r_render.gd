extends TestCase
## PM1-R3-R: the dawn fog follows the sky only inside its window; the inn's mirror stops shining; the hearth fire is built.


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func test_fog_match_window() -> void:
	var t: LightTuning = load("res://content/light/light_tuning.tres") as LightTuning
	assert_almost(WorldEnvironmentController.fog_match_weight(1.0, t), 0.0, 0.0001, "night")
	assert_almost(WorldEnvironmentController.fog_match_weight(12.0, t), 0.0, 0.0001, "noon")
	assert_almost(WorldEnvironmentController.fog_match_weight(6.5, t), 1.0, 0.0001, "dawn")
	assert_almost(WorldEnvironmentController.fog_match_weight(20.0, t), 0.0, 0.0001, "dusk keeps its amber fog")
	var mid: float = WorldEnvironmentController.fog_match_weight(4.0, t)
	assert_true(mid > 0.0 and mid < 1.0, "ramp %f" % mid)


func test_mirror_is_dull() -> void:
	var root: Node3D = Node3D.new()
	_tree().root.add_child(root)
	var dressing: InnDressing = InnDressing.new()
	dressing.tuning = load("res://content/light/light_tuning.tres") as LightTuning
	root.add_child(dressing)
	var mirror: MeshInstance3D = MeshInstance3D.new()
	mirror.name = "Mirror"
	mirror.mesh = QuadMesh.new()
	root.add_child(mirror)
	var mat: StandardMaterial3D = mirror.material_override as StandardMaterial3D
	assert_not_null(mat, "mirror material swapped")
	if mat != null:
		assert_true(mat.metallic < 0.1 and mat.roughness > 0.4, "no bright metal")
	root.free()


func test_hearth_fire_replaces_boxes() -> void:
	var root: Node3D = Node3D.new()
	_tree().root.add_child(root)
	var dressing: InnDressing = InnDressing.new()
	dressing.tuning = load("res://content/light/light_tuning.tres") as LightTuning
	root.add_child(dressing)
	var fire: MeshInstance3D = MeshInstance3D.new()
	fire.name = "HearthFire"
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.45, 0.65, 1.1)
	fire.mesh = box
	root.add_child(fire)
	dressing._build_fire(fire)
	assert_false(fire.visible, "boxes hidden")
	var fx: Node = root.get_node_or_null("HearthFx")
	assert_not_null(fx, "fire built")
	if fx != null:
		assert_not_null(fx.get_node_or_null("Embers"), "embers")
		assert_not_null(fx.get_node_or_null("Flame0"), "flame cards")
	root.free()
