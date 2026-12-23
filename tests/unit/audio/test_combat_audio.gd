extends TestCase
## M2-14: the combat sound set (cues, variation, occlusion, the Combat bus and the combat duck).

const COMBAT_IDS: Array[StringName] = [
	&"cue_swing_knife_light", &"cue_swing_knife_heavy", &"cue_swing_pole_light", &"cue_swing_pole_heavy",
	&"cue_swing_club_light", &"cue_swing_club_heavy", &"cue_swing_axe_light", &"cue_swing_axe_heavy",
	&"cue_swing_sword_light", &"cue_swing_sword_heavy",
	&"cue_hit_flesh_blade", &"cue_hit_flesh_blunt", &"cue_hit_bone", &"cue_hit_wood", &"cue_hit_stone",
	&"cue_hit_metal", &"cue_hit_shield_wood", &"cue_hit_shield_metal",
	&"cue_block", &"cue_parry_ring", &"cue_shove", &"cue_dodge", &"cue_body_fall",
	&"cue_bow_draw", &"cue_bow_release", &"cue_arrow_hit",
	&"cue_crossbow_crank_1", &"cue_crossbow_crank_2", &"cue_crossbow_crank_3", &"cue_crossbow_crank_4",
	&"cue_crossbow_release", &"cue_throwing_knife_throw", &"cue_throwing_knife_hit",
	&"cue_blood_splat", &"cue_blood_drip",
	&"cue_pain_breath_glancing", &"cue_pain_breath_minor", &"cue_pain_breath_major", &"cue_pain_breath_grievous",
	&"cue_heartbeat_grievous", &"cue_bandage", &"cue_ire_surge",
	&"cue_wolf_growl", &"cue_wolf_snarl", &"cue_wolf_bite", &"cue_wolf_yelp", &"cue_wolf_death",
	&"cue_villager_pain", &"cue_villager_pain_f", &"cue_villager_death", &"cue_villager_flee",
]

var _t: AudioTuning = load(AudioTuning.PATH) as AudioTuning
var _nodes: Array[Node] = []


func after_each() -> void:
	for n: Node in _nodes:
		if is_instance_valid(n):
			n.queue_free()
	_nodes.clear()
	Audio.combat.listener = null
	Audio.set_combat(false)
	Audio.combat.step(60.0)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func test_every_combat_cue_exists_with_variations_on_the_combat_bus() -> void:
	for id: StringName in COMBAT_IDS:
		assert_true(Content.has_def(id), "%s is a content definition" % id)
		var cue: AudioCue = Content.get_def(id) as AudioCue
		assert_not_null(cue, "%s is an AudioCue" % id)
		if cue == null:
			continue
		assert_eq(cue.bus, &"Combat", "%s on the Combat bus" % id)
		assert_true(cue.streams.size() >= 2, "%s has several variations" % id)
		for s: AudioStream in cue.streams:
			assert_not_null(s, "%s: every stream loads" % id)


func test_no_cue_repeats_twice_in_a_row() -> void:
	for id: StringName in COMBAT_IDS:
		var cue: AudioCue = Content.get_def(id) as AudioCue
		var last: AudioStream = null
		for i: int in range(300):
			var s: AudioStream = Audio.combat.pick(cue)
			assert_true(s != last, "%s: pick %d differs from the one before" % [id, i])
			last = s
	# every variation is reachable
	var cue2: AudioCue = Content.get_def(&"cue_hit_metal") as AudioCue
	var seen: Dictionary[AudioStream, bool] = {}
	for i: int in range(200):
		seen[Audio.combat.pick(cue2)] = true
	assert_eq(seen.size(), cue2.streams.size(), "all variations get played")


func test_play_cue_api_plays_positional_and_flat() -> void:
	var before: int = Audio.combat.plays
	assert_not_null(Audio.combat.play(&"hit_flesh_blade", Vector3(0.0, 1.0, -4.0)), "prefix is optional")
	assert_eq(Audio.combat.last_cue, &"cue_hit_flesh_blade")
	assert_false(Audio.combat.last_flat)
	assert_not_null(Audio.pool.last_player)
	Audio.play_cue(&"cue_heartbeat_grievous")
	assert_true(Audio.combat.last_flat, "no position = flat")
	assert_eq(Audio.combat.plays, before + 2)
	assert_null(Audio.combat.play(&"no_such_cue", Vector3.ZERO), "an unknown cue is a warning, not a crash")


func test_volume_jitter_stays_inside_tuning() -> void:
	for i: int in range(60):
		Audio.combat.play(&"cue_block", Vector3(0.0, 0.0, -3.0))
		assert_true(absf(Audio.combat.last_extra_db) <= _t.combat_volume_jitter_db + 0.001, "jitter %f" % Audio.combat.last_extra_db)


func test_occlusion_rules_get_quieter_and_duller_with_every_wall() -> void:
	for w: int in range(1, 4):
		assert_true(AudioRules.occlusion_db(_t, w) < AudioRules.occlusion_db(_t, w - 1), "level falls at wall %d" % w)
		assert_true(AudioRules.occlusion_cutoff_hz(_t, w) < AudioRules.occlusion_cutoff_hz(_t, w - 1), "cutoff falls at wall %d" % w)
	assert_eq(AudioRules.occlusion_db(_t, 0), 0.0)
	assert_eq(AudioRules.occlusion_db(_t, 99), AudioRules.occlusion_db(_t, 3), "more walls than the table clamps")


func _wall(at: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.3)
	shape.shape = box
	body.add_child(shape)
	body.position = at
	_tree().root.add_child(body)
	_nodes.append(body)
	return body


func test_a_ray_through_walls_is_counted() -> void:
	_wall(Vector3(0.0, 0.0, -5.0))
	_wall(Vector3(0.0, 0.0, -9.0))
	await _tree().physics_frame
	await _tree().physics_frame
	var space: PhysicsDirectSpaceState3D = _tree().root.world_3d.direct_space_state
	var ear: Vector3 = Vector3(0.0, 0.0, 0.0)
	assert_eq(AudioOcclusion.count_walls(space, Vector3(0.0, 0.0, -3.0), ear, AudioOcclusion.mask(), 3), 0, "open air")
	assert_eq(AudioOcclusion.count_walls(space, Vector3(0.0, 0.0, -7.0), ear, AudioOcclusion.mask(), 3), 1, "one wall")
	assert_eq(AudioOcclusion.count_walls(space, Vector3(0.0, 0.0, -12.0), ear, AudioOcclusion.mask(), 3), 2, "two walls")
	assert_eq(AudioOcclusion.count_walls(space, Vector3(0.0, 0.0, -12.0), ear, AudioOcclusion.mask(), 1), 1, "capped at max walls")
	assert_eq(AudioOcclusion.count_walls(space, Vector3(30.0, 0.0, -12.0), ear, AudioOcclusion.mask(), 3), 0, "around the walls")


func test_an_occluded_cue_is_quieter_and_low_passed() -> void:
	_wall(Vector3(0.0, 0.0, -5.0))
	var ear: Node3D = Node3D.new()
	_tree().root.add_child(ear)
	_nodes.append(ear)
	ear.global_position = Vector3.ZERO
	Audio.combat.listener = ear
	await _tree().physics_frame
	await _tree().physics_frame
	var open: int = Audio.combat.walls_between(Vector3(8.0, 0.0, 0.0))
	assert_eq(open, 0, "nothing between")
	Audio.combat.play(&"cue_hit_wood", Vector3(0.0, 0.0, -9.0))
	assert_eq(Audio.combat.last_walls, 1, "the wall is found")
	var p: AudioStreamPlayer3D = Audio.pool.last_player
	assert_true(p.attenuation_filter_cutoff_hz <= AudioRules.occlusion_cutoff_hz(_t, 1) + 0.1, "low-passed")
	assert_true(Audio.combat.last_extra_db <= AudioRules.occlusion_db(_t, 1) + _t.combat_volume_jitter_db + 0.01, "quieter")
	Audio.combat.play(&"cue_hit_wood", Vector3(8.0, 0.0, 0.0))
	assert_eq(Audio.combat.last_walls, 0)
	assert_eq(Audio.pool.last_player.attenuation_filter_cutoff_hz, AudioPool.DEFAULT_CUTOFF_HZ, "a reused player is reset")


func test_combat_bus_limits_at_minus_six() -> void:
	var idx: int = AudioServer.get_bus_index(&"Combat")
	assert_true(idx > 0, "Combat bus exists")
	assert_eq(AudioServer.get_bus_effect_count(idx), 1)
	var lim: AudioEffectLimiter = AudioServer.get_bus_effect(idx, 0) as AudioEffectLimiter
	assert_not_null(lim)
	assert_true(lim.ceiling_db <= -6.0, "AD 11.2: combat peaks at -6 dBFS (ceiling %f)" % lim.ceiling_db)


func test_combat_ducks_ambience_and_bells_and_recovers() -> void:
	var amb: int = AudioServer.get_bus_index(&"Ambience")
	var bells: int = AudioServer.get_bus_index(&"Bells")
	assert_almost(AudioServer.get_bus_volume_db(amb), 0.0, 0.01)
	Audio.set_combat(true)
	Audio.combat.step(1.0)
	assert_almost(AudioServer.get_bus_volume_db(amb), _t.duck_ambience_db, 0.01, "beds sink")
	assert_almost(AudioServer.get_bus_volume_db(bells), _t.duck_bells_db, 0.01, "the bell sinks")
	assert_true(Audio.combat.in_combat)
	Audio.set_combat(false)
	Audio.combat.step(0.5)
	assert_almost(AudioServer.get_bus_volume_db(amb), _t.duck_ambience_db, 0.01, "held after the fight")
	Audio.combat.step(_t.combat_release_hold_s + 30.0)
	assert_almost(AudioServer.get_bus_volume_db(amb), 0.0, 0.01, "recovered")
	assert_almost(AudioServer.get_bus_volume_db(bells), 0.0, 0.01)


func test_combat_ping_times_out_after_eight_seconds() -> void:
	Audio.combat_ping()
	assert_true(Audio.combat.in_combat)
	Audio.combat.step(_t.combat_timeout_s - 0.5)
	assert_true(Audio.combat.in_combat, "still in combat")
	Audio.combat_ping()
	Audio.combat.step(_t.combat_timeout_s - 0.5)
	assert_true(Audio.combat.in_combat, "a new hit extends it")
	Audio.combat.step(1.0)
	assert_false(Audio.combat.in_combat, "ended")


func test_heartbeat_loops_while_grievous() -> void:
	# Start with the heartbeat off and settled: an earlier test may have left it running mid-interval.
	Audio.set_heartbeat(false)
	Audio.combat.step(5.0)
	var before: int = Audio.combat.plays
	Audio.set_heartbeat(true)
	Audio.combat.step(0.01)
	Audio.combat.step(_t.heartbeat_interval_s + 0.01)
	Audio.set_heartbeat(false)
	Audio.combat.step(5.0)
	assert_eq(Audio.combat.plays - before, 2, "one beat now, one per interval, none after it stops")


func test_wound_signals_drive_pain_breath_and_heartbeat() -> void:
	# Start unhurt: an earlier test or system may have left wound points behind, and only a rise breathes.
	Bus.player_wounded.emit(0, Enums.WoundTier.UNHURT)
	Audio.combat.last_cue = &""
	Bus.player_wounded.emit(3, Enums.WoundTier.MINOR)
	assert_eq(Audio.combat.last_cue, &"cue_pain_breath_minor")
	assert_false(Audio.combat.heartbeat_on)
	Bus.player_wounded.emit(7, Enums.WoundTier.GRIEVOUS)
	assert_eq(Audio.combat.last_cue, &"cue_pain_breath_grievous")
	assert_true(Audio.combat.heartbeat_on)
	Bus.player_wounded.emit(6, Enums.WoundTier.MAJOR)
	assert_false(Audio.combat.heartbeat_on, "bandaged: the heartbeat stops")
	Audio.combat.last_cue = &""
	Bus.player_wounded.emit(5, Enums.WoundTier.MAJOR)
	assert_eq(Audio.combat.last_cue, &"", "healing is silent")
	Bus.player_wounded.emit(0, Enums.WoundTier.UNHURT)


func test_swing_cue_ids_follow_the_weapon_class() -> void:
	for wc: StringName in [&"knife", &"pole", &"club", &"axe", &"sword"]:
		for heavy: bool in [false, true]:
			assert_true(Content.has_def(AudioRules.swing_cue(wc, heavy)), "%s %s" % [wc, heavy])
