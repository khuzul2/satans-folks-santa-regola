class_name TestCase
extends RefCounted
## Base class of every test. Methods named `test_*` are run by run_tests.gd.
## Assertions record failures instead of throwing; any recorded failure fails the test.

var failures: Array[String] = []


func before_each() -> void:
	pass


func after_each() -> void:
	pass


func fail(msg: String = "") -> void:
	failures.append(msg if msg != "" else "failed")


func assert_true(cond: bool, msg: String = "") -> void:
	if not cond:
		fail("assert_true: " + msg)


func assert_false(cond: bool, msg: String = "") -> void:
	if cond:
		fail("assert_false: " + msg)


func assert_eq(a: Variant, b: Variant, msg: String = "") -> void:
	if typeof(a) != typeof(b) or a != b:
		fail("assert_eq: %s != %s %s" % [var_to_str(a), var_to_str(b), msg])


func assert_ne(a: Variant, b: Variant, msg: String = "") -> void:
	if typeof(a) == typeof(b) and a == b:
		fail("assert_ne: both are %s %s" % [var_to_str(a), msg])


func assert_almost(a: float, b: float, eps: float = 0.0001, msg: String = "") -> void:
	if absf(a - b) > eps:
		fail("assert_almost: %s vs %s (eps %s) %s" % [a, b, eps, msg])


func assert_null(v: Variant, msg: String = "") -> void:
	if v != null:
		fail("assert_null: got %s %s" % [var_to_str(v), msg])


func assert_not_null(v: Variant, msg: String = "") -> void:
	if v == null:
		fail("assert_not_null: " + msg)
