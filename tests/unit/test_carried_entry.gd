extends TestCase
## P3-V: an incomplete entry of fp_arms_carried.json is named when the file is loaded, not met as a broken arm later.


func test_the_shipped_entries_are_whole() -> void:
	var res: JSON = load(FpPoseTable.CARRIED_PATH) as JSON
	var root: Dictionary = res.data
	var weapons: Dictionary = root["weapons"]
	for id: String in weapons.keys():
		var entry: Dictionary = weapons[id]
		assert_eq(FpPoseTable.carried_problem(entry), "", id)


func test_a_missing_key_is_named() -> void:
	var res: JSON = load(FpPoseTable.CARRIED_PATH) as JSON
	var root: Dictionary = res.data
	var weapons: Dictionary = root["weapons"]
	var bow: Dictionary = weapons["wpn_bow"]
	var broken: Dictionary = bow.duplicate(true)
	broken.erase("idle_pose")
	assert_eq(FpPoseTable.carried_problem(broken), "lacks \"idle_pose\"")
	broken = bow.duplicate(true)
	var other: Dictionary = broken["second"]
	other.erase("screen")
	assert_eq(FpPoseTable.carried_problem(broken), "lacks \"second.screen\"")
