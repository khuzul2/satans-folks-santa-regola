extends TestCase
## The bed for the dead and the visit to the dream village (game-design.md 12.5), in the real game: once a night and again
## after 05:00, the refusals, the same minute and body after, the candle that follows the time, both ways out, nothing left
## behind, a save in the middle, and the hands as before.

const MAIN: String = "res://scenes/main.tscn"
const SLOT: StringName = &"valley_1"

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_visit_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	Game.new_game(1)


func after_each() -> void:
	await _close()
	if DirAccess.dir_exists_absolute(_dir):
		for f: String in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(f))
		DirAccess.remove_absolute(_dir)
	Game.new_game(1)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _wait_until(cond: Callable, max_frames: int = 2400) -> bool:
	for i: int in range(max_frames):
		if cond.call():
			return true
		await _tree.physics_frame
	return false


## The game, the opening over, at `hour`, the player beside the bed.
func _open(hour: float = 22.0, saving: bool = false) -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	if saving:
		_main.save_dir = _dir
	_port.add_child(_main)
	assert_true(await _wait_until(func() -> bool: return _main.is_ready_to_play), "the valley is up")
	var t: VisitTuning = _main.visit.tuning.duplicate() as VisitTuning
	t.fade_out_s = 0.05
	t.fade_in_s = 0.05
	t.smoke_s = 0.1
	t.out_fade_s = 0.05
	t.dark_s = 0.1
	_main.visit.tuning = t
	if _main.opening.stage != OpeningDirector.Stage.DONE:
		_main.opening.stage = OpeningDirector.Stage.DONE
	Clock.set_hour(hour)
	var p: Player = _main.player
	p.global_position = _bedside()
	p.set_look(1.2, -0.2)
	await _frames(20)


func _bedside() -> Vector3:
	return _main.sleep_spot.global_position + Vector3(-1.4, -0.55, 0.2)


func _close() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)


func _lie_down() -> void:
	_main.sleep_spot.interactable.trigger(_main.player)


func _there() -> bool:
	return await _wait_until(func() -> bool: return _main.visit.phase == DreamVisit.Phase.THERE, 600)


func _back() -> bool:
	return await _wait_until(func() -> bool: return _main.visit.phase == DreamVisit.Phase.NONE, 900)


func test_by_day_the_bed_is_furniture_and_by_night_it_is_made() -> void:
	await _open(12.0)
	assert_false(_main.sleep_spot.interactable.enabled, "no prompt by day")
	assert_false(_main.visit.bed.visible)
	Clock.set_hour(20.0)
	await _frames(2)
	assert_true(_main.sleep_spot.interactable.enabled)
	assert_eq(_main.sleep_spot.interactable.prompt_key, &"PROMPT_BED_FOR_DEAD")
	assert_true(_main.visit.bed.visible)
	assert_ne(tr(&"PROMPT_BED_FOR_DEAD"), "PROMPT_BED_FOR_DEAD", "the text is there")
	Clock.set_hour(4.9)
	await _frames(2)
	assert_true(_main.visit.bed_is_made())
	Clock.set_hour(5.0)
	await _frames(2)
	assert_false(_main.sleep_spot.interactable.enabled)


func test_the_visit_leaves_the_night_and_the_body_as_they_were() -> void:
	await _open()
	var p: Player = _main.player
	var at: Vector3 = p.global_position
	var yaw: float = p.rotation.y
	p.wounds.hurt(1)
	p.wounds.since_combat_s = 999.0
	p.stamina.value = 40.0
	p.set_lantern_lit(true)
	var hour: float = Clock.now_hours()
	var day: int = Clock.day()
	var children: int = _main.get_child_count()
	var mode: Node.ProcessMode = _main.world.process_mode
	_lie_down()
	assert_true(await _there(), "in the dream village")
	assert_true(Clock.is_held())
	assert_not_null(_main.visit.town)
	assert_true(p.global_position.y < -200.0, "far under the bed")
	assert_false(p.lantern.held, "no lantern")
	assert_true(p.off_hand.candle == _main.visit.candle and _main.visit.candle != null, "the candle is in the hand")
	assert_true(p.camera.is_ancestor_of(_main.visit.candle))
	assert_eq(_main.world.get_node("VillageDirector").process_mode, Node.PROCESS_MODE_DISABLED, "the village stands still")
	var at_waking: Array[float] = []
	_main.visit.woke.connect(func(_spent: bool) -> void: at_waking.append(_main.player.stamina.value))
	p.feed(PlayerCommand.make(Vector2(0.0, 1.0), [InputActions.SPRINT], [InputActions.ATTACK, InputActions.TOGGLE_LIGHT,
			InputActions.BANDAGE, InputActions.DROP_LIGHT]))
	await _frames(60)
	assert_eq(p.off_hand.dropped.size(), 0, "nothing is dropped")
	assert_false(p.wounds.bandaging, "no bandage")
	assert_null(p.combat.weapon)
	assert_eq(p.wounds.hurt(3), 1, "nothing wounds in a dream")
	p.feed(PlayerCommand.new())
	_main.visit.town.finished.emit()
	assert_true(await _back(), "woke at the well")
	await _frames(5)
	assert_false(Clock.is_held())
	assert_almost(Clock.now_hours(), hour, 0.02, "the same minute")
	assert_eq(Clock.day(), day)
	assert_true(p.global_position.distance_to(at) < 0.15, "beside the bed, %s / %s" % [p.global_position, at])
	assert_almost(p.rotation.y, yaw, 0.001)
	assert_eq(p.wounds.points(), 1)
	assert_eq(at_waking.size(), 1)
	assert_almost(at_waking[0], 40.0, 1.0, "the breath of the moment the player lay down")
	assert_true(p.lantern.held and p.lantern.lit, "the lantern is back")
	assert_null(p.off_hand.candle)
	assert_false(p.dreaming)
	assert_null(_main.visit.town)
	assert_null(_main.visit.candle)
	assert_eq(_main.get_child_count(), children, "nothing left behind")
	assert_eq(p.camera.find_children("*", "DreamCandle", false, false).size(), 0)
	assert_eq(_main.world.process_mode, mode)
	assert_eq(_main.world.get_node("VillageDirector").process_mode, Node.PROCESS_MODE_INHERIT)
	assert_true(_main.world.visible)


func test_once_a_night_and_again_after_five() -> void:
	await _open()
	_lie_down()
	assert_true(await _there())
	_main.visit.town.finished.emit()
	assert_true(await _back())
	await _frames(3)
	assert_eq(_main.visit.start(), &"BED_DEAD_USED")
	assert_eq(_main.visit.phase, DreamVisit.Phase.NONE)
	assert_eq(_main.visit.line_shown(), tr(&"BED_DEAD_USED"))
	Clock.set_hour(2.0)                       # after midnight it is still the same night
	await _frames(2)
	assert_eq(_main.visit.refusal(), &"BED_DEAD_USED")
	var day: int = Clock.day()
	Clock.set_hour(4.95)
	Clock.advance(30.0)                       # over 05:00, as the running clock does it
	assert_eq(Clock.day(), day + 1)
	Clock.set_hour(21.0)
	await _frames(2)
	assert_eq(_main.visit.refusal(), &"")
	_lie_down()
	assert_true(await _there())


func test_the_bed_refuses() -> void:
	await _open()
	var v: DreamVisit = _main.visit
	var p: Player = _main.player
	_main.opening.stage = OpeningDirector.Stage.ARRIVAL
	assert_eq(v.refusal(), &"BED_DEAD_EARLY")
	_main.opening.stage = OpeningDirector.Stage.DONE
	p.wounds.note_combat()
	assert_eq(v.start(), &"BED_DEAD_FIGHT")
	p.wounds.since_combat_s = 999.0
	p.wounds.hurt(3)
	p.wounds.since_combat_s = 999.0
	assert_eq(v.start(), &"BED_DEAD_BLEEDING")
	Game.state.player.wound_points = 0
	await _frames(3)
	p.wounds.since_combat_s = 999.0
	v.tuning.shadow_refuses = Soul.shadow()   # the Shadow of the slice stops short of 6: the rule is what is tried
	assert_eq(v.start(), &"BED_DEAD_SHADOW")
	assert_eq(v.line_shown(), "Nobody sleeps tonight.")
	v.tuning.shadow_refuses = 6
	Clock.set_hour(12.0)
	assert_eq(v.refusal(), &"BED_DEAD_DAY")
	assert_eq(v.refusal(true), &"", "the console asks no hour")
	assert_false(Clock.is_held())
	assert_false(Game.state.run.flags.has(DreamVisit.USED), "a refusal costs no night")
	var out: Array[String] = DebugCommands.new(_tree).run_line("dream_visit")
	assert_true(not out.is_empty() and not out[0].begins_with("error"), str(out))
	assert_true(await _there())


func test_the_candle_follows_the_time_and_when_spent_wakes() -> void:
	await _open()
	_main.visit.tuning.length_s = 4.0
	_main.visit.tuning.gutter_s = 1.0
	_lie_down()
	assert_true(await _there())
	var c: DreamCandle = _main.visit.candle
	var town: DreamTown = _main.visit.town
	var full: float = c.wax_length()
	assert_true(full > 0.155, "%s" % full)
	var top: float = c.wick_top().y
	await _frames(120)
	assert_almost(_main.visit.share(), 0.5, 0.06)
	assert_almost(c.share, _main.visit.share(), 0.001)
	assert_almost(town.candle_share, _main.visit.share(), 0.001)
	assert_almost(c.wax_length(), lerpf(0.01, 0.16, c.share), 0.001, "the wax is the time left")
	assert_true(c.wick_top().y < top - 0.05, "the flame came down with it")
	assert_true(c.flame_light.position.y > c.wick_top().y - 0.02, "its light on the wick")
	var lines: Array[String] = DebugCommands.new(_tree).run_line("dream_candle 0.1")
	assert_false(lines[0].begins_with("error"))
	assert_almost(c.share, 0.1, 0.01)
	var spent: Array[bool] = []
	_main.visit.woke.connect(func(s: bool) -> void: spent.append(s))
	assert_true(await _wait_until(func() -> bool: return c.out, 120), "the flame goes out")
	assert_false(c.flame_light.visible)
	assert_true(await _back())
	assert_eq(spent, [true] as Array[bool])
	assert_false(Clock.is_held())
	assert_true(_main.player.lantern.held)


func test_a_candle_that_burns_out_in_the_middle_of_a_talk_wakes_a_free_player() -> void:
	await _open()
	var p: Player = _main.player
	var hour: float = Clock.now_hours()
	_main.visit.tuning.length_s = 2.0
	_main.visit.tuning.gutter_s = 0.5
	_lie_down()
	assert_true(await _there())
	var town: DreamTown = _main.visit.town
	p.global_position = town.global_position + Vector3(2.2, 0.15, 0.4)
	await _frames(3)
	town.mestema.interactable.trigger(p)
	await _frames(3)
	assert_not_null(_main.talks.talk, "talking")
	assert_eq(p.state_id, PlayerFsm.Id.DIALOGUE)
	assert_true(await _back())
	await _frames(3)
	assert_null(_main.talks.talk)
	assert_eq(p.state_id, PlayerFsm.Id.FREE)
	assert_false(p.held_still)
	assert_false(p.dreaming)
	assert_false(Clock.is_held())
	assert_eq(Clock.get(&"_dialogue"), false, "the clock at its own speed")
	assert_almost(Clock.now_hours(), hour, 0.02)
	assert_eq(Game.state.dialogue.npc_id, &"")
	assert_false(Game.flag(&"mestema_answered") and Game.flag(&"mestema_said_cave"), "no question was asked")
	p.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
	var from: Vector3 = p.global_position
	await _frames(30)
	assert_true(p.global_position.distance_to(from) > 0.3, "and can walk")


func test_no_part_of_the_candle_is_ever_drawn_larger_than_it_is() -> void:
	var holder: Node3D = Node3D.new()
	_tree.root.add_child(holder)
	var candle: DreamCandle = DreamCandle.new()
	holder.add_child(candle)
	candle.setup(null, load(VisitTuning.PATH) as VisitTuning)
	var largest: float = 0.0
	var seen: Dictionary[MeshInstance3D, bool] = {}
	for step: int in range(101):
		candle.set_share(1.0 - float(step) / 100.0)
		if step == 100:
			candle.snuff()
		await _tree.process_frame
		for n: Node in candle.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = n as MeshInstance3D
			if mi.is_visible_in_tree():
				seen[mi] = true
				largest = maxf(largest, (mi.get_global_transform_interpolated() * mi.get_aabb()).size.length())
		await _tree.physics_frame
	assert_true(seen.size() >= 12, "every drip, the flame and the smoke came: %d" % seen.size())
	assert_true(largest < 0.4, "drawn between two ticks: %.2f m" % largest)
	holder.free()


func test_a_drawn_weapon_is_put_away_and_drawn_again() -> void:
	await _open()
	var p: Player = _main.player
	Game.add_item(&"wpn_knife", 1)
	Arsenal.arm(p)
	p.combat.toggle(&"wpn_knife")
	await _frames(30)
	assert_not_null(p.combat.weapon)
	_lie_down()
	assert_true(await _there())
	assert_null(p.combat.weapon, "no weapon in the dream")
	p.feed(PlayerCommand.new())
	var cmd: PlayerCommand = PlayerCommand.new()
	cmd.slot = 1
	cmd.cycle = 1
	p.feed(cmd)
	await _frames(5)
	assert_null(p.combat.weapon, "nor drawn by its key")
	_main.visit.town.finished.emit()
	assert_true(await _back())
	assert_true(p.combat.weapon != null and p.combat.weapon.id == &"wpn_knife", "back in the hand")


func test_a_quit_in_the_dream_resumes_beside_the_bed_with_the_night_used() -> void:
	await _open(22.0, true)
	var at: Vector3 = _main.player.global_position
	_lie_down()
	assert_true(await _there())
	await _frames(10)
	Saves.save_leaving()
	var saved: GameState = GameState.from_dict(SaveStore.new(_dir).read(SLOT).data)
	assert_true(saved.player.position.distance_to(at) < 0.15, "%s / %s" % [saved.player.position, at])
	assert_true(saved.run.flags.has(DreamVisit.USED))
	await _close()
	Game.new_game(99)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_main.save_dir = _dir
	_port.add_child(_main)
	assert_true(await _wait_until(func() -> bool: return _main.is_ready_to_play))
	await _frames(10)
	assert_false(_main.visit.is_active())
	assert_false(Clock.is_held())
	assert_true(_main.player.global_position.distance_to(at) < 0.3, "beside the bed")
	assert_almost(Clock.now_hours(), 22.0, 0.1)
	assert_eq(_main.visit.refusal(), &"BED_DEAD_USED")
	assert_true(_main.player.lantern.held)


func test_a_death_from_outside_takes_the_dream_with_it() -> void:
	await _open()
	_lie_down()
	assert_true(await _there())
	Game.end_run(Enums.RunEnd.DEATH)
	await _frames(3)
	assert_false(_main.visit.is_active())
	assert_false(Clock.is_held())
	assert_null(_main.player.off_hand.candle)


func test_sin_effects_do_not_run_out_in_the_dream() -> void:
	await _open()
	var effect: StringName = CedeRules.PRIDE_NOTICE     # any timed effect but Ire, which the bed refuses
	Game.state.run.effects.append(CedeRules.window(effect, Soul.effect_seconds(), Soul.effect_seconds() + 0.5))
	_lie_down()
	assert_true(await _there())
	var held: float = Game.state.run.effect_held_s
	var left: float = Soul.effect_time_left(effect)
	await _frames(90)                        # longer than it had left
	assert_eq(Game.state.run.effect_held_s, held, "nothing counts")
	_main.visit.town.finished.emit()
	assert_true(await _back())
	assert_true(left > 0.0, "it was running on the way in")
	assert_almost(Soul.effect_time_left(effect), left, 0.1, "and runs on from there")


func test_no_way_to_the_yard_from_the_dream() -> void:
	await _open()
	_lie_down()
	assert_true(await _there())
	_main.pause_menu.opened.emit()
	assert_true(_main.pause_menu.yard_button.disabled)
	_main.visit.town.finished.emit()
	assert_true(await _back())
	_main.pause_menu.opened.emit()
	assert_false(_main.pause_menu.yard_button.disabled)


func test_the_dead_stay_held_when_the_dream_is_broken_off() -> void:
	await _open()
	_lie_down()
	assert_true(await _there())
	var p: Player = _main.player
	p.feed(PlayerCommand.new())              # death has taken the body
	p.wounds.dead = true
	_main.visit.abort()
	assert_true(p.scripted, "not handed back to the devices")
	p.wounds.dead = false


func test_a_lie_down_refused_at_the_last_moment_is_saved_as_no_visit() -> void:
	await _open(22.0, true)
	var p: Player = _main.player
	Game.add_item(&"wpn_knife", 1)
	Arsenal.arm(p)
	p.combat.toggle(&"wpn_knife")
	await _frames(30)
	p.combat.scripted_pose_on = true         # the weapon cannot be put away just now
	assert_eq(_main.visit.start(), &"BED_DEAD_FIGHT")
	p.combat.scripted_pose_on = false
	var saved: GameState = GameState.from_dict(SaveStore.new(_dir).read(SLOT).data)
	assert_false(saved.run.flags.has(DreamVisit.USED) and saved.run.flags[DreamVisit.USED] != 0, "the night is not used")
