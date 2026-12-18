extends TestCase
## PM1-F2: the one dusk/dawn curve of the building lights (content/world/night_lights.tres) and the staggering.

var _curve: NightLightsCurve


func before_each() -> void:
	_curve = load("res://content/world/night_lights.tres") as NightLightsCurve


func test_the_resource_loads() -> void:
	assert_not_null(_curve, "content/world/night_lights.tres is a NightLightsCurve")


func test_day_is_dark_night_is_lit() -> void:
	for key: float in [0.0, 0.37, 1.0]:
		assert_almost(_curve.level(12.0, key), 0.0, 0.0001, "noon k=%f" % key)
		assert_almost(_curve.level(18.9, key), 0.0, 0.0001, "before 19:00 k=%f" % key)
		assert_almost(_curve.level(20.6, key), 1.0, 0.0001, "after 20:30 k=%f" % key)
		assert_almost(_curve.level(23.0, key), 1.0, 0.0001, "night k=%f" % key)
		assert_almost(_curve.level(3.0, key), 1.0, 0.0001, "small hours k=%f" % key)
		assert_almost(_curve.level(7.0, key), 0.0, 0.0001, "morning k=%f" % key)


func test_lights_come_on_one_by_one() -> void:
	# At 19:45 some buildings are lit, some half, some not yet: the window is spread by the key.
	var off: int = 0
	var on: int = 0
	for i: int in range(21):
		var v: float = _curve.level(19.75, float(i) / 20.0)
		if v < 0.01:
			off += 1
		if v > 0.99:
			on += 1
	assert_true(off >= 3 and on >= 3, "mixed at 19:45 (off %d, on %d)" % [off, on])
	# The earliest building starts at 19:00, the last is fully on by 20:30.
	assert_true(_curve.level(19.2, 0.0) > 0.05, "the first building is already coming on at 19:12")
	assert_almost(_curve.level(20.5, 1.0), 1.0, 0.0001, "the last building is on at 20:30")
	# Monotonic through the evening for any key.
	var last: float = 0.0
	for step: int in range(0, 200):
		var v2: float = _curve.level(19.0 + 1.6 * float(step) / 199.0, 0.5)
		assert_true(v2 >= last - 0.0001, "monotonic")
		last = v2


func test_dawn_goes_out_between_five_and_seven() -> void:
	assert_almost(_curve.level(4.9, 0.5), 1.0, 0.0001, "still lit at 04:54")
	assert_almost(_curve.level(6.9, 0.5), 0.0, 0.0001, "dark at 06:54")
	var mid: float = _curve.level(5.9, 0.5)
	assert_true(mid > 0.0 and mid < 1.0, "dawn is a ramp")


func test_the_stagger_is_deterministic() -> void:
	var a: float = NightLightsCurve.key_from("/root/World/PlaceLoader/poi_baker/Building")
	var b: float = NightLightsCurve.key_from("/root/World/PlaceLoader/poi_baker/Building")
	assert_almost(a, b, 0.0, "same path, same draw")
	var seen: Dictionary[int, bool] = {}
	for id: String in ["poi_baker", "poi_smith", "poi_rectory", "poi_house_1", "poi_house_2", "poi_house_3", "poi_square_row_1",
			"poi_square_row_2", "poi_square_row_3", "poi_church"]:
		var k: float = NightLightsCurve.key_from("/root/World/PlaceLoader/%s/Building" % id)
		assert_true(k >= 0.0 and k <= 1.0, "draw in range")
		seen[roundi(k * 10.0)] = true
	assert_true(seen.size() >= 5, "the draws spread over the window (%d buckets)" % seen.size())
