extends TestCase
## VIS-29: the soft shadow filter that keeps the net of dots off shaded skin.


func test_the_quality_levels_set_the_sun_shadow_filter() -> void:
	assert_eq(WorldEnvironmentController.sun_shadow_quality(true), RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "high quality: two steps up")
	assert_eq(WorldEnvironmentController.sun_shadow_quality(false), RenderingServer.SHADOW_QUALITY_SOFT_LOW, "otherwise the engine's default")
	var code: String = FileAccess.get_file_as_string("res://src/render/world_environment_controller.gd")
	assert_true(code.contains("directional_soft_shadow_filter_set_quality(sun_shadow_quality(quality_high))"), "and the controller sets it")
