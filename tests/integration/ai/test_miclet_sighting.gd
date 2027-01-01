extends AiTestBase
## MOOD-14: the grey wolf in the world (game-design.md 8.7). Player paths run against a flat, open stand-in for the ground.


class OpenGround:
	extends MicletGround

	func read_cover() -> void:
		pass

	func ground_y(_x: float, _z: float) -> float:
		return 0.0

	func standable(_p: Vector3, _slope_max_deg: float) -> bool:
		return true

	func visible(_eye: Vector3, _feet: Vector3) -> bool:
		return true

	func depth_behind(_eye: Vector3, _feet: Vector3, max_m: float) -> float:
		return max_m


const SEARCH_STEPS: int = 200          # the look for a place is spread over the ticks

var stage: Node3D
var director: MicletDirector


func after_each() -> void:
	if stage != null:
		stage.queue_free()
		stage = null
	super.after_each()


func _haunt(seed_value: int, shadow: int) -> void:
	tree = Engine.get_main_loop() as SceneTree
	if stage != null:
		stage.free()
	Game.new_game(seed_value)
	Soul.debug_set_shadow(shadow)
	Game.state.time.hour = 3.0
	Game.state.time.weather = Enums.Weather.CLEAR
	Game.state.miclet.opening_over = true
	stage = Node3D.new()
	tree.root.add_child(stage)
	director = MicletDirector.new()
	director.stage = stage
	director.ground = OpenGround.new()
	stage.add_child(director)


func _view(eye: Vector2, towards: Vector2, lit: bool = false) -> MicletView:
	var v: MicletView = MicletView.new()
	var from: Vector3 = Vector3(eye.x, 1.7, eye.y)
	var to: Vector3 = Vector3(towards.x, 1.0, towards.y)
	v.eye = Transform3D(Basis.looking_at((to - from).normalized(), Vector3.UP), from)
	v.lantern_lit = lit
	return v


func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


## The player stands at `eye` looking `heading` until the wolf stands somewhere.
func _wait_for_wolf(eye: Vector2, heading: float) -> bool:
	var look: Vector2 = eye + Vector2.from_angle(heading) * 10.0
	for i: int in range(SEARCH_STEPS):
		director.step(MicletDirector.LOOK_S, _view(eye, look))
		if director.wolf != null:
			director.set_physics_process(false)
			return true
	return false


## The player turns to it and stands until it has gone.
func _watch_it_out(eye: Vector2) -> void:
	var at: Vector2 = _flat(director.wolf.global_position)
	for i: int in range(400):
		if director.wolf == null:
			return
		director.step(0.05, _view(eye, at))


func test_it_forms_far_off_in_its_mist_with_one_howl() -> void:
	_haunt(5, 2)
	Audio.last_cue = &""
	assert_true(_wait_for_wolf(Vector2(140.0, 200.0), 0.3))
	var feet: Vector3 = director.wolf.global_position
	var d: float = _flat(feet).distance_to(Vector2(140.0, 200.0))
	assert_true(d >= director.tuning.spawn_min_m and d <= director.tuning.spawn_max_m, "%.1f m" % d)
	var view: MicletView = _view(Vector2(140.0, 200.0), Vector2(140.0, 200.0) + Vector2.from_angle(0.3) * 10.0)
	assert_true(view.bearing_to(feet) <= deg_to_rad(director.tuning.view_max_deg), "roughly ahead")
	assert_true(director.wolf.faded() > 0.99 and director.mist.strength < 0.01, "it never pops up: nothing shows at first")
	assert_eq(Audio.last_cue, director.tuning.howl_cue)
	assert_eq(MicletRules.seen_tonight(Game.state.miclet, 1, 0), 0, "not counted until it is looked at")
	var at: Vector2 = _flat(feet)
	for i: int in range(50):
		director.step(0.05, _view(Vector2(140.0, 200.0), at))
	assert_true(director.wolf.faded() < 0.01 and director.mist.strength > 0.99, "formed, with the mist behind it")
	var bank: MistBank = director.mist
	director.dismiss()
	for i: int in range(200):
		if is_instance_valid(bank):
			bank._physics_process(0.05)
			if bank.strength <= 0.0:
				break
	assert_true(not is_instance_valid(bank) or bank.strength <= 0.0, "the mist goes with it")


## A player who keeps walking straight at it from the nearest forming distance still gets a look (the real director, rules
## and body; only the walk is the test's).
func test_a_walker_has_it_in_sight_for_a_second_and_a_half() -> void:
	_haunt(5, 2)
	var walk: float = (load("res://content/moves/player_tuning.tres") as PlayerTuning).walk_speed
	var eye: Vector2 = Vector2(140.0, 200.0)
	var at: Vector2 = eye + Vector2(director.tuning.spawn_min_m, 0.0)
	var wolf: GreyWolf = director.place(Vector3(at.x, 0.0, at.y), _view(eye, at))
	director.set_physics_process(false)
	var had: float = 0.0
	for i: int in range(600):
		if director.wolf == null:
			break
		eye.x += walk / 60.0
		director.step(1.0 / 60.0, _view(eye, at))
		if director.wolf != null and wolf.faded() < 0.5:
			had += 1.0 / 60.0
	assert_null(director.wolf, "gone")
	assert_true(had >= 1.5, "%.2f s in sight" % had)


func test_no_player_path_gets_nearer_than_35_m() -> void:
	var nearest: float = INF
	var sightings: int = 0
	for seed_value: int in range(1, 41):
		_haunt(seed_value, 2)
		var eye: Vector2 = Vector2(110.0 + float(seed_value % 7) * 12.0, 170.0 + float(seed_value % 5) * 15.0)
		if not _wait_for_wolf(eye, float(seed_value)):
			continue
		sightings += 1
		# straight at it at a sprint and faster; past its flank; a jump to beside it
		var kind: int = seed_value % 4
		var speed: float = [5.4, 3.2, 8.0, 5.4][kind]
		for i: int in range(1200):
			if director.wolf == null:
				break
			var at: Vector2 = _flat(director.wolf.global_position)
			var to: Vector2 = (at - eye).normalized()
			if kind == 3:
				to = to.rotated(0.5)
			eye += to * speed / 60.0
			if kind == 1 and i == 90:
				eye = at + Vector2(3.0, 0.0)
			director.step(1.0 / 60.0, _view(eye, at))
			if director.wolf != null and director.wolf.faded() < 0.999:
				nearest = minf(nearest, eye.distance_to(_flat(director.wolf.global_position)))
		assert_null(director.wolf, "seed %d: it is gone" % seed_value)
	assert_true(sightings >= 35, "%d sightings in 40 seeds" % sightings)
	assert_true(nearest >= 35.0, "nearest %.2f m" % nearest)


func _nights(shadow: int, seed_value: int, count: int) -> Array[int]:
	_haunt(seed_value, shadow)
	var out: Array[int] = []
	for day: int in range(count):
		Game.state.time.day = day
		var n: int = 0
		for tries: int in range(5):
			director._rest_s = 0.0
			var eye: Vector2 = Vector2(140.0, 210.0)
			if _wait_for_wolf(eye, float(tries)):
				_watch_it_out(eye)
				n += 1
		assert_eq(MicletRules.seen_tonight(Game.state.miclet, 1, day), n, "what stood was counted")
		out.append(n)
	return out


func _first_s1_night(seed_value: int) -> int:
	var tuning: MicletTuning = load(MicletTuning.PATH) as MicletTuning
	var day: int = 0
	while not MicletRules.s1_night(seed_value, 1, day, tuning):
		day += 1
	return day


func test_once_a_run_at_shadow_1() -> void:
	var night: int = _first_s1_night(9)
	var seen: Array[int] = _nights(1, 9, night + 4)
	var want: Array[int] = []
	want.resize(night + 4)
	want[night] = 1
	assert_eq(seen, want)


func test_one_or_two_a_night_at_shadow_2() -> void:
	var seen: Array[int] = _nights(2, 9, 8)
	for n: int in seen:
		assert_true(n >= 1 and n <= 2, "%s" % [seen])
	assert_true(seen.has(1) and seen.has(2), "both kinds of night in %s" % [seen])


func test_nothing_at_shadow_3_by_day_in_fog_or_indoors() -> void:
	for case: int in range(4):
		_haunt(3, 3 if case == 0 else 2)
		if case == 1:
			Game.state.time.hour = 11.0
		if case == 2:
			Game.state.time.weather = Enums.Weather.FOG
		var v: MicletView = _view(Vector2(140.0, 200.0), Vector2(150.0, 200.0))
		v.blocked = case == 3
		for i: int in range(SEARCH_STEPS):
			director.step(MicletDirector.LOOK_S, v)
		assert_null(director.wolf, "case %d" % case)


func test_the_same_seed_gives_the_same_sightings() -> void:
	var runs: Array[Array] = []
	for r: int in range(2):
		_haunt(21, 2)
		var places: Array[Vector3] = []
		for day: int in range(4):
			Game.state.time.day = day
			director._rest_s = 0.0
			if _wait_for_wolf(Vector2(150.0, 220.0), 1.0):
				places.append(director.spot_at)
				_watch_it_out(Vector2(150.0, 220.0))
		runs.append(places)
	assert_eq(runs[0].size(), 4)
	assert_eq(runs[0], runs[1])


func test_save_and_load_in_the_middle() -> void:
	_haunt(9, 1)
	Game.state.time.day = _first_s1_night(9)
	var eye: Vector2 = Vector2(140.0, 210.0)
	assert_true(_wait_for_wolf(eye, 0.0))
	var at: Vector2 = _flat(director.wolf.global_position)
	for i: int in range(60):
		director.step(0.05, _view(eye, at))
	assert_true(director.was_seen)
	var text: String = Game.state.to_json()
	director.dismiss()
	Game.state = GameState.from_json(text)
	director._rest_s = 0.0
	assert_false(_wait_for_wolf(eye, 0.0), "a loaded game does not show the Shadow 1 wolf again")


func test_how_it_leaves_and_what_it_leaves() -> void:
	_haunt(5, 2)
	var eye: Vector2 = Vector2(140.0, 200.0)
	assert_true(_wait_for_wolf(eye, 0.3))
	var at: Vector2 = _flat(director.wolf.global_position)
	var wolf: GreyWolf = director.wolf
	assert_true(wolf.find_children("*", "CollisionObject3D", true, false).is_empty(), "nothing to hit: bolts pass")
	var peak: float = 0.0
	var alight: int = 0
	for i: int in range(80):
		director.step(0.05, _view(eye, at))
		peak = maxf(peak, wolf.glint_level())
		alight += 1 if wolf.glint_level() > 0.01 else 0
	assert_true(wolf.noticed, "it turned its head")
	assert_true(peak > 0.15 and peak < 0.3, "the eyes catch the light, faintly: %.2f" % peak)
	assert_true(alight * 0.05 <= 1.0, "a short glint: %.2f s" % (alight * 0.05))
	assert_true(wolf.glint_level() < 0.01, "not two steady dots")
	for i: int in range(20):
		director.step(0.05, _view(eye, at, true))
	assert_true(director.last_reason == MicletRules.LEAVE_LANTERN, "the raised lantern sends it off: %s" % director.last_reason)
	for i: int in range(60):
		if director.wolf != null:
			director.step(0.05, _view(eye, at, true))
			if director.wolf != null and wolf.left_s() > director.tuning.turn_s:
				assert_true(wolf.glint_level() < 0.05, "no eyes once its head is turned away (%.2f)" % wolf.glint_level())
	assert_null(director.wolf)
	assert_not_null(director.signs)
	assert_eq(director.signs.find_children("*", "Decal", true, false).size(), WolfSigns.PRINTS)


## The highest the eyes reach while a wolf is watched, with the light up or not.
func _glint_peak(lit: bool) -> float:
	_haunt(5, 2)
	var eye: Vector2 = Vector2(140.0, 200.0)
	var look: Vector2 = eye + Vector2(10.0, 0.0)
	var wolf: GreyWolf = director.place(Vector3(190.0, 0.0, 200.0), _view(eye, look, lit))
	director.set_physics_process(false)
	var peak: float = 0.0
	for i: int in range(80):
		director.step(0.05, _view(eye, look, lit))
		peak = maxf(peak, wolf.glint_level())
	return peak


func test_the_players_light_brightens_the_glint() -> void:
	var dark: float = _glint_peak(false)
	var lit: float = _glint_peak(true)
	assert_true(dark > 0.15 and lit > dark and lit < 0.4, "%.2f dark, %.2f lit" % [dark, lit])


func test_a_shot_sends_it_off() -> void:
	_haunt(5, 2)
	var eye: Vector2 = Vector2(140.0, 200.0)
	assert_true(_wait_for_wolf(eye, 0.3))
	var at: Vector2 = _flat(director.wolf.global_position)
	director.step(0.05, _view(eye, at))
	director._on_shot(&"proj_bolt", 40.0, 10.0)
	director.step(0.05, _view(eye, at))
	assert_eq(director.last_reason, MicletRules.LEAVE_SHOT)


func test_it_is_not_an_enemy() -> void:
	await make_world(4)
	Clock.reset_to_start()      # the yard holds the clock, which blocks the haunting
	Soul.debug_set_shadow(2)
	Game.state.miclet.opening_over = true
	var d: MicletDirector = MicletDirector.make(arena, player)
	d.ground = OpenGround.new()
	var deeds: Array[Deed] = []
	var on_deed: Callable = func(deed: Deed) -> void: deeds.append(deed)
	Bus.deed_committed.connect(on_deed)
	var actors: int = tree.get_nodes_in_group(&"combat_actor").size()
	var view: MicletView = d.player_view()
	var forward: Vector3 = -view.eye.basis.z
	var wolf: GreyWolf = d.place(player.global_position + Vector3(forward.x, 0.0, forward.z).normalized() * 50.0, view)
	await frames(90)
	assert_eq(d.wolf, wolf, "it stands")
	assert_true(wolf.get_groups().is_empty(), "%s" % [wolf.get_groups()])
	assert_eq(tree.get_nodes_in_group(&"combat_actor").size(), actors)
	assert_true(tree.get_nodes_in_group(WaveDirector.GROUP).is_empty())
	for kind: int in AttackCoordinator.Kind.values():
		assert_eq(AttackCoordinator.of(player).count(kind as AttackCoordinator.Kind), 0)
	assert_true(deeds.is_empty())
	Bus.deed_committed.disconnect(on_deed)
	var wave: WaveDirector = WaveDirector.start(arena, player, 1.0)
	await frames(3)
	assert_eq(d.last_reason, MicletRules.LEAVE_BLOCKED, "a night ambush sends it off")
	await frames(150)
	assert_null(d.wolf, "and it is not there")
	wave.queue_free()


## game-design.md 9.3: after a rite it stands before him, within seconds, whatever the night had planned.
func test_called_by_a_rite_it_stands_where_he_looks() -> void:
	for heading: float in [0.0, 1.9, -2.4] as Array[float]:
		_haunt(5, 2)
		Game.state.time.weather = Enums.Weather.STORM
		var eye: Vector2 = Vector2(0.0, 196.0)
		var view: MicletView = _view(eye, eye + Vector2.from_angle(heading) * 10.0)
		director.ask_to_stand(Vector3(0.0, 0.0, 196.0), 60.0, 0.5)
		var waited: float = 0.0
		while director.wolf == null and waited < 6.0:
			director.step(1.0 / 60.0, view)
			waited += 1.0 / 60.0
		assert_not_null(director.wolf, "within 6 s, looking %.1f" % heading)
		if director.wolf == null:
			return
		director.set_physics_process(false)
		var d: float = _flat(director.wolf.global_position).distance_to(eye)
		assert_true(d >= 35.0 and d <= 60.0, "%.0f m" % d)
		assert_true(view.bearing_to(director.wolf.global_position) <= deg_to_rad(50.0),
				"%.0f degrees off" % rad_to_deg(view.bearing_to(director.wolf.global_position)))
