extends TestCase
## The hunt in the sky (game-design.md 8.7; SkyHunt): which nights, when, everything that bars it, and that it changes
## nothing but its own sound.

var _hunt: SkyHunt
var _made: Array[Node] = []
var _noises: int = 0
var _deeds: int = 0


func before_each() -> void:
	_new_game(1)


func after_each() -> void:
	for n: Node in _made:
		if is_instance_valid(n):
			n.free()
	_made.clear()
	_hunt = null
	Clock.hold(&"test", false)
	Audio.ambience.quiet_dogs = false
	Game.new_game(1)


func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root


func _new_game(seed_value: int, shadow: int = 2) -> void:
	Game.new_game(seed_value)
	Game.state.run.shadow_start = shadow
	Game.state.run.shadow_points = 0


func _make() -> SkyHunt:
	if _hunt != null:
		_hunt.free()
	_hunt = SkyHunt.make(_root(), null)
	_hunt.set_physics_process(false)          # the test steps it
	_made.append(_hunt)
	return _hunt


func _run(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		_hunt.step(0.25)
		left -= 0.25


func _flag(id: StringName) -> int:
	return Game.state.run.flags[id] if Game.state.run.flags.has(id) else 0


## A night that brings the hunt, its draw made, the clock at its hour and the calm not yet waited out.
func _ready_night() -> SkyHunt:
	for seed_value: int in range(1, 200):
		_new_game(seed_value)
		_make()
		Clock.set_hour(20.5)
		_run(0.25)
		if _flag(SkyHunt.STATE_FLAG) == SkyHunt.State.PENDING:
			Clock.set_hour(fposmod(5.0 + _flag(SkyHunt.MINUTE_FLAG) / 60.0 + 0.02, 24.0))
			return _hunt
	fail("no seed brings a hunt")
	return _hunt


func _calm() -> float:
	return _hunt.tuning.calm_s + 1.0


func test_about_one_night_in_four() -> void:
	var nights: int = 0
	for seed_value: int in range(1, 401):
		_new_game(seed_value)
		_make()
		Clock.set_hour(21.0)
		_run(0.25)
		assert_eq(_flag(SkyHunt.NIGHT_FLAG), Clock.day() + 1)
		if _flag(SkyHunt.STATE_FLAG) == SkyHunt.State.PENDING:
			nights += 1
			var hour: float = fposmod(5.0 + _flag(SkyHunt.MINUTE_FLAG) / 60.0, 24.0)
			assert_true(hour >= 22.99 or hour <= 3.01, "the deep night, not %s" % hour)
			var ds: int = _flag(SkyHunt.LENGTH_FLAG)
			assert_true(ds >= 150 and ds <= 250, "15 to 25 s, not %d" % ds)
	var share: float = nights / 400.0
	print("    share of nights: %s" % share)
	assert_true(share >= 0.2 and share <= 0.3, "share %s" % share)


func test_never_at_shadow_one_nor_by_day() -> void:
	for seed_value: int in range(1, 60):
		_new_game(seed_value, 1)
		_make()
		Clock.set_hour(23.0)
		_run(0.25)
		assert_eq(_flag(SkyHunt.NIGHT_FLAG), 0)
		_new_game(seed_value, 2)
		_make()
		Clock.set_hour(12.0)
		_run(0.25)
		assert_eq(_flag(SkyHunt.NIGHT_FLAG), 0)


func test_it_passes_once_at_its_hour_with_its_subtitle() -> void:
	var h: SkyHunt = _ready_night()
	var seen: Array[bool] = []
	h.passing.connect(func(on: bool) -> void: seen.append(on))
	_run(h.tuning.calm_s - 1.0)
	assert_false(h.is_passing(), "not before it has been calm")
	_run(2.0)
	assert_true(h.is_passing())
	assert_true(Audio.ambience.quiet_dogs, "no dog accent meanwhile")
	assert_eq(h.subtitle_log, [&"SUB_SKY_HUNT"] as Array[StringName])
	assert_ne(tr("SUB_SKY_HUNT"), "SUB_SKY_HUNT")
	var cue: AudioCue = Content.get_def(SkyHunt.CUE) as AudioCue
	assert_eq(cue.subtitle_key, &"SUB_SKY_HUNT")
	var length: float = _flag(SkyHunt.LENGTH_FLAG) / 10.0
	var first: Vector3 = h.source.global_position
	assert_true(h.gain_db() < cue.volume_db - 5.0, "starts faint: %s" % h.gain_db())
	_run(length * 0.5)
	assert_true(h.gain_db() <= cue.volume_db + 0.01, "never above the cue's level")
	assert_true(h.source.global_position.y >= h.tuning.height_m - 0.1, "high up")
	_run(length * 0.5 + 0.5)
	assert_false(h.is_passing())
	assert_false(Audio.ambience.quiet_dogs)
	assert_eq(seen, [true, false] as Array[bool])
	assert_true(first.distance_to(Vector3.ZERO) > 200.0, "starts far off")
	_run(120.0)
	assert_eq(seen.size(), 2, "once a night")
	assert_true(cue.volume_db < (Content.get_def(&"cue_wolf_howl") as AudioCue).volume_db)
	assert_true(cue.volume_db < (Content.get_def(&"cue_bell_full") as AudioCue).volume_db)


func test_it_goes_against_the_wind() -> void:
	var h: SkyHunt = _ready_night()
	_run(_calm())
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	var wind: Vector3 = env.wind() if env != null and env.wind() != Vector3.ZERO else Vector3.RIGHT
	var from: Vector3 = h.source.global_position
	_run(5.0)
	assert_true((h.source.global_position - from).dot(Vector3(wind.x, 0.0, wind.z)) < 0.0)


func test_a_load_does_not_draw_again() -> void:
	_ready_night()
	var saved_run: Dictionary = Game.state.run.to_dict()
	var minute: int = _flag(SkyHunt.MINUTE_FLAG)
	var state_before: int = Rng.stream(SkyHunt.STREAM).state
	var reloaded: Dictionary = JSON.parse_string(JSON.stringify(saved_run))
	Game.state.run = RunState.from_dict(reloaded)
	_make()
	Clock.set_hour(22.0)
	_run(_calm())
	assert_eq(_flag(SkyHunt.MINUTE_FLAG), minute)
	assert_eq(Rng.stream(SkyHunt.STREAM).state, state_before, "no new draw")
	# and a night already had stays had
	Game.state.run.flags[SkyHunt.STATE_FLAG] = SkyHunt.State.HAD
	_make()
	Clock.set_hour(3.5)
	_run(_calm())
	assert_false(_hunt.is_passing())


func test_the_next_night_is_drawn_afresh() -> void:
	_ready_night()
	var night: int = _flag(SkyHunt.NIGHT_FLAG)
	Game.state.time.day += 1
	Clock.set_hour(21.0)
	_run(0.5)
	assert_eq(_flag(SkyHunt.NIGHT_FLAG), night + 1)


## Every bar on its own: not begun while it holds, not at once after; during a pass it is gone within 2 s and counts as had.
func _check_bar(name: StringName, on: Callable, off: Callable) -> void:
	var h: SkyHunt = _ready_night()
	on.call()
	assert_eq(h.blocker(), name)
	_run(_calm() * 2.0)
	assert_false(h.is_passing(), "%s bars it" % name)
	off.call()
	_run(h.tuning.calm_s - 1.0)
	assert_false(h.is_passing(), "not at once after %s" % name)
	_run(2.0)
	assert_true(h.is_passing(), "it waited out %s" % name)
	_run(2.0)
	on.call()
	_run(2.0)
	assert_false(h.is_passing(), "%s ends it within 2 s" % name)
	assert_eq(_flag(SkyHunt.STATE_FLAG), SkyHunt.State.HAD)
	off.call()
	_run(_calm() * 2.0)
	assert_false(h.is_passing(), "it counts as had")


func test_a_hold_of_the_clock_bars_it() -> void:
	_check_bar(&"clock_held", func() -> void: Clock.hold(&"test", true), func() -> void: Clock.hold(&"test", false))


func test_a_talk_bars_it() -> void:
	_check_bar(&"talk", func() -> void: Bus.dialogue_started.emit(&"npc_priest"), func() -> void: Bus.dialogue_ended.emit(&"npc_priest"))


func test_an_ambush_and_its_tell_bar_it() -> void:
	var waves: Array[WaveDirector] = []
	var on: Callable = func() -> void:
		var w: WaveDirector = WaveDirector.new()
		w.process_mode = Node.PROCESS_MODE_DISABLED
		w.add_to_group(WaveDirector.GROUP)
		w.phase = WaveDirector.Phase.TELL
		_root().add_child(w)
		waves.append(w)
		_made.append(w)
	var off: Callable = func() -> void:
		waves.pop_back().phase = WaveDirector.Phase.DONE
	_check_bar(&"ambush", on, off)


func test_a_fight_bars_it() -> void:
	var player: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Player
	player.process_mode = Node.PROCESS_MODE_DISABLED
	_root().add_child(player)
	_made.append(player)
	var h: SkyHunt = _ready_night()
	h.player = player
	player.wounds.since_combat_s = 0.0
	assert_eq(h.blocker(), &"fight")
	_run(_calm())
	assert_false(h.is_passing())
	player.wounds.since_combat_s = 1000.0
	_run(_calm())
	assert_true(h.is_passing())
	player.wounds.since_combat_s = 0.0
	_run(2.0)
	assert_false(h.is_passing())


func test_the_grey_wolf_bars_it_and_does_not_howl_over_it() -> void:
	var ground: Node3D = Node3D.new()
	_root().add_child(ground)
	_made.append(ground)
	var miclet: MicletDirector = MicletDirector.make(ground, null)
	_made.append(miclet)
	var body: GreyWolf = GreyWolf.make(miclet.tuning)
	_made.append(body)
	_check_bar(&"wolf", func() -> void: miclet.wolf = body, func() -> void: miclet.wolf = null)
	_ready_night()
	_run(_calm())
	assert_true(SkyHunt.is_passing_in(Engine.get_main_loop() as SceneTree))
	Audio.last_cue = &""
	miclet.step(1.0, MicletView.new())
	assert_null(miclet.wolf, "no sighting begins while it passes")
	assert_eq(Audio.last_cue, &"")
	miclet.wolf = null


func test_the_dream_the_run_end_and_miclets_death_bar_it() -> void:
	var opening: OpeningDirector = OpeningDirector.new()
	_made.append(opening)
	var h: SkyHunt = _ready_night()
	h.opening = opening
	opening.stage = OpeningDirector.Stage.DREAM
	_run(_calm())
	assert_eq(h.blocker(), &"dream")
	assert_false(h.is_passing())
	opening.stage = OpeningDirector.Stage.DONE
	Game.state.run.flags[NextRun.RUN_OVER] = 1
	assert_eq(h.blocker(), &"run_over")
	_run(_calm())
	assert_false(h.is_passing())
	Game.state.run.flags.erase(NextRun.RUN_OVER)
	_run(_calm())
	assert_true(h.is_passing())
	Game.state.miclet.dead = true
	_run(2.0)
	assert_false(h.is_passing(), "gone with him")
	Game.state.time.day += 1
	Clock.set_hour(23.0)
	_run(_calm())
	assert_eq(_flag(SkyHunt.NIGHT_FLAG), Clock.day(), "no draw ever again")
	assert_false(h.is_passing())


func test_clock_jumps() -> void:
	# past the last hour while barred: dropped
	_ready_night()
	Clock.set_hour(4.6)
	_run(_calm())
	assert_false(_hunt.is_passing())
	assert_eq(_flag(SkyHunt.STATE_FLAG), SkyHunt.State.HAD)
	# past its hour but still night: it comes late
	_ready_night()
	Clock.set_hour(4.2)
	_run(_calm())
	assert_true(_hunt.is_passing())
	# into the day while it passes: it goes
	Clock.set_hour(9.0)
	_run(2.0)
	assert_false(_hunt.is_passing())
	# before its hour: nothing yet
	_ready_night()
	Clock.set_hour(21.0)
	_run(_calm())
	assert_false(_hunt.is_passing())


func test_nothing_reads_it() -> void:
	_noises = 0
	_deeds = 0
	var on_noise: Callable = func(_p: Vector3, _r: float, _s: StringName) -> void: _noises += 1
	var on_deed: Callable = func(_d: Deed) -> void: _deeds += 1
	Bus.noise_made.connect(on_noise)
	Bus.deed_committed.connect(on_deed)
	var h: SkyHunt = _ready_night()
	var names: Array[StringName] = [&"weather", &"ambush", &"audio_ambience", &"audio_variant", &"audio_pitch"]
	var states: Array[int] = []
	for n: StringName in names:
		states.append(Rng.stream(n).state)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var actors: int = tree.get_nodes_in_group(&"combat_actor").size()
	var lamps: int = tree.get_nodes_in_group(GroupNames.LAMP).size()
	_run(_calm() + 40.0)
	assert_eq(h.subtitle_log.size(), 1, "it passed")
	for i: int in range(names.size()):
		assert_eq(Rng.stream(names[i]).state, states[i], "stream %s untouched" % names[i])
	assert_eq(_noises, 0)
	assert_eq(_deeds, 0)
	assert_eq(tree.get_nodes_in_group(&"combat_actor").size(), actors)
	assert_eq(tree.get_nodes_in_group(GroupNames.LAMP).size(), lamps)
	assert_eq(tree.get_nodes_in_group(WaveDirector.GROUP).size(), 0)
	Bus.noise_made.disconnect(on_noise)
	Bus.deed_committed.disconnect(on_deed)


func test_windows_near_by_go_dark_and_open_again() -> void:
	var near: Node3D = Node3D.new()
	_root().add_child(near)
	_made.append(near)
	var far: Node3D = Node3D.new()
	far.position = Vector3(500.0, 0.0, 0.0)
	_root().add_child(far)
	_made.append(far)
	var near_lights: NightLights = NightLights.new()
	near.add_child(near_lights)
	var far_lights: NightLights = NightLights.new()
	far.add_child(far_lights)
	var h: SkyHunt = _ready_night()
	_run(_calm())
	_run(h.tuning.shutter_delay_s + 0.5)
	assert_almost(near_lights.hush, h.tuning.shutter_dark)
	assert_almost(far_lights.hush, 0.0)
	_run(40.0)
	assert_false(h.is_passing())
	assert_almost(near_lights.hush, 0.0)
