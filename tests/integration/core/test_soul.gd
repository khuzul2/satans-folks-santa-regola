extends TestCase
## M3-03: Soul on Game.state. One test per row of GD 4 (Cede, Brink, temptation), GD 5 (marks), GD 6 (Standing
## deeds) and GD 10 (Shadow points). Effects in play are M3-24; here the numbers arrive at Soul.modifier.

const FIXTURES: String = "res://tests/fixtures/soul"

var _ceded: Array[String] = []
var _brink: Array[int] = []
var _marks: Array[String] = []
var _shadow: Array[Vector2i] = []
var _started: Array[String] = []
var _ended: Array[String] = []
var _temp_started: Array[float] = []
var _temp_ended: Array[bool] = []
var _deeds: Array[String] = []


var _was_children: bool = false


func before_each() -> void:
	_was_children = Settings.children_can_be_harmed
	Game.new_game(777)
	Clock.hold(&"test", false)
	Clock.set_dialogue(false)
	Clock.set_hour(10.0)
	if not Content.has_def(&"npc_fix_baker"):       # own ids: the real people of content/actors never stand in for them
		Content.load_dir(FIXTURES, false)
	_ceded.clear()
	_brink.clear()
	_marks.clear()
	_shadow.clear()
	_started.clear()
	_ended.clear()
	_temp_started.clear()
	_temp_ended.clear()
	_deeds.clear()
	Bus.sin_ceded.connect(_on_ceded)
	Bus.brink_reached.connect(_on_brink)
	Bus.mark_gained.connect(_on_mark)
	Bus.shadow_changed.connect(_on_shadow)
	Bus.temptation_started.connect(_on_temp_started)
	Bus.temptation_ended.connect(_on_temp_ended)
	Bus.deed_committed.connect(_on_deed)
	Soul.effect_started.connect(_on_effect_started)
	Soul.effect_ended.connect(_on_effect_ended)


func after_each() -> void:
	Settings.children_can_be_harmed = _was_children
	Bus.sin_ceded.disconnect(_on_ceded)
	Bus.brink_reached.disconnect(_on_brink)
	Bus.mark_gained.disconnect(_on_mark)
	Bus.shadow_changed.disconnect(_on_shadow)
	Bus.temptation_started.disconnect(_on_temp_started)
	Bus.temptation_ended.disconnect(_on_temp_ended)
	Bus.deed_committed.disconnect(_on_deed)
	Soul.effect_started.disconnect(_on_effect_started)
	Soul.effect_ended.disconnect(_on_effect_ended)
	Clock.hold(&"last_night", false)


func _on_ceded(sin_id: Enums.Sin, value: int, forced: bool) -> void:
	_ceded.append("%d:%d:%s" % [int(sin_id), value, forced])


func _on_brink(sin_id: Enums.Sin) -> void:
	_brink.append(int(sin_id))


func _on_mark(mark_id: StringName, stage: int) -> void:
	_marks.append("%s:%d" % [mark_id, stage])


func _on_shadow(old_level: int, new_level: int) -> void:
	_shadow.append(Vector2i(old_level, new_level))


func _on_temp_started(_sin_id: Enums.Sin, band: float) -> void:
	_temp_started.append(band)


func _on_temp_ended(_sin_id: Enums.Sin, passed: bool) -> void:
	_temp_ended.append(passed)


func _on_deed(deed: Deed) -> void:
	_deeds.append(String(deed.id))


func _on_effect_started(id: StringName) -> void:
	_started.append(String(id))


func _on_effect_ended(id: StringName) -> void:
	_ended.append(String(id))


func _ctx(situation: Enums.CedeSituation, target: StringName = &"") -> CedeContext:
	var c: CedeContext = CedeContext.new()
	c.situation = situation
	c.target_id = target
	return c


func _wait(seconds: float) -> void:
	Clock.advance(seconds)
	Soul.update_effects()


# --- GD 4: Ire ---

func test_gd4_ire_surge_12s_x2_damage_no_stagger() -> void:
	var r: CedeResult = Soul.cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT))
	assert_true(r.ok)
	assert_eq(r.effect_id, &"ire_surge")
	assert_almost(r.duration_s, 12.0)
	assert_eq(r.new_value, 1)
	assert_true(Soul.is_in_ire())
	assert_almost(Soul.modifier(&"melee_damage"), 2.0)
	assert_almost(Soul.modifier(&"stagger_taken"), 0.0)
	assert_almost(Soul.effect_time_left(&"ire_surge"), 12.0, 0.01)
	_wait(11.0)
	assert_true(Soul.is_in_ire(), "still at 11 s")
	_wait(1.5)
	assert_false(Soul.is_in_ire(), "over after 12 s")
	assert_almost(Soul.modifier(&"melee_damage"), 1.0)
	assert_true(_started.has("ire_surge"))
	assert_true(_ended.has("ire_surge"))


func test_gd4_ire_aftermath_stamina_zero_4s_then_half_for_20s() -> void:
	Soul.cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT))
	_wait(13.0)                       # 1 s into the exhaustion
	assert_almost(Soul.modifier(&"stamina_regen"), 0.0)
	_wait(4.0)                        # 5 s after the surge
	assert_almost(Soul.modifier(&"stamina_regen"), 0.5)
	_wait(18.0)                       # 23 s after the surge end (half rate lasts to 24 s)
	assert_almost(Soul.modifier(&"stamina_regen"), 0.5)
	_wait(3.0)
	assert_almost(Soul.modifier(&"stamina_regen"), 1.0)


func test_gd4_ire_blood_trail_60s_after_the_surge() -> void:
	Soul.cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT))
	_wait(12.5)
	assert_true(Soul.is_effect_active(&"ire_trail"))
	_wait(58.0)                       # 70.5 s, trail ends at 72 s
	assert_true(Soul.is_effect_active(&"ire_trail"))
	_wait(2.0)
	assert_false(Soul.is_effect_active(&"ire_trail"))


func test_gd4_ire_only_in_combat_and_not_twice_at_once() -> void:
	assert_eq(Soul.can_cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.EXPLORE)), Enums.CedeRefusal.NO_USE)
	assert_eq(Soul.can_cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT)), Enums.CedeRefusal.NONE)
	Soul.cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT))
	assert_eq(Soul.can_cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT)), Enums.CedeRefusal.ON_COOLDOWN)
	var r: CedeResult = Soul.cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT))
	assert_false(r.ok)
	assert_eq(r.refusal, Enums.CedeRefusal.ON_COOLDOWN)
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 1, "a refused Cede costs nothing")
	_wait(40.0)
	assert_eq(Soul.can_cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT)), Enums.CedeRefusal.NONE)


func test_gd4_warded_and_dream() -> void:
	var c: CedeContext = _ctx(Enums.CedeSituation.COMBAT)
	c.ward_blocked = true
	assert_eq(Soul.can_cede(Enums.Sin.IRE, c), Enums.CedeRefusal.WARDED)
	var d: CedeResult = Soul.cede(Enums.Sin.PRIDE, _ctx(Enums.CedeSituation.DREAM))
	assert_true(d.ok)
	assert_eq(Soul.sin_value(Enums.Sin.PRIDE), 0, "the dream Cede is free and does not count")
	assert_true(_ceded.is_empty())


# --- GD 4: counters, Brink, Surrender ---

func test_gd4_each_cede_adds_one_and_signals() -> void:
	for i: int in range(3):
		Soul.cede(Enums.Sin.AVARICE, _ctx(Enums.CedeSituation.EXPLORE))
		_wait(30.0)
	assert_eq(Soul.sin_value(Enums.Sin.AVARICE), 3)
	assert_eq(Soul.total_sin(), 3)
	assert_eq(_ceded, ["2:1:false", "2:2:false", "2:3:false"] as Array[String])
	assert_true(Game.state.run.last_ceded[Enums.Sin.AVARICE] > 0.0, "time of the last Cede is kept")


func test_gd4_brink_at_6_and_surrender_on_the_next_cede() -> void:
	Soul.debug_set_sin(Enums.Sin.AVARICE, 5)
	var r5: CedeResult = Soul.cede(Enums.Sin.AVARICE, _ctx(Enums.CedeSituation.EXPLORE))
	assert_true(r5.ok)
	assert_true(r5.at_brink)
	assert_false(r5.surrendered)
	assert_eq(r5.new_value, 6)
	assert_eq(_brink, [int(Enums.Sin.AVARICE)] as Array[int])
	_wait(30.0)
	assert_eq(Soul.can_cede(Enums.Sin.AVARICE, _ctx(Enums.CedeSituation.EXPLORE)), Enums.CedeRefusal.NONE, "the prompt stays, red")
	var r6: CedeResult = Soul.cede(Enums.Sin.AVARICE, _ctx(Enums.CedeSituation.EXPLORE))
	assert_true(r6.surrendered)
	assert_eq(Soul.sin_value(Enums.Sin.AVARICE), 6, "the counter never passes 6")
	assert_eq(Game.state.valley.ended_by, int(Enums.RunEnd.SURRENDER))


func test_gd4_brink_not_announced_twice() -> void:
	Soul.debug_set_sin(Enums.Sin.PRIDE, 5)
	Soul.cede(Enums.Sin.PRIDE, _ctx(Enums.CedeSituation.DIALOGUE))
	assert_eq(_brink.size(), 1)


# --- GD 4: Lust, Avarice, Pride ---

func test_gd4_lust_adult_flagged_forces_one_confession_and_obsesses() -> void:
	assert_eq(Soul.can_cede(Enums.Sin.LUST, _ctx(Enums.CedeSituation.DIALOGUE, &"npc_fix_stranger")), Enums.CedeRefusal.TARGET_FORBIDDEN)
	assert_eq(Soul.can_cede(Enums.Sin.LUST, _ctx(Enums.CedeSituation.DIALOGUE, &"amb_fix_girl")), Enums.CedeRefusal.TARGET_FORBIDDEN, "never a child")
	assert_eq(Soul.can_cede(Enums.Sin.LUST, _ctx(Enums.CedeSituation.DIALOGUE)), Enums.CedeRefusal.NO_USE)
	assert_eq(Soul.can_cede(Enums.Sin.LUST, _ctx(Enums.CedeSituation.COMBAT, &"npc_fix_baker")), Enums.CedeRefusal.NO_USE)
	var r: CedeResult = Soul.cede(Enums.Sin.LUST, _ctx(Enums.CedeSituation.DIALOGUE, &"npc_fix_baker"))
	assert_true(r.ok)
	assert_eq(r.effect_id, &"lust_force")
	assert_true(Soul.is_effect_active(&"lust_force"))
	assert_eq(Game.npc(&"npc_fix_baker").obsessed_stage, 1)
	assert_true(Soul.consume_effect(&"lust_force"), "the confession is used")
	assert_false(Soul.is_effect_active(&"lust_force"))
	assert_false(Soul.consume_effect(&"lust_force"))


func test_gd4_obsessed_gossip_follow_door_then_stays() -> void:
	Soul.cede(Enums.Sin.LUST, _ctx(Enums.CedeSituation.DIALOGUE, &"npc_fix_baker"))
	assert_eq(Soul.obsession_event(&"npc_fix_baker"), 1)
	assert_eq(Game.state.run.standing_hundredths, -25, "the first gossip costs Standing 0.25")
	assert_eq(Soul.obsession_event(&"npc_fix_baker"), 2, "follows by day")
	assert_eq(Soul.obsession_event(&"npc_fix_baker"), 3, "comes to the door")
	assert_eq(Game.npc(&"npc_fix_baker").obsessed_stage, 3)
	assert_eq(Soul.obsession_event(&"npc_fix_stranger"), 0, "not Obsessed")
	assert_eq(Game.state.run.standing_hundredths, -25, "gossip is booked once")


func test_gd4_avarice_20s_locks_open_half_price() -> void:
	var r: CedeResult = Soul.cede(Enums.Sin.AVARICE, _ctx(Enums.CedeSituation.DIALOGUE))
	assert_eq(r.effect_id, &"avarice_surge")
	assert_almost(r.duration_s, 20.0)
	assert_almost(Soul.modifier(&"lockpick_time"), 0.0)
	assert_almost(Soul.modifier(&"price"), 0.5)
	_wait(19.0)
	assert_almost(Soul.modifier(&"price"), 0.5)
	_wait(2.0)
	assert_almost(Soul.modifier(&"price"), 1.0)
	assert_almost(Soul.modifier(&"lockpick_time"), 1.0)


func test_gd4_avarice_victim_discovers_it_at_the_next_prime_sext_or_vespers() -> void:
	Soul.cede(Enums.Sin.AVARICE, _ctx(Enums.CedeSituation.EXPLORE, &"npc_fix_baker"))
	Bus.bell_rang.emit(Enums.Bell.MASS)
	assert_eq(Game.state.run.standing_hundredths, 0, "Mass is not a discovery bell")
	Bus.bell_rang.emit(Enums.Bell.SEXT)
	assert_eq(Game.state.run.standing_hundredths, -50, "Standing -0.5")
	assert_true(_deeds.has("deed_theft"))
	Bus.bell_rang.emit(Enums.Bell.VESPERS)
	assert_eq(Game.state.run.standing_hundredths, -50, "discovered once")


func test_gd4_pride_dialogue_one_intimidation_and_the_church_notices_120s() -> void:
	var r: CedeResult = Soul.cede(Enums.Sin.PRIDE, _ctx(Enums.CedeSituation.DIALOGUE, &"npc_fix_baker"))
	assert_eq(r.effect_id, &"pride_intimidation")
	assert_true(Soul.is_effect_active(&"pride_intimidation"))
	assert_almost(Soul.modifier(&"detection"), 2.0)
	_wait(100.0)
	assert_almost(Soul.modifier(&"detection"), 2.0, 0.0001, "still noticed at 100 s")
	assert_true(Soul.is_effect_active(&"pride_intimidation"), "until it is used")
	_wait(21.0)
	assert_almost(Soul.modifier(&"detection"), 1.0)
	Bus.bell_rang.emit(Enums.Bell.PRIME)
	assert_eq(Game.state.run.standing_hundredths, -25, "whoever you humbled complains at the next bell")


func test_gd4_pride_combat_15s_immune_to_stagger() -> void:
	var r: CedeResult = Soul.cede(Enums.Sin.PRIDE, _ctx(Enums.CedeSituation.COMBAT))
	assert_eq(r.effect_id, &"pride_combat")
	assert_almost(r.duration_s, 15.0)
	assert_almost(Soul.modifier(&"stagger_taken"), 0.0)
	_wait(16.0)
	assert_almost(Soul.modifier(&"stagger_taken"), 1.0)
	assert_almost(Soul.modifier(&"detection"), 2.0, 0.0001, "the notice goes on to 120 s")


# --- GD 4 and 5: rising sin gives marks ---

func test_gd4_gd5_sin_3_gives_mark_stage_1_and_sin_5_stage_2() -> void:
	Soul.debug_set_sin(Enums.Sin.IRE, 2)
	Soul.cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT))
	assert_eq(Soul.mark_stage(&"mrk_black_veins"), 1, "level 3: the trait appears, stage 1")
	assert_eq(_marks, ["mrk_black_veins:1"] as Array[String])
	Soul.debug_set_sin(Enums.Sin.IRE, 4)
	_wait(40.0)
	Soul.cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT))
	assert_eq(Soul.mark_stage(&"mrk_black_veins"), 2, "level 5: stage 2")
	assert_eq(_marks, ["mrk_black_veins:1", "mrk_black_veins:2"] as Array[String])


func test_gd5_black_veins_modifiers_reach_soul() -> void:
	Soul.grant_mark(&"mrk_black_veins")
	assert_almost(Soul.modifier(&"bleed_rate"), 0.75)
	assert_almost(Soul.modifier(&"melee_damage"), 1.0)
	Game.state.run.marks[&"mrk_black_veins"] = 2
	assert_almost(Soul.modifier(&"melee_damage"), 1.1)
	assert_almost(Soul.modifier(&"bandage_time"), 1.3)


func test_gd5_black_veins_and_ire_multiply() -> void:
	Game.state.run.marks[&"mrk_black_veins"] = 2
	Soul.cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT))
	assert_almost(Soul.modifier(&"melee_damage"), 2.2)


func test_gd5_cloven_hooves_sprint_and_stone() -> void:
	Soul.grant_mark(&"mrk_cloven_hooves")
	assert_almost(Soul.modifier(&"sprint_speed"), 1.08)
	assert_almost(Soul.modifier(&"footstep_noise"), 1.0)
	assert_almost(Soul.modifier_on(&"footstep_noise", Enums.Surface.STONE), 1.5)
	assert_almost(Soul.modifier_on(&"footstep_noise", Enums.Surface.MUD), 1.0)


func test_gd5_sootfinger_and_goat_eyes() -> void:
	Soul.grant_mark(&"mrk_sootfinger")
	assert_almost(Soul.modifier(&"lockpick_time"), 0.7)
	Soul.grant_mark(&"mrk_goat_eyes")
	assert_almost(Soul.mark_effect(&"night_sight"), 1.0)
	Game.state.run.marks[&"mrk_goat_eyes"] = 2
	assert_almost(Soul.mark_effect(&"night_sight"), 1.5)
	assert_almost(Soul.mark_effect(&"nothing_like_this"), 1.0)


func test_gd5_grant_mark_never_lowers() -> void:
	Game.state.run.marks[&"mrk_goat_eyes"] = 2
	Soul.grant_mark(&"mrk_goat_eyes")
	assert_eq(Soul.mark_stage(&"mrk_goat_eyes"), 2)


func test_gd5_random_mark_lacking_then_deepening_then_nothing() -> void:
	for i: int in range(4):
		Soul.grant_random_mark()
	assert_eq(Soul.marks().size(), 4, "four distinct marks, each at stage 1")
	for id: StringName in Soul.marks():
		assert_eq(Soul.marks()[id], 1)
	for i: int in range(4):
		Soul.grant_random_mark()
	for id: StringName in Soul.marks():
		assert_eq(Soul.marks()[id], 2)
	var n: int = _marks.size()
	Soul.grant_random_mark()
	assert_eq(_marks.size(), n, "all four at stage 2: nothing happens")


# --- GD 4 and 10: murder ---

func test_gd4_gd10_unseen_murder_2_points_ire_plus_1_once_per_cycle() -> void:
	Game.kill_npc(&"npc_fix_widow", &"player", 0)
	assert_eq(Game.state.run.shadow_points, 2)
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 1)
	Game.kill_npc(&"npc_fix_stranger", &"player", 0)
	assert_eq(Game.state.run.shadow_points, 4)
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 1, "at most once per cycle")
	Game.state.time.day += 1
	Game.kill_npc(&"npc_fix_baker", &"player", 0)
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 2, "the next cycle stains again")


func test_gd10_seen_murder_5_points_and_standing_minus_1() -> void:
	Game.kill_npc(&"npc_fix_widow", &"player", 3)
	assert_eq(Game.state.run.shadow_points, 5)
	assert_eq(Game.state.run.standing_hundredths, -100)
	assert_eq(Soul.status(), -1)


func test_gd10_key_cast_murder_8_points() -> void:
	var cast: Array[StringName] = Soul.soul_tuning.key_cast.duplicate()
	Soul.soul_tuning.key_cast.append(&"npc_fix_priest")          # the key cast is a list of ids: the fixture joins it for this test
	Game.kill_npc(&"npc_fix_priest", &"player", 0)
	Soul.soul_tuning.key_cast = cast
	assert_eq(Game.state.run.shadow_points, 8)
	assert_true(_deeds.has("deed_murder_key"))
	assert_false(_deeds.has("deed_murder"), "booked once, as the most specific deed")


func test_gd10_the_real_people_of_the_village_book_their_murder() -> void:
	assert_true(Content.has_def(&"amb_01") and Content.has_def(&"npc_baker"), "content/actors")
	Game.kill_npc(&"amb_01", &"player", 0)
	assert_eq(_deeds, ["deed_murder"] as Array[String])
	_deeds.clear()
	for res: Resource in Content.all_of(ActorDef):
		var id: StringName = (res as ActorDef).id
		if not String(id).begins_with("npc_") or String(id).begins_with("npc_fix_"):
			continue
		_deeds.clear()
		Game.kill_npc(id, &"player", 0)
		assert_eq(_deeds, ["deed_murder_key"] as Array[String], String(id))


func test_gd4_gd10_child_murder_12_points_ire_plus_2_standing_to_minus_2() -> void:
	Settings.children_can_be_harmed = true
	Game.kill_npc(&"amb_fix_girl", &"player", 1)
	assert_eq(Game.state.run.shadow_points, 12)
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 2)
	assert_eq(Soul.status(), -2)
	assert_eq(Game.state.run.standing_hundredths, -200, "clamped at -2.0")


func test_gd4_a_deed_brings_ire_to_6_never_past() -> void:
	Settings.children_can_be_harmed = true
	Soul.debug_set_sin(Enums.Sin.IRE, 5)
	Game.kill_npc(&"amb_fix_girl", &"player", 0)
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 6)
	assert_eq(_brink, [int(Enums.Sin.IRE)] as Array[int])
	assert_eq(Game.state.valley.ended_by, -1, "only ceding makes you Surrender")


func test_gd10_beasts_soldiers_and_others_kills_are_not_murder() -> void:
	Game.kill_npc(&"en_wolf#3", &"player", 5)
	Game.kill_npc(&"en_soldier", &"player", 5)
	Game.kill_npc(&"npc_fix_baker", &"npc_fix_stranger", 5)
	assert_eq(Game.state.run.shadow_points, 0)
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 0)


# --- GD 10: Shadow ---

func test_gd10_shadow_thresholds_10_25_45_63() -> void:
	var at: Array[int] = [0, 10, 25, 45, 63]
	for lv: int in range(5):
		Game.state.run.shadow_points = at[lv]
		assert_eq(Soul.shadow(), lv + 1, "%d points" % at[lv])
		if lv > 0:
			Game.state.run.shadow_points = at[lv] - 1
			assert_eq(Soul.shadow(), lv, "%d points" % (at[lv] - 1))
	Game.state.run.shadow_points = 999
	assert_eq(Soul.shadow(), 5, "points never reach Shadow 6")


func test_gd10_shadow_signals_each_step_and_six_truths_with_the_crypt_make_5() -> void:
	for i: int in range(1, 7):
		Soul.speak_truth(StringName("tru_%d" % i), &"npc_elder")
	assert_eq(Game.state.run.shadow_points, 48)
	assert_eq(Soul.shadow(), 4, "48 points: Shadow 4")
	assert_eq(_shadow, [Vector2i(1, 2), Vector2i(2, 3), Vector2i(3, 4)] as Array[Vector2i])
	Soul.commit_deed(&"deed_crypt_opened", Vector3.ZERO, 0)
	assert_eq(Game.state.run.shadow_points, 63)
	assert_eq(Soul.shadow(), 5, "six Truths and the crypt: 63 is Shadow 5")
	assert_eq(_shadow.back(), Vector2i(4, 5))
	assert_eq(Game.state.valley.persistent_deeds, [&"deed_crypt_opened"] as Array[StringName])


func test_gd10_shadow_never_falls_below_its_start() -> void:
	Game.state.run.shadow_start = 3
	assert_eq(Soul.shadow(), 3)
	Soul.commit_deed(&"deed_truth", Vector3.ZERO, 0, &"tru_a")
	assert_eq(Soul.shadow(), 3)


func test_gd10_speak_a_truth_8_points_once() -> void:
	Soul.speak_truth(&"tru_a", &"npc_x")
	Soul.speak_truth(&"tru_a", &"npc_x")
	assert_eq(Game.state.run.shadow_points, 8)
	Soul.find_truth(&"tru_a")
	assert_eq(Game.state.run.shadow_points, 8, "finding is not speaking")


func test_gd10_deed_caps_reach_the_state() -> void:
	for i: int in range(20):
		Soul.commit_deed(&"deed_murder_key", Vector3.ZERO, 0, StringName("k%d" % i))
	assert_eq(Game.state.run.shadow_points, 160, "key cast has no cap, 8 each")
	Game.new_game(5)
	for i: int in range(20):
		Soul.commit_deed(&"deed_murder", Vector3.ZERO, 5, StringName("v%d" % i))
	assert_eq(Game.state.run.cap_totals[&"murder"], 30, "murders share a cap of 30")
	assert_eq(Game.state.run.shadow_points, 30)


func test_gd10_unknown_deed_is_an_error() -> void:
	var errs: int = Log.error_count
	Soul.commit_deed(&"deed_nothing_like_it", Vector3.ZERO, 1)
	assert_eq(Log.error_count, errs + 1)
	assert_eq(Game.state.run.shadow_points, 0)


func test_gd10_ending_only_at_shadow_5_then_shadow_6() -> void:
	assert_false(Soul.begin_ending(Enums.Ending.PRINCE))
	Soul.debug_set_shadow(5)
	var begun: Array[int] = []
	var catcher: Callable = func(e: Enums.Ending) -> void: begun.append(int(e))
	Bus.ending_begun.connect(catcher)
	assert_true(Soul.begin_ending(Enums.Ending.USURPER))
	Bus.ending_begun.disconnect(catcher)
	assert_eq(Soul.shadow(), 6)
	assert_eq(begun, [int(Enums.Ending.USURPER)] as Array[int])
	assert_true(Clock.is_held(), "no dawn until it is resolved")
	assert_false(Soul.begin_ending(Enums.Ending.PURGE), "one ending only")


func test_gd13_renunciation_disables_cede_and_costs_speed_per_mark() -> void:
	Soul.debug_set_shadow(5)
	Soul.grant_mark(&"mrk_goat_eyes")
	Soul.grant_mark(&"mrk_sootfinger")
	assert_true(Soul.begin_ending(Enums.Ending.RENUNCIATION))
	assert_eq(Soul.can_cede(Enums.Sin.AVARICE, _ctx(Enums.CedeSituation.EXPLORE)), Enums.CedeRefusal.RENOUNCED)
	assert_almost(Soul.modifier(&"sprint_speed"), 0.9, 0.0001, "two marks, 5% each")


# --- GD 6: Standing and Status ---

func test_gd6_status_rounds_halves_toward_zero() -> void:
	Soul.commit_deed(&"deed_theft", Vector3.ZERO, 1, &"owner_a")
	assert_eq(Game.state.run.standing_hundredths, -50)
	assert_eq(Soul.status(), 0, "-0.5 rounds to 0")
	Soul.commit_deed(&"deed_theft", Vector3.ZERO, 1, &"owner_b")
	assert_eq(Soul.status(), -1)


func test_gd6_deed_limits_once_per_owner_and_day() -> void:
	Soul.commit_deed(&"deed_theft", Vector3.ZERO, 1, &"owner_a")
	Soul.commit_deed(&"deed_theft", Vector3.ZERO, 1, &"owner_a")
	assert_eq(Game.state.run.standing_hundredths, -50)
	Game.state.time.day += 1
	Soul.commit_deed(&"deed_theft", Vector3.ZERO, 1, &"owner_a")
	assert_eq(Game.state.run.standing_hundredths, -100)


func test_gd6_unseen_deed_changes_no_standing() -> void:
	Soul.commit_deed(&"deed_theft", Vector3.ZERO, 0, &"owner_a")
	assert_eq(Game.state.run.standing_hundredths, 0)


func test_gd6_status_prices_and_avarice_on_top() -> void:
	Game.state.run.standing_hundredths = 100
	assert_almost(Soul.modifier(&"price"), 0.9)
	Game.state.run.standing_hundredths = 200
	assert_almost(Soul.modifier(&"price"), 0.75)
	Game.state.run.standing_hundredths = -100
	assert_almost(Soul.modifier(&"price"), 1.25)
	Soul.cede(Enums.Sin.AVARICE, _ctx(Enums.CedeSituation.DIALOGUE))
	assert_almost(Soul.modifier(&"price"), 0.625, 0.0001, "Avarice half price on top of Status")


func test_every_stat_is_one_with_a_clean_run() -> void:
	for stat: StringName in Soul.STATS:
		assert_almost(Soul.modifier(stat), 1.0, 0.0001, String(stat))


# --- GD 4: temptation ---

func _begin(sin_id: Enums.Sin = Enums.Sin.IRE) -> bool:
	return Soul.begin_temptation(sin_id, _ctx(Enums.CedeSituation.EXPLORE))


func test_gd4_temptation_needs_shadow_3_and_sin_2() -> void:
	Soul.debug_set_sin(Enums.Sin.IRE, 2)
	Soul.debug_set_shadow(2)
	assert_false(_begin(), "Shadow 2")
	Soul.debug_set_shadow(3)
	Soul.debug_set_sin(Enums.Sin.IRE, 1)
	assert_false(_begin(), "sin 1")
	Soul.debug_set_sin(Enums.Sin.IRE, 2)
	assert_true(_begin())


func test_gd4_temptation_none_at_shadow_6() -> void:
	Soul.debug_set_sin(Enums.Sin.IRE, 2)
	Soul.debug_set_shadow(5)
	Soul.begin_ending(Enums.Ending.PRINCE)
	assert_false(_begin())


func test_gd4_temptation_band_width_from_formula() -> void:
	Soul.debug_set_sin(Enums.Sin.IRE, 2)
	Soul.debug_set_shadow(3)
	_begin()
	assert_almost(_temp_started[0], 0.60, 0.0001, "60% at best")
	Soul.resolve_temptation(true)
	_wait(241.0)
	Soul.debug_set_sin(Enums.Sin.IRE, 6)
	Soul.debug_set_shadow(5)
	_begin()
	assert_almost(_temp_started[1], 0.18, 0.0001, "18% at worst")


func test_gd4_temptation_fails_after_0_6_s_outside_and_cedes_forced() -> void:
	Soul.debug_set_sin(Enums.Sin.IRE, 2)
	Soul.debug_set_shadow(3)
	_begin()
	assert_true(Soul.temptation_active())
	assert_true(Soul.temptation_tick(0.5, false))
	assert_true(Soul.temptation_tick(0.5, true))
	assert_false(Soul.temptation_tick(0.125, false), "0.625 s outside in total")
	assert_eq(_temp_ended, [false] as Array[bool])
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 3, "an involuntary Cede with its +1")
	assert_eq(_ceded.back(), "0:3:true")
	assert_true(Soul.is_in_ire(), "with its full effect")
	assert_false(Soul.temptation_active())


func test_gd4_temptation_passes_after_3_s() -> void:
	Soul.debug_set_sin(Enums.Sin.IRE, 2)
	Soul.debug_set_shadow(3)
	_begin()
	for i: int in range(23):
		assert_true(Soul.temptation_tick(0.125, true))
	assert_false(Soul.temptation_tick(0.125, true))
	assert_eq(_temp_ended, [true] as Array[bool])
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 2, "no Cede on a pass")


func test_gd4_temptation_one_per_240_s_and_three_per_cycle() -> void:
	Soul.debug_set_sin(Enums.Sin.IRE, 2)
	Soul.debug_set_shadow(3)
	assert_true(_begin())
	Soul.resolve_temptation(true)
	assert_false(_begin(), "within 240 s")
	_wait(239.0)
	assert_false(_begin())
	_wait(2.0)
	assert_true(_begin())
	Soul.resolve_temptation(true)
	_wait(241.0)
	assert_true(_begin())
	Soul.resolve_temptation(true)
	assert_eq(Soul.temptations_today(), 3)
	_wait(241.0)
	assert_false(_begin(), "three per cycle")
	Game.state.time.day += 1
	assert_eq(Soul.temptations_today(), 0, "a new cycle")
	assert_true(_begin())


func test_gd4_temptation_waits_for_dialogue_bandaging_or_ritual() -> void:
	Soul.debug_set_sin(Enums.Sin.IRE, 2)
	Soul.debug_set_shadow(3)
	assert_false(Soul.begin_temptation(Enums.Sin.IRE, _ctx(Enums.CedeSituation.DIALOGUE)))
	assert_false(Soul.temptation_active())
	Bus.dialogue_ended.emit(&"npc_fix_baker")
	assert_true(Soul.temptation_active(), "it began when the dialogue ended")
	Soul.resolve_temptation(true)
	_wait(241.0)
	Soul.set_check_blocked(&"bandaging", true)
	assert_false(_begin())
	Soul.set_check_blocked(&"bandaging", false)
	assert_true(Soul.temptation_active())


func test_gd4_temptation_failure_at_the_brink_is_surrender() -> void:
	Soul.debug_set_sin(Enums.Sin.PRIDE, 6)
	Soul.debug_set_shadow(4)
	assert_true(Soul.begin_temptation(Enums.Sin.PRIDE, _ctx(Enums.CedeSituation.COMBAT)))
	Soul.temptation_tick(0.7, false)
	assert_eq(Game.state.valley.ended_by, int(Enums.RunEnd.SURRENDER))


func test_gd4_a_major_wound_provokes_ire() -> void:
	Soul.debug_set_sin(Enums.Sin.IRE, 2)
	Soul.debug_set_shadow(3)
	Game.set_wounds(3, 0.0)
	assert_false(Soul.temptation_active(), "minor")
	Game.set_wounds(5, 0.0)
	assert_true(Soul.temptation_active(), "Major")


func test_gd4_cede_offer_signals() -> void:
	var offered: Array[bool] = []
	var withdrawn: Array[int] = []
	var a: Callable = func(_s: Enums.Sin, brink: bool) -> void: offered.append(brink)
	var b: Callable = func() -> void: withdrawn.append(1)
	Bus.cede_offered.connect(a)
	Bus.cede_withdrawn.connect(b)
	assert_true(Soul.offer_cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT)))
	assert_true(Soul.offer_cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT)))
	assert_false(Soul.offer_cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.EXPLORE)))
	Bus.cede_offered.disconnect(a)
	Bus.cede_withdrawn.disconnect(b)
	assert_eq(offered, [false] as Array[bool], "once per appearance")
	assert_eq(withdrawn.size(), 1)


# --- saving ---

func test_state_lives_in_game_state_and_survives_a_save() -> void:
	Soul.cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT))
	Soul.commit_deed(&"deed_book_taken", Vector3.ZERO, 0)
	Soul.grant_mark(&"mrk_goat_eyes")
	var json: String = Game.state.to_json()
	Game.state = GameState.from_json(json)
	assert_true(Soul.is_in_ire(), "the surge is in the saved run")
	assert_almost(Soul.modifier(&"melee_damage"), 2.0)
	assert_eq(Soul.shadow(), 1)
	assert_eq(Game.state.run.shadow_points, 8)
	assert_eq(Soul.mark_stage(&"mrk_goat_eyes"), 1)
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 1)


func test_ire_window_survives_a_save_with_a_held_offset() -> void:
	# Root cause of the full-run flake: a leaked fractional held offset made a saved window start one ulp after "now".
	var bad: int = 0
	for i: int in range(200):
		Game.new_game(777)
		Clock.set_hour(10.0)
		Game.state.run.effect_held_s = 100.0 + float(i) * 7.318273645 + float(i * i) * 0.000123457
		Soul.cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT))
		Game.state = GameState.from_json(Game.state.to_json())
		if not Soul.is_in_ire():
			bad += 1
	assert_eq(bad, 0, "every saved surge is still on")


func test_held_offset_is_saved_and_reset_by_a_new_game() -> void:
	Game.state.run.effect_held_s = 40.0
	Soul.cede(Enums.Sin.IRE, _ctx(Enums.CedeSituation.COMBAT))
	var left: float = Soul.effect_time_left(&"ire_surge")
	Game.state = GameState.from_json(Game.state.to_json())
	assert_almost(Game.state.run.effect_held_s, 40.0)
	assert_almost(Soul.effect_time_left(&"ire_surge"), left, 0.001)   # the same 12 s window after a load in a fresh process
	Game.new_game(777)
	assert_almost(Game.state.run.effect_held_s, 0.0)
	assert_false(Soul.is_in_ire())
