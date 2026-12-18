class_name TestContracts
extends TestCase
## Contract tests (M0-03): sample resources load with the right script, GameState survives JSON.

const FIXTURE_DIR: String = "res://tests/fixtures/contracts/"
const SCRIPT_DIR: String = "res://src/contracts/"


func test_every_sample_tres_loads_with_the_right_script() -> void:
	var dir: DirAccess = DirAccess.open(FIXTURE_DIR)
	assert_not_null(dir, "fixture dir opens")
	if dir == null:
		return
	var count: int = 0
	for file: String in dir.get_files():
		if not file.ends_with(".tres"):
			continue
		var res: Resource = load(FIXTURE_DIR + file)
		assert_not_null(res, "loads: " + file)
		if res == null:
			continue
		var script: Script = res.get_script()
		assert_not_null(script, "has a script: " + file)
		if script == null:
			continue
		assert_eq(script.resource_path, SCRIPT_DIR + file.get_basename() + ".gd", "script of " + file)
		count += 1
	assert_true(count >= 30, "found at least 30 samples, got %d" % count)


func test_sample_fields_survive_loading() -> void:
	var move: MoveDef = load(FIXTURE_DIR + "move_def.tres") as MoveDef
	assert_not_null(move)
	assert_eq(move.id, &"mv_sword_light_1")
	assert_eq(move.grip_rotation.size(), 1)
	assert_eq(move.next_moves[0], &"mv_sword_light_2")
	var mark: MarkDef = load(FIXTURE_DIR + "mark_def.tres") as MarkDef
	assert_eq(mark.stages.size(), 1)
	assert_almost(mark.stages[0].modifiers[&"bite_damage"], 1.5)
	assert_eq(mark.sin_id, Enums.Sin.IRE)
	var wpn: WeaponDef = load(FIXTURE_DIR + "weapon_def.tres") as WeaponDef
	assert_eq(wpn.tier, 2)
	assert_eq(wpn.ammo_item, &"itm_arrow")
	assert_eq(wpn.throw_count, 3)
	assert_almost(wpn.draw_damage_max, 30.0)
	assert_almost(wpn.parry_bonus_s, 0.04)
	var actor: ActorDef = load(FIXTURE_DIR + "actor_def.tres") as ActorDef
	assert_eq(actor.severity, 2)
	assert_eq(actor.weak_tags, Enums.TAG_FIRE)
	assert_eq(actor.weapon_id, &"wpn_arming_sword")
	assert_eq(actor.from_shadow, 3)
	assert_almost(actor.aggression_on_blood, 0.5)
	var dlg: DialogueDef = load(FIXTURE_DIR + "dialogue_def.tres") as DialogueDef
	assert_eq(dlg.nodes[0].choices[0].conditions.size(), 1)
	assert_true(dlg.nodes[0].choices[0].conditions[0] is CondFlag)
	var deed: DeedDef = load(FIXTURE_DIR + "deed_def.tres") as DeedDef
	assert_eq(deed.repeat, Enums.DeedRepeat.ALWAYS)
	var sched: ScheduleDef = load(FIXTURE_DIR + "schedule_def.tres") as ScheduleDef
	assert_eq(sched.entries.size(), 2)


func test_enum_order_is_frozen() -> void:
	assert_eq(Enums.Sin.PRIDE, 3)
	assert_eq(Enums.Bell.MIDNIGHT, 5)
	assert_eq(Enums.RunEnd.ENDING, 3)
	assert_eq(Enums.TAG_FIRE, 16)
	assert_eq(Enums.DoorState.BROKEN, 3)


func test_deed_round_trips() -> void:
	var d: Deed = Deed.new()
	d.id = &"deed_theft"
	d.subject_id = &"npc_smith"
	d.position = Vector3(1.5, 2.0, -3.25)
	d.day = 3
	d.hour = 21.5
	d.witnesses = 2
	d.shadow_points = 5
	d.standing_delta = -0.5
	var back: Deed = Deed.from_dict(_through_json(d.to_dict()))
	assert_eq(back.to_dict(), d.to_dict())
	assert_eq(back.id, &"deed_theft")
	assert_eq(back.position, Vector3(1.5, 2.0, -3.25))


func test_evidence_round_trips() -> void:
	var e: Evidence = _make_evidence(7)
	var back: Evidence = Evidence.from_dict(_through_json(e.to_dict()))
	assert_eq(back.to_dict(), e.to_dict())
	assert_eq(back.kind, Enums.EvidenceKind.PRINT)
	assert_eq(back.id, 7)


func test_game_state_default_round_trips() -> void:
	var gs: GameState = GameState.new()
	assert_eq(gs.version, 1)
	var first: Dictionary = gs.to_dict()
	var second: Dictionary = GameState.from_dict(_through_json(first)).to_dict()
	assert_eq(second, first)


func test_game_state_full_round_trips() -> void:
	var gs: GameState = _make_full_state()
	var first: Dictionary = gs.to_dict()
	var text: String = JSON.stringify(first, "", true, true)
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary, "parses")
	var back: GameState = GameState.from_dict(_through_json(first))
	var second: Dictionary = back.to_dict()
	assert_eq(second, first)
	assert_eq(JSON.stringify(second, "", true, true), text)
	assert_eq(back.player.stamina, 33.333333333333336)
	assert_eq(back.time.weather_until, 0.1 + 0.2)
	assert_eq(back.world.next_evidence_id, 41)
	assert_eq(back.world.doors[&"door_inn"], Enums.DoorState.LOCKED)
	# GameState's own helpers keep full precision
	var via_text: GameState = GameState.from_json(gs.to_json())
	assert_eq(via_text.to_dict(), first)
	assert_eq(via_text.player.stamina, 33.333333333333336)
	assert_eq(via_text.time.weather_until, 0.1 + 0.2)
	# spot checks on types that tend to break
	assert_eq(back.run.standing_hundredths, -75)
	assert_eq(back.run.sins[Enums.Sin.AVARICE], 4)
	assert_eq(back.npcs.size(), 2)
	assert_eq(back.npcs[&"npc_priest"].obsessed_stage, 2)
	assert_eq(back.rng[&"loot"], 9223372036854775807)
	assert_eq(back.rng[&"combat"], -8070450532247928832)
	assert_eq(back.valley.world_seed, 1234567890123456789)
	assert_eq(back.world.evidence.size(), 2)
	assert_eq(back.run.effects[0]["id"], "ire_surge")
	assert_eq(back.player.position, Vector3(12.5, 0.25, -40.0))
	assert_eq(back.time.weather, Enums.Weather.RAIN)


func test_to_dict_is_json_safe() -> void:
	var d: Dictionary = _make_full_state().to_dict()
	assert_true(_is_json_safe(d), "only String, int, float, bool, Array, Dictionary with String keys")


# --- helpers -------------------------------------------------------------

func _through_json(d: Dictionary) -> Dictionary:
	var parsed: Variant = JSON.parse_string(JSON.stringify(d, "", true, true))
	if parsed is Dictionary:
		var out: Dictionary = parsed
		return out
	return {}


func _is_json_safe(v: Variant) -> bool:
	if v is Dictionary:
		var d: Dictionary = v
		for k: Variant in d:
			if typeof(k) != TYPE_STRING:
				return false
			if not _is_json_safe(d[k]):
				return false
		return true
	if v is Array:
		var a: Array = v
		for item: Variant in a:
			if not _is_json_safe(item):
				return false
		return true
	var t: int = typeof(v)
	return t == TYPE_STRING or t == TYPE_INT or t == TYPE_FLOAT or t == TYPE_BOOL


func _make_evidence(evidence_id: int) -> Evidence:
	var e: Evidence = Evidence.new()
	e.id = evidence_id
	e.kind = Enums.EvidenceKind.PRINT
	e.position = Vector3(3.0, 0.0, 4.5)
	e.place_id = &"poi_well"
	e.subject_id = &"npc_smith"
	e.created_at = 3 * 24 + 21.5
	e.points_to_player = 0.75
	e.exterior = true
	e.expires_at = 100.25
	e.found = true
	return e


func _make_full_state() -> GameState:
	var gs: GameState = GameState.new()
	gs.valley.world_seed = 1234567890123456789
	gs.valley.run_number = 3
	gs.valley.deaths = 2
	gs.valley.dead_npcs[&"npc_smith"] = 4
	gs.valley.persistent_deeds.append(&"deed_crypt_opened")
	gs.valley.scars.append(&"scar_burnt_hand")
	gs.valley.hollow = {"name": "Previous", "sins": [6.0, 1.0, 0.0, 2.0]}  # opaque: numbers must be floats to survive JSON unchanged
	gs.valley.ended_by = Enums.RunEnd.DEATH

	gs.run.sins = [2, 0, 4, 1]
	gs.run.last_ceded = [10.5, -1.0, 55.25, 70.0]
	gs.run.marks[&"mrk_ire_claws"] = 1
	gs.run.standing_hundredths = -75
	gs.run.shadow_points = 27
	gs.run.shadow_start = 2
	gs.run.deed_counts["deed_theft:npc_smith"] = 2
	gs.run.deed_last["deed_theft:npc_smith"] = 90.5
	gs.run.cap_totals[&"murder"] = 7
	gs.run.murder_ire_day = 2
	gs.run.truths_found = [&"tru_first", &"tru_second"]
	gs.run.truths_spoken = [&"tru_first"]
	gs.run.formula_halves = [&"half_a"]
	gs.run.flags[&"met_priest"] = 1
	gs.run.village_fear = 0.4
	gs.run.scapegoated = true
	gs.run.temptation_ready_at = 100.5
	gs.run.temptations_today = 2
	gs.run.effects.append({"id": "ire_surge", "ends_at": 77.5})
	gs.run.effects.append({"id": "pride_shield", "ends_at": 80.0})
	gs.run.ending = Enums.Ending.USURPER

	gs.player.position = Vector3(12.5, 0.25, -40.0)
	gs.player.yaw = 1.75
	gs.player.wound_points = 7
	gs.player.bleed_out_left_s = 31.5
	gs.player.infected = true
	gs.player.bandage_charge = 0
	gs.player.bandage_used_tonight = true
	gs.player.stamina = 33.333333333333336
	gs.player.items[&"itm_garlic"] = 3
	gs.player.equipped[&"weapon"] = &"wpn_arming_sword"
	gs.player.coatings[&"wpn_arming_sword"] = 2
	gs.player.pennies = 31
	gs.player.blood = 40.0
	gs.player.rent_paid_until = 6

	gs.time.day = 4
	gs.time.hour = 22.25
	gs.time.weather = Enums.Weather.RAIN
	gs.time.weather_until = 0.1 + 0.2
	gs.time.held_by = &"dream"

	var priest: NpcState = NpcState.new()
	priest.disposition = -0.5
	priest.obsessed_stage = 2
	priest.suspicion = 45.0
	priest.knows = [&"fact_bloody_hands"]
	priest.inventory[&"itm_chrism"] = 1
	gs.npcs[&"npc_priest"] = priest
	var smith: NpcState = NpcState.new()
	smith.alive = false
	smith.died_day = 4
	smith.disposition = 0.25
	gs.npcs[&"npc_smith"] = smith

	gs.miclet.present = false
	gs.miclet.woken = true
	gs.miclet.truce_until = 120.0
	gs.miclet.murder_due = 130.5
	gs.miclet.driven_off_until = 140.0
	gs.miclet.garlic_left = 3

	gs.church.letter_written = true
	gs.church.letter_stolen = true
	gs.church.arrival_day = 6
	gs.church.pairs_alive = 3

	gs.world.doors[&"door_inn"] = Enums.DoorState.LOCKED
	gs.world.containers[&"chest_smith"] = {"itm_garlic": 2}
	gs.world.evidence.append(_make_evidence(1))
	gs.world.evidence.append(_make_evidence(2))
	gs.world.dropped_lights.append({"item_id": "itm_lantern", "position": [1.0, 2.0, 3.0], "lit": true})
	gs.world.stuck_projectiles.append({"item_id": "itm_bolt", "position": [4.0, 1.0, 2.0], "direction": [0.0, 0.0, 1.0]})
	gs.world.seal_chains_left = 2
	gs.world.next_evidence_id = 41

	gs.dialogue.npc_id = &"npc_priest"
	gs.dialogue.node_id = &"start"

	gs.rng[&"loot"] = 9223372036854775807
	gs.rng[&"combat"] = -8070450532247928832
	gs.rng[&"weather"] = 12345
	return gs
