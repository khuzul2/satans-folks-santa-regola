extends TestCase
## VIS-29: the sun's soft shadow drew a net of dots on shaded skin at .5 degrees.


func test_the_sun_is_small_enough_and_the_moon_as_before() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var controller: WorldEnvironmentController = WorldEnvironmentController.new()
	var world: WorldEnvironment = WorldEnvironment.new()
	controller.world_environment = world
	controller.sun = DirectionalLight3D.new()
	controller.moon = DirectionalLight3D.new()
	for node: Node in [world, controller.sun, controller.moon]:
		controller.add_child(node)
	tree.root.add_child(controller)
	assert_almost(controller.sun.light_angular_distance, 0.3, 0.0001, "the sun")
	assert_almost(controller.moon.light_angular_distance, 0.5, 0.0001, "the moon as before")
	controller.free()
