extends TestCase
## P3-Z3: what a blow on something solid throws. Stone and iron: a few thin warm sparks and soft dust; wood: splinters and dust, no sparks. Nothing with a
## hard square face, and all of it fades out near the eye.

var _root: Node3D


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _spawn(surface: StringName, power: float) -> SolidImpact:
	after_each()
	_root = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_root)
	return SolidImpact.spawn(_root, Vector3.ZERO, Vector3.FORWARD, surface, power)


func _fades_near(mesh: Mesh) -> bool:
	var mat: StandardMaterial3D = (mesh as PrimitiveMesh).material as StandardMaterial3D
	return mat.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA and mat.distance_fade_min_distance > 0.1 \
			and mat.distance_fade_max_distance > mat.distance_fade_min_distance


func test_stone_and_iron_throw_few_thin_warm_short_sparks() -> void:
	var tuning: MoodTuning = MoodTuning.new()
	for surface: StringName in [&"stone", &"metal"]:
		var fx: SolidImpact = _spawn(surface, 2.0)
		var s: CPUParticles3D = fx.sparks_fx
		assert_not_null(s, "%s sparks" % surface)
		assert_true(s.amount <= 14, "a few sparks (%d)" % s.amount)
		assert_true(s.lifetime <= 0.3, "short-lived")
		var size: Vector3 = (s.mesh as BoxMesh).size
		assert_true(size.x <= 0.005 and size.z <= 0.005 and size.y > 4.0 * size.x, "thin slivers %s" % size)
		assert_true(s.particle_flag_align_y, "along their flight")
		for at: float in [0.0, 0.45]:
			assert_true(MoodGrade.fire_mask(s.color_ramp.sample(at), tuning) > 0.95, "the grade keeps the fire colour at %.2f" % at)
		assert_true(_fades_near(s.mesh), "sparks fade near the eye")
		assert_null(fx.chips_fx, "no splinters off %s" % surface)


func test_wood_and_soft_things_throw_no_sparks() -> void:
	for surface: StringName in [&"wood", &"earth"]:
		var fx: SolidImpact = _spawn(surface, 2.0)
		assert_null(fx.sparks_fx, "no sparks off %s" % surface)
		assert_eq(fx.chips_fx != null, surface == &"wood", "splinters only off wood")


func test_the_dust_is_a_soft_puff_that_fades_near_the_eye() -> void:
	for surface: StringName in [&"stone", &"wood"]:
		var fx: SolidImpact = _spawn(surface, 2.0)
		var quad: QuadMesh = fx.dust_fx.mesh as QuadMesh
		var tex: GradientTexture2D = (quad.material as StandardMaterial3D).albedo_texture as GradientTexture2D
		assert_not_null(tex, "a textured puff")
		assert_eq(tex.gradient.sample(1.0).a, 0.0, "clear at its rim")
		assert_true(fx.dust_fx.color_ramp.sample(0.0).a <= 0.3, "faint")
		assert_true(_fades_near(quad), "dust fades near the eye")
