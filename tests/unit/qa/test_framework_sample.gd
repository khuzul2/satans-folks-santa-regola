extends TestCase


func test_assertions_pass() -> void:
	assert_true(true)
	assert_false(false)
	assert_eq(3, 3)
	assert_ne(3, 4)
	assert_almost(0.1 + 0.2, 0.3)
	assert_null(null)
	assert_not_null(RefCounted.new())
