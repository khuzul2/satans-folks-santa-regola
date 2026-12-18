class_name TestDeedRules
extends TestCase
## GD 6 and 10 deed tables: every row, repeat limits, caps, seen or unseen.

const SHADOW_DEEDS: Array[String] = [
	"deed_truth", "deed_ritual_first", "deed_ritual_new", "deed_ritual_repeat", "deed_crypt_opened",
	"deed_book_taken", "deed_relic_taken", "deed_miclet_bargain", "deed_miclet_woken", "deed_cave_unsealed",
	"deed_cultist_awakened", "deed_murder", "deed_murder_key", "deed_murder_child", "deed_execution_ire",
	"deed_offering",
]
const STANDING_DEEDS: Array[String] = [
	"deed_errand", "deed_mass", "deed_seen_bloody", "deed_trespass", "deed_theft", "deed_trait_exposed",
	"deed_violence", "deed_gossip", "deed_interrogated", "deed_body_found",
]

var mem: Dictionary[String, float] = {}
var groups: Dictionary[StringName, int] = {}


func _def(id: String) -> DeedDef:
	return load("res://content/deeds/%s.tres" % id) as DeedDef


func _book(id: String, subject: StringName, seen: bool, day: int = 1, hours: float = 30.0) -> DeedBooking:
	var b: DeedBooking = DeedRules.book(_def(id), subject, seen, day, hours, mem, groups)
	DeedRules.commit(b, mem, groups)
	return b


func test_all_26_deeds_exist_with_their_ids() -> void:
	for id: String in SHADOW_DEEDS + STANDING_DEEDS:
		var d: DeedDef = _def(id)
		assert_not_null(d, id)
		if d != null:
			assert_eq(d.id, StringName(id))
	assert_eq(SHADOW_DEEDS.size() + STANDING_DEEDS.size(), 26)


func test_table_6_standing_values() -> void:
	var want: Dictionary[String, int] = {
		"deed_errand": 25, "deed_mass": 15, "deed_seen_bloody": -25, "deed_trespass": -25, "deed_theft": -50,
		"deed_trait_exposed": -50, "deed_violence": -50, "deed_gossip": -25, "deed_interrogated": -25,
		"deed_body_found": -10,
	}
	for id: String in want:
		var d: DeedDef = _def(id)
		assert_eq(d.standing, want[id], id)
		assert_eq(d.points_seen, 0, id + " raises no Shadow")
		assert_eq(d.points_unseen, 0, id)


func test_table_6_limits() -> void:
	var want: Dictionary[String, Enums.DeedRepeat] = {
		"deed_errand": Enums.DeedRepeat.PER_SUBJECT_AND_DAY, "deed_mass": Enums.DeedRepeat.PER_DAY,
		"deed_seen_bloody": Enums.DeedRepeat.PER_HOUR, "deed_trespass": Enums.DeedRepeat.PER_SUBJECT_AND_DAY,
		"deed_theft": Enums.DeedRepeat.PER_SUBJECT_AND_DAY, "deed_trait_exposed": Enums.DeedRepeat.PER_SUBJECT_AND_DAY,
		"deed_violence": Enums.DeedRepeat.PER_SUBJECT_AND_DAY, "deed_gossip": Enums.DeedRepeat.PER_SUBJECT_AND_DAY,
		"deed_interrogated": Enums.DeedRepeat.PER_DAY, "deed_body_found": Enums.DeedRepeat.PER_SUBJECT,
	}
	for id: String in want:
		assert_eq(_def(id).repeat, want[id], id)


func test_table_10_points_and_standing() -> void:
	# id: [unseen, seen, standing, cap]
	var want: Dictionary[String, Array] = {
		"deed_truth": [8, 8, 0, 0], "deed_ritual_first": [10, 10, -100, 0], "deed_ritual_new": [6, 6, -100, 0],
		"deed_ritual_repeat": [2, 2, -100, 6], "deed_crypt_opened": [15, 15, 0, 0], "deed_book_taken": [8, 8, 0, 0],
		"deed_relic_taken": [6, 6, -50, 0], "deed_miclet_bargain": [10, 10, 0, 0], "deed_miclet_woken": [15, 15, 0, 0],
		"deed_cave_unsealed": [25, 25, -100, 0], "deed_cultist_awakened": [4, 4, 0, 0], "deed_murder": [2, 5, -100, 30],
		"deed_murder_key": [8, 8, -100, 0], "deed_murder_child": [12, 12, -400, 0], "deed_execution_ire": [0, 4, 0, 20],
		"deed_offering": [1, 1, -50, 5],
	}
	for id: String in want:
		var d: DeedDef = _def(id)
		var row: Array = want[id]
		assert_eq(d.points_unseen, row[0], id + " unseen")
		assert_eq(d.points_seen, row[1], id + " seen")
		assert_eq(d.standing, row[2], id + " standing")
		assert_eq(d.cap, row[3], id + " cap")


func test_table_10_repeat_kinds() -> void:
	assert_eq(_def("deed_truth").repeat, Enums.DeedRepeat.PER_SUBJECT)
	assert_eq(_def("deed_ritual_first").repeat, Enums.DeedRepeat.ONCE)
	assert_eq(_def("deed_ritual_new").repeat, Enums.DeedRepeat.PER_SUBJECT)
	assert_eq(_def("deed_ritual_repeat").repeat, Enums.DeedRepeat.ALWAYS)
	for id: String in ["deed_crypt_opened", "deed_book_taken", "deed_relic_taken", "deed_miclet_bargain",
			"deed_miclet_woken", "deed_cave_unsealed"]:
		assert_eq(_def(id).repeat, Enums.DeedRepeat.ONCE, id)
	for id: String in ["deed_cultist_awakened", "deed_murder_key", "deed_murder_child"]:
		assert_eq(_def(id).repeat, Enums.DeedRepeat.PER_SUBJECT, id)


func test_truth_is_8_each_and_seven_make_56() -> void:
	var total: int = 0
	for i: int in range(1, 8):
		var b: DeedBooking = _book("deed_truth", StringName("tru_%d" % i), false)
		assert_true(b.booked)
		total += b.shadow_points
	assert_eq(total, 56)
	assert_false(_book("deed_truth", &"tru_1", false).booked, "a Truth is spoken once")


func test_once_deeds_book_once() -> void:
	assert_eq(_book("deed_crypt_opened", &"", false).shadow_points, 15)
	assert_false(_book("deed_crypt_opened", &"", false).booked)
	assert_eq(_book("deed_ritual_first", &"rit_1", true).shadow_points, 10)
	assert_false(_book("deed_ritual_first", &"rit_1", true).booked)


func test_ritual_repeat_three_times_in_total() -> void:
	var total: int = 0
	var booked: int = 0
	for i: int in range(5):
		var b: DeedBooking = _book("deed_ritual_repeat", &"rit_1", true)
		if b.booked:
			booked += 1
			total += b.shadow_points
	assert_eq(booked, 3)
	assert_eq(total, 6)


func test_murder_unseen_2_seen_5_cap_30() -> void:
	assert_eq(_book("deed_murder", &"v1", false).shadow_points, 2)
	assert_eq(_book("deed_murder", &"v2", true).shadow_points, 5)
	assert_eq(groups[&"murder"], 7)


func test_murder_cap_clamps_the_last_and_then_stops() -> void:
	for i: int in range(5):
		_book("deed_murder", StringName("v%d" % i), true)       # 25
	var last: DeedBooking = _book("deed_murder", &"v5", true)
	assert_eq(last.shadow_points, 5, "30 reached exactly")
	assert_false(_book("deed_murder", &"v6", true).booked, "cap reached")
	assert_eq(groups[&"murder"], 30)


func test_murder_cap_partial() -> void:
	groups[&"murder"] = 28
	assert_eq(_book("deed_murder", &"x", true).shadow_points, 2, "only the remainder")


func test_key_and_child_murder_are_per_victim_and_outside_the_cap() -> void:
	assert_eq(_book("deed_murder_key", &"npc_priest", false).shadow_points, 8)
	assert_false(_book("deed_murder_key", &"npc_priest", false).booked)
	assert_eq(_book("deed_murder_child", &"amb_child_1", true).shadow_points, 12)
	assert_eq(_book("deed_murder_child", &"amb_child_2", true).shadow_points, 12)
	assert_false(groups.has(&"murder"))


func test_child_murder_takes_standing_to_minus_two() -> void:
	var tun: StandingTuning = load("res://content/rules/standing.tres") as StandingTuning
	var b: DeedBooking = _book("deed_murder_child", &"amb_child_1", true)
	assert_eq(StandingRules.add(200, b.standing_delta, tun), -200)
	assert_eq(StandingRules.add(0, b.standing_delta, tun), -200)


func test_ire_execution_only_when_seen_cap_20() -> void:
	assert_eq(_book("deed_execution_ire", &"v", false).shadow_points, 0)
	var total: int = 0
	for i: int in range(8):
		total += _book("deed_execution_ire", StringName("v%d" % i), true).shadow_points
	assert_eq(total, 20)


func test_offering_five_in_total() -> void:
	var total: int = 0
	for i: int in range(8):
		total += _book("deed_offering", &"goat", true).shadow_points
	assert_eq(total, 5)


func test_four_cultists() -> void:
	var total: int = 0
	for i: int in range(4):
		total += _book("deed_cultist_awakened", StringName("amb_%d" % i), false).shadow_points
	assert_eq(total, 16)
	assert_false(_book("deed_cultist_awakened", &"amb_0", false).booked)


func test_standing_applies_only_when_seen() -> void:
	assert_eq(_book("deed_theft", &"npc_smith", false).standing_delta, 0, "unseen")
	assert_eq(_book("deed_theft", &"npc_baker", true).standing_delta, -50)
	assert_eq(_book("deed_ritual_first", &"r", false).standing_delta, 0)
	assert_eq(_book("deed_relic_taken", &"rel", true).standing_delta, -50)


func test_once_per_owner_and_day() -> void:
	assert_true(_book("deed_theft", &"npc_smith", true, 1).booked)
	assert_false(_book("deed_theft", &"npc_smith", true, 1).booked, "same owner, same day")
	assert_true(_book("deed_theft", &"npc_baker", true, 1).booked, "another owner")
	assert_true(_book("deed_theft", &"npc_smith", true, 2).booked, "next day")


func test_once_per_day_deeds() -> void:
	assert_true(_book("deed_mass", &"", true, 1).booked)
	assert_false(_book("deed_mass", &"", true, 1).booked)
	assert_true(_book("deed_mass", &"", true, 2).booked)
	assert_true(_book("deed_interrogated", &"", true, 3).booked)
	assert_false(_book("deed_interrogated", &"", true, 3).booked)


func test_seen_bloody_once_per_in_game_hour() -> void:
	assert_true(_book("deed_seen_bloody", &"", true, 1, 30.2).booked)
	assert_false(_book("deed_seen_bloody", &"", true, 1, 30.9).booked)
	assert_true(_book("deed_seen_bloody", &"", true, 1, 31.0).booked)


func test_body_found_once_per_body() -> void:
	assert_eq(_book("deed_body_found", &"body_1", true, 1).standing_delta, -10)
	assert_false(_book("deed_body_found", &"body_1", true, 5).booked)
	assert_true(_book("deed_body_found", &"body_2", true, 5).booked)


func test_errand_standing() -> void:
	assert_eq(_book("deed_errand", &"amb_1", true, 1).standing_delta, 25)
	assert_false(_book("deed_errand", &"amb_1", true, 1).booked)
	assert_true(_book("deed_errand", &"amb_2", true, 1).booked)


func test_book_alone_does_not_mutate_memory() -> void:
	var b: DeedBooking = DeedRules.book(_def("deed_crypt_opened"), &"", false, 1, 30.0, mem, groups)
	assert_true(b.booked)
	assert_true(mem.is_empty())
	assert_true(DeedRules.book(_def("deed_crypt_opened"), &"", false, 1, 30.0, mem, groups).booked, "not committed yet")
