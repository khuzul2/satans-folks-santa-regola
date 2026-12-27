extends TestCase
## The shops are what content_src/shops.json builds, and the validator catches what a shop or a counter must not have.

const OUTSIDE: String = "\"enough\":\"e\",\"shut\":\"h\",\"last\":[{\"say\":\"k\"}],"


func test_the_committed_shops_are_what_the_source_builds() -> void:
	var build: ShopBuild = ShopBuild.new()
	assert_true(build.build(FileAccess.get_file_as_string(ShopBuild.SOURCE)), str(build.errors))
	var on_disk: Array[String] = []
	for f: String in DirAccess.get_files_at(ShopBuild.OUT_DIR):
		if f.trim_suffix(".remap").ends_with(".tres"):
			on_disk.append(f.trim_suffix(".remap"))
	assert_eq(on_disk.size(), build.files.size(), "one file per shop")
	for f: String in build.files:
		assert_eq(FileAccess.get_file_as_string(ShopBuild.OUT_DIR.path_join(f)), build.files[f],
				f + " (run tools/validate/build_shops.tscn)")


func test_what_cannot_be_built_is_refused() -> void:
	var build: ShopBuild = ShopBuild.new()
	assert_false(build.build("[{\"id\":\"shop_a\",\"npc\":\"npc_a\",\"offers\":[{\"itme\":\"x\",\"price\":1}]}]"))
	assert_false(build.build("[{\"id\":\"shop_a\",\"npc\":\"npc_a\",\"offers\":[{\"item\":\"x\",\"price\":1.5}]}]"))
	assert_false(build.build("{"))


func test_the_validator_catches_a_bad_counter_and_a_bad_row() -> void:
	for rule: String in ["dialogue_trade", "shop_offer"]:
		var base: String = "res://tests/fixtures/validate/content".path_join(rule)
		var check: ContentCheck = ContentCheck.new()
		check.run(base.path_join("content"), base.path_join("text"), "", "")
		var fired: Array[String] = []
		for f: String in check.failures:
			fired.append(f.get_slice(" ", 1))
		assert_eq(fired, [rule] as Array[String], str(check.failures))


func test_the_builder_makes_a_counter_and_refuses_a_bad_one() -> void:
	var build: DialogueBuild = DialogueBuild.new()
	var sources: Dictionary[String, String] = {"a.json": "{\"id\":\"dlg_a\",\"npc\":\"npc_a\",\"start\":\"a\"," + OUTSIDE + "\"nodes\":["
			+ "{\"id\":\"a\",\"say\":\"x\",\"trade\":\"shop_a\",\"poor\":\"b\"},"
			+ "{\"id\":\"b\",\"say\":\"y\",\"choices\":[{\"say\":\"z\",\"cede\":\"avarice\",\"whisper\":\"w\",\"trade\":true},{\"say\":\"n\"}]}]}"}
	assert_true(build.build(sources), str(build.errors))
	var text: String = build.files["dlg_a.tres"]
	assert_true(text.contains("shop_id = &\"shop_a\"") and text.contains("poor_id = &\"b\"") and text.contains("buys = true"))
	for bad: Array in [["\"say\":\"x\",\"poor\":\"a\"", "without `trade`"], ["\"say\":\"x\",\"trade\":\"shop_a\",\"poor\":\"c\"", "no node"],
			["\"say\":\"x\",\"choices\":[{\"say\":\"z\",\"trade\":true}]", "avarice"]]:
		sources["a.json"] = "{\"id\":\"dlg_a\",\"npc\":\"npc_a\",\"start\":\"a\",%s\"nodes\":[{\"id\":\"a\",%s}]}" % [OUTSIDE, bad[0]]
		assert_false(build.build(sources))
		var words: String = bad[1]
		assert_true("; ".join(build.errors).contains(words), str(build.errors))
