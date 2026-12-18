extends TestCase
## M1-10: village lamps and lit windows burn from dusk to dawn on one curve.


func test_night_factor_curve() -> void:
	assert_almost(NightLamp.night_factor(12.0), 0.0, 0.0001, "noon")
	assert_almost(NightLamp.night_factor(16.0), 0.0, 0.0001, "before dusk")
	assert_almost(NightLamp.night_factor(23.0), 1.0, 0.0001, "night")
	assert_almost(NightLamp.night_factor(2.0), 1.0, 0.0001, "small hours")
	assert_almost(NightLamp.night_factor(8.0), 0.0, 0.0001, "morning")
	var dusk: float = NightLamp.night_factor(17.8)
	assert_true(dusk > 0.1 and dusk < 0.9, "dusk is a ramp, got %f" % dusk)
	var dawn: float = NightLamp.night_factor(5.9)
	assert_true(dawn > 0.1 and dawn < 0.9, "dawn is a ramp, got %f" % dawn)
	assert_almost(NightLamp.night_factor(25.0), NightLamp.night_factor(1.0), 0.0001, "wraps at 24 h")


func test_lamp_follows_the_clock() -> void:
	var lamp: NightLamp = NightLamp.new()
	lamp.light_energy = 4.0
	lamp.day_floor = 0.25
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(lamp)
	lamp._apply(12.0)
	assert_almost(lamp.light_energy, 1.0, 0.0001, "the floor keeps a quarter by day")
	lamp._apply(23.0)
	assert_almost(lamp.light_energy, 4.0, 0.0001, "full at night")
	assert_true(lamp.is_in_group(&"lamp"), "in group lamp")
	lamp.queue_free()
