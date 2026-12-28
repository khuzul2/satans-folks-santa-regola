extends TestCase
## The needle of a temptation check (game-design.md 4; NeedleRules) and the bell's lines of a talk file (studio/talk/plan.md).

const STEP: float = 1.0 / 60.0
const SHAPES: int = 64


var t: NeedleTuning = load(NeedleTuning.PATH) as NeedleTuning
var sin_rules: SinTuning = load("res://content/rules/sin.tres") as SinTuning


## Plays a whole check; `hand` 0 = nobody touches it, 1 = a hand that pushes towards the middle. Seconds outside the band.
func _outside(draw: int, band: float, hand: float) -> float:
	var shape: Vector2 = NeedleRules.shape(draw)
	var x: float = 0.0
	var elapsed: float = 0.0
	var outside: float = 0.0
	while elapsed < sin_rules.temptation_duration_s - 0.0001:
		var push: float = -signf(x) * hand if absf(x) > band * 0.4 else 0.0
		x = NeedleRules.held(x, elapsed, STEP, shape, push, 0.0, t)
		elapsed += STEP
		if not NeedleRules.inside(x, band):
			outside += STEP
	return outside


func test_needle_left_alone_fails_even_in_the_widest_band() -> void:
	var band: float = SinRules.band_width(2, 3, sin_rules)
	for i: int in range(SHAPES):
		var out: float = _outside(i * 31, band, 0.0)
		assert_true(SinRules.temptation_failed(out, sin_rules), "shape %d left alone: %.2f s outside" % [i, out])


func test_needle_held_passes_even_in_the_narrowest_band() -> void:
	var band: float = SinRules.band_width(6, 5, sin_rules)
	for i: int in range(SHAPES):
		var out: float = _outside(i * 31, band, 1.0)
		assert_false(SinRules.temptation_failed(out, sin_rules), "shape %d held: %.2f s outside" % [i, out])


func test_needle_shape_is_the_draws_own() -> void:
	assert_eq(NeedleRules.shape(12345), NeedleRules.shape(12345))
	assert_ne(NeedleRules.shape(2).x, NeedleRules.shape(3).x, "both sides")


func test_fallout_lines_are_built_with_their_keys() -> void:
	var build: DialogueBuild = DialogueBuild.new()
	var json: String = JSON.stringify({"id": "dlg_x", "npc": "npc_x", "start": "a",
			"nodes": [{"id": "a", "say": "Hm."}], "fallout": {"pride": "He shamed me.", "lust": "He looked."},
			"enough": "e", "shut": "h", "last": [{"say": "k"}]})
	assert_true(build.build({"x.json": json}), str(build.errors))
	var out: String = build.files["dlg_x.tres"]
	assert_true(out.contains("fallout = Dictionary[int, StringName]({%d: &\"DLG_X_F_PRIDE\", %d: &\"DLG_X_F_LUST\"})"
			% [Enums.Sin.PRIDE, Enums.Sin.LUST]), out)
	assert_true(build.csv.contains("DLG_X_F_PRIDE,He shamed me."), build.csv)
	assert_false(build.csv.contains("F_AVARICE"))


func test_fallout_is_refused_for_ire_and_in_a_dream() -> void:
	var build: DialogueBuild = DialogueBuild.new()
	var nodes: Array = [{"id": "a", "say": "Hm."}]
	assert_false(build.build({"x.json": JSON.stringify({"id": "dlg_x", "npc": "n", "start": "a", "nodes": nodes,
			"fallout": {"ire": "No."}})}))
	assert_false(build.build({"x.json": JSON.stringify({"id": "dlg_x", "npc": "n", "start": "a", "nodes": nodes,
			"dream": true, "fallout": {"pride": "No."}})}))


func test_every_sin_has_words_for_its_pull_and_both_ways_to_resist_name_their_keys() -> void:
	for sin_id: int in Enums.Sin.values():
		assert_true(TemptationNeedle.PULL_KEYS.has(sin_id), "words for sin %d" % sin_id)
		var key: StringName = TemptationNeedle.PULL_KEYS[sin_id]
		assert_true(tr(key) != String(key), "%s is in the text table" % key)
	assert_true(TemptationNeedle.how_text(false).begins_with("[%s] [%s]" % [InteractPrompt.key_for(InputActions.MOVE_LEFT),
			InteractPrompt.key_for(InputActions.MOVE_RIGHT)]), "holding names the two keys")
	assert_true(TemptationNeedle.how_text(true).begins_with("[%s]" % InteractPrompt.key_for(InputActions.INTERACT)), "the single press names its key")
