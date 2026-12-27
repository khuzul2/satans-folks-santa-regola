class_name TestCase
extends RefCounted
## Base class of every test. Methods named `test_*` are run by run_tests.gd.
## Assertions record failures instead of throwing; any recorded failure fails the test.

var failures: Array[String] = []


func before_each() -> void:
	pass


func after_each() -> void:
	pass


## A value for a failure message. Never var_to_str on an object or what may hold one: it writes out every property, node by node,
## until the engine crashes (signal 11, seen with a CombatActor).
static func _say(v: Variant) -> String:
	if typeof(v) == TYPE_OBJECT or typeof(v) == TYPE_ARRAY or typeof(v) == TYPE_DICTIONARY:
		return str(v)
	return var_to_str(v)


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
		fail("assert_eq: %s != %s %s" % [_say(a), _say(b), msg])


func assert_ne(a: Variant, b: Variant, msg: String = "") -> void:
	if typeof(a) == typeof(b) and a == b:
		fail("assert_ne: both are %s %s" % [_say(a), msg])


func assert_almost(a: float, b: float, eps: float = 0.0001, msg: String = "") -> void:
	if absf(a - b) > eps:
		fail("assert_almost: %s vs %s (eps %s) %s" % [a, b, eps, msg])


func assert_null(v: Variant, msg: String = "") -> void:
	if v != null:
		fail("assert_null: got %s %s" % [_say(v), msg])


func assert_not_null(v: Variant, msg: String = "") -> void:
	if v == null:
		fail("assert_not_null: " + msg)
