class_name TestDogRules
extends TestCase
## The pure rules of the village's dogs (DogRules), with the values they ship with.


func _t() -> VillageDogsTuning:
	return load(VillageDogsTuning.PATH) as VillageDogsTuning


func test_night_wakes_within_8_m_or_5_when_sneaking() -> void:
	var t: VillageDogsTuning = _t()
	assert_eq(DogRules.react(true, 7.9, false, false, true, t), DogRules.React.WAKE)
	assert_eq(DogRules.react(true, 8.1, false, false, true, t), DogRules.React.NONE)
	assert_eq(DogRules.react(true, 5.1, true, false, true, t), DogRules.React.NONE, "sneaking")
	assert_eq(DogRules.react(true, 4.9, true, false, true, t), DogRules.React.WAKE)
	assert_eq(DogRules.react(true, 1.0, false, true, false, t), DogRules.React.NONE, "it has just barked")


func test_by_day() -> void:
	var t: VillageDogsTuning = _t()
	assert_eq(DogRules.react(false, 5.9, false, false, true, t), DogRules.React.LOOK)
	assert_eq(DogRules.react(false, 6.1, false, false, true, t), DogRules.React.NONE)
	assert_eq(DogRules.react(false, 1.9, false, false, true, t), DogRules.React.GREET)
	assert_eq(DogRules.react(false, 7.9, false, true, true, t), DogRules.React.STARE, "blood")
	assert_eq(DogRules.react(false, 1.9, false, true, true, t), DogRules.React.BACK_OFF, "blood comes before friendliness")


func test_barking_ends() -> void:
	var t: VillageDogsTuning = _t()
	assert_true(DogRules.keeps_barking(11.9, 24.9, t))
	assert_false(DogRules.keeps_barking(12.1, 5.0, t), "the player is gone")
	assert_false(DogRules.keeps_barking(3.0, 25.0, t), "25 s at most")
	assert_eq(t.bout, Vector2i(2, 4))
	assert_true(t.bout_rest_s.x > 0.5, "rests between bouts")
	assert_almost(DogRules.mouth_s(0, Vector2(0.25, 0.75), 1.6), 0.25)
	assert_almost(DogRules.mouth_s(1, Vector2(0.25, 0.75), 1.6), 0.75)
	assert_almost(DogRules.mouth_s(3, Vector2(0.25, 0.75), 1.6), 2.35)


func test_noise_is_off_until_decided() -> void:
	var t: VillageDogsTuning = _t().duplicate() as VillageDogsTuning
	assert_eq(DogRules.alarm_noise(t), 0.0)
	t.alarm_noise_m = 25.0
	assert_eq(DogRules.alarm_noise(t), 25.0)


func test_gaits_and_clip_rate() -> void:
	var t: VillageDogsTuning = _t()
	assert_eq(DogRules.gait_for(0.9, DogRules.Gait.WALK, t), DogRules.Gait.WALK)
	assert_eq(DogRules.gait_for(2.1, DogRules.Gait.WALK, t), DogRules.Gait.TROT)
	assert_eq(DogRules.gait_for(5.0, DogRules.Gait.TROT, t), DogRules.Gait.RUN)
	assert_eq(DogRules.gait_for(1.35, DogRules.Gait.TROT, t), DogRules.Gait.TROT, "no flicker")
	assert_almost(DogRules.clip_rate(t.trot_clip_mps, t.trot_clip_mps), 1.0)
	assert_almost(DogRules.approach_speed(2.0, 0.0, 0.0, 5.0, 0.3), 0.3, 0.001, "slows into its end")
	assert_almost(DogRules.approach_speed(2.0, 10.0, 0.0, 5.0, 0.3), 2.0)


func test_the_clip_speeds_are_the_models() -> void:
	var t: VillageDogsTuning = _t()
	var data: Dictionary = JsonUtil.get_dict(HearthSmoke.read("res://scenes/props/creatures/en_dog_film.clips.json"), "clips")
	for pair: Array in [["Walk", t.walk_clip_mps], ["Trot", t.trot_clip_mps], ["Run", t.run_clip_mps], ["Sniff_Walk", t.sniff_clip_mps]]:
		var clip: String = pair[0]
		var mps: float = pair[1]
		assert_almost(JsonUtil.to_float(JsonUtil.get_dict(data, clip)["speed_mps"]), mps, 0.002, clip)
