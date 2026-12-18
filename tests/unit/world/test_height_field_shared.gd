extends TestCase
## HeightField.shared() reads the heightmap once; load_default() still gives fresh copies.


func test_shared_is_one_cached_instance() -> void:
	var a: HeightField = HeightField.shared()
	var b: HeightField = HeightField.shared()
	assert_not_null(a)
	assert_true(a == b, "same instance")
	var fresh: HeightField = HeightField.load_default()
	assert_true(fresh != a, "load_default is a fresh copy")
	assert_almost(fresh.height_at(0.0, 470.0), a.height_at(0.0, 470.0), 0.0001)
