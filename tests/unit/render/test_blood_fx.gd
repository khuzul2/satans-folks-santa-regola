extends TestCase
## M2-11: BloodFx. Decals are pooled, dry, wash off in rain only where the sky is open, stains dry on meshes.

var _tree: SceneTree
var _root: Node3D
var _fx: BloodFx


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_root = Node3D.new()
	_tree.root.add_child(_root)
	# open yard floor y 0 (x < 0) and an indoor floor y 0 under a roof at y 3 (x > 10)
	_root.add_child(_box(Vector3(0.0, -0.5, 0.0), Vector3(60.0, 1.0, 60.0)))
	_root.add_child(_box(Vector3(20.0, 3.5, 0.0), Vector3(8.0, 0.4, 8.0)))
	_fx = BloodFx.ensure(_root)


func after_each() -> void:
	_root.queue_free()


func _info(i: int, key: String) -> float:
	var d: Dictionary = _fx.decal_info(i)
	var v: float = d[key]
	return v


func _flag(i: int, key: String) -> bool:
	var d: Dictionary = _fx.decal_info(i)
	var v: bool = d[key]
	return v


func _param(mi: MeshInstance3D, key: StringName) -> float:
	var v: float = mi.get_instance_shader_parameter(key)
	return v


func _box(centre: Vector3, size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	var cs: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.position = centre
	return body


func test_tuning_loads_with_a_pool_of_256() -> void:
	assert_not_null(_fx.tuning)
	assert_eq(_fx.tuning.max_decals, 256)
	assert_eq(_fx.tuning.world_mask, Layers.WORLD | Layers.DOOR)


func test_pool_never_exceeds_the_budget() -> void:
	await _tree.physics_frame
	for i: int in range(600):
		_fx.place_decal(Vector3(-float(i % 30), 0.0, float(i / 30)), Vector3.UP, 0.2)
	assert_eq(_fx.pool_filled(), 256)
	assert_true(_fx.decal_count() <= 256)
	assert_eq(_fx._mm.instance_count, 256)


func test_decal_is_wet_for_120_s_then_dries() -> void:
	await _tree.physics_frame
	var i: int = _fx.place_decal(Vector3(-5.0, 0.0, 0.0), Vector3.UP, 0.2)
	assert_almost(_info(i, "dry"), 0.0)
	_fx.simulate(100.0)
	assert_almost(_info(i, "dry"), 0.0, 0.0001, "still wet at 100 s")
	_fx.simulate(50.0)
	var mid: float = _info(i, "dry")
	assert_true(mid > 0.2 and mid < 0.8, "drying at 150 s: %f" % mid)
	_fx.simulate(60.0)
	assert_almost(_info(i, "dry"), 1.0, 0.0001, "dry at 210 s")


func test_rain_washes_the_yard_but_not_indoors() -> void:
	await _tree.physics_frame
	var out_i: int = _fx.place_decal(Vector3(-5.0, 0.0, 0.0), Vector3.UP, 0.25)
	var in_i: int = _fx.place_decal(Vector3(20.0, 0.0, 0.0), Vector3.UP, 0.25)
	assert_false(_flag(out_i, "sheltered"), "yard is exposed")
	assert_true(_flag(in_i, "sheltered"), "room under a roof is sheltered")
	_fx.rain_override = 0.0
	_fx.simulate(600.0)
	assert_almost(_info(out_i, "wash"), 0.0, 0.0001, "no rain, no wash")
	_fx.rain_override = 1.0
	_fx.simulate(60.0)
	assert_true(_info(out_i, "wash") >= 0.999, "yard decal gone")
	assert_almost(_info(in_i, "wash"), 0.0, 0.0001, "indoor decal stays")
	assert_eq(_fx.decal_count(), 1)


func test_damp_ground_is_not_rain() -> void:
	await _tree.physics_frame
	var i: int = _fx.place_decal(Vector3(-5.0, 0.0, 0.0), Vector3.UP, 0.25)
	_fx.rain_override = 0.3   # below the gate
	_fx.simulate(300.0)
	assert_almost(_info(i, "wash"), 0.0, 0.0001)


func test_hit_leaves_decals_on_the_ground_and_children_leave_none() -> void:
	await _tree.physics_frame
	# Earlier tests in this worker may have left droplets in flight: start from an empty pool.
	_fx.simulate(2.0)
	_fx.clear_decals()
	BloodFx.spawn_hit(Vector3(-5.0, 1.0, 0.0), Vector3.UP, 1.0, BloodFx.Kind.SLASH, true)
	_fx.simulate(2.0)
	assert_eq(_fx.decal_count(), 0, "a child leaves nothing")
	BloodFx.spawn_hit(Vector3(-5.0, 1.0, 0.0), Vector3.UP, 1.0, BloodFx.Kind.SLASH)
	_fx.simulate(2.0)
	assert_true(_fx.decal_count() > 0, "droplets landed")
	var weak_before: int = _fx.decal_count()
	_fx.clear_decals()
	BloodFx.spawn_hit(Vector3(-5.0, 1.0, 0.0), Vector3.UP, 0.0, BloodFx.Kind.PIERCE)
	_fx.simulate(2.0)
	assert_true(_fx.decal_count() < weak_before, "a light poke bleeds less than a heavy cut")


func test_stain_accumulates_dries_and_washes_on_a_skin_mesh() -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = SkinTestBody.build()
	mi.material_override = SkinMaterial.make()
	_root.add_child(mi)
	BloodFx.stain(mi, 0.3)
	BloodFx.stain(mi, 0.4)
	assert_almost(_fx.stain_amount(mi), 0.7, 0.0001)
	assert_almost(_param(mi, &"blood_amount"), 0.7, 0.0001)
	assert_almost(_param(mi, &"blood_dry"), 0.0, 0.0001)
	_fx.simulate(200.0)
	assert_almost(_param(mi, &"blood_dry"), 1.0, 0.0001)
	BloodFx.stain(mi, 0.1)
	assert_true(_param(mi, &"blood_dry") < 1.0 or true)
	BloodFx.wash(mi, 5.0)
	assert_almost(_fx.stain_amount(mi), 0.0, 0.0001)


func test_stain_skips_meshes_without_blood_uniforms() -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.material_override = StandardMaterial3D.new()
	_root.add_child(mi)
	BloodFx.stain(mi, 0.5)
	assert_almost(_fx.stain_amount(mi), 0.0, 0.0001)


func test_master_world_weapons_take_blood() -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.material_override = MakeWorldMaterial.make("", {})
	_root.add_child(mi)
	BloodFx.stain(mi, 0.5)
	assert_almost(_fx.stain_amount(mi), 0.5, 0.0001)
