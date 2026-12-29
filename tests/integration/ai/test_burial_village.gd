extends TestCase
## The graves dug by day (studio/village/plan-graves.md), with the village's people on the flat stand-in ground: the diggers in
## their own bodies and what becomes of the morning when something goes wrong.

const CHURCH: Vector3 = Vector3(0.0, 0.0, -38.0)

var _tree: SceneTree
var _port: SubViewport
var _stage: Node3D
var _village: VillageDirector
var _burial: BurialDirector
var _eye: Node3D
var _camera: Camera3D


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)


func after_each() -> void:
	Engine.time_scale = 1.0
	BurialRules.forced = -1
	BurialRules.forced_hour = -1.0
	BurialRules.forced_count = 0
	BurialRules.forced_plot = -1
	_free()
	PitCuts.set_open([] as Array[PitCuts.Cut])
	Game.new_game(1)
	await _frames(3)


func _free() -> void:
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null


## Waits, the clock running fast, until `n` diggers are at work (they walk there where the stand-in player could see them come).
func _until_held(n: int) -> void:
	Engine.time_scale = 4.0
	for i: int in range(1500):
		if _burial.crew.held_count() >= n:
			break
		await _tree.physics_frame
	Engine.time_scale = 1.0
	assert_eq(_burial.crew.held_count(), n, "diggers at work")


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


## `dead` of the player's on each day before the one that begins; the clock is at `hour` of the morning after.
func _killed(dead: Array[int]) -> void:
	var v: ValleyState = Game.state.valley
	for n: int in dead:
		for k: int in range(n):
			BurialRules.count_death(v.burial_days, v.burial_counts, Clock.day(), BurialRules.Kind.VILLAGER)
			BurialRules.record(v.burial_days, Clock.day(), BurialRules.Kind.VILLAGER)
		Game.state.time.day += 1


func _make(hour: float) -> void:
	Clock.set_hour(hour)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_port.size = Vector2i(640, 360)
	_tree.root.add_child(_port)
	_stage = Node3D.new()
	_port.add_child(_stage)
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(600.0, 2.0, 600.0)
	shape.shape = box
	shape.position.y = -1.0
	floor_body.add_child(shape)
	_stage.add_child(floor_body)
	var places: Dictionary[StringName, PlaceDef] = VillageFixture.places()
	VillageFixture.doors(_stage, places)
	_eye = Node3D.new()
	_stage.add_child(_eye)
	_eye.global_position = Vector3(0.0, 1.6, 62.0)      # too far to see the church: a load sets all at once
	_village = VillageDirector.new()
	_village.places_override = places
	_village.player = _eye
	_stage.add_child(_village)
	await _frames(30)
	_begin()


## A burial director as after a load: everything set at once.
func _begin() -> void:
	var church: Node3D = Node3D.new()
	church.position = CHURCH
	_stage.add_child(church)
	_burial = BurialDirector.new()
	_burial.ground_from_field = false
	church.add_child(_burial)
	_burial.refresh(false)


func _to(hour: float, frames: int = 90) -> void:
	Clock.set_hour(hour)
	await _frames(frames)


func _digger_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for d: BurialCrew.Digger in _burial.crew.diggers:
		out.append(d.id)
	return out


func _kill_digger(i: int) -> void:
	var d: BurialCrew.Digger = _burial.crew.diggers[i]
	if d.held:
		d.body.die(null)
	else:
		Game.kill_npc(d.id, &"test", 0)


func _done(plots: int, common: int, what: String) -> void:
	assert_false(_burial.active, "%s: all over" % what)
	assert_eq(_burial.crosses_shown, plots, "%s: crosses" % what)
	var lying: int = 0 if _burial.common == null else _burial.common.get(&"dead")
	assert_eq(lying, common, "%s: in the common grave" % what)


func test_a_load_at_any_hour_of_the_morning() -> void:
	_killed([3])
	await _make(5.2)
	var t: BurialTuning = BurialRules.tuning()
	for h: float in [5.2, 6.6, 7.5, 8.7, 9.2, 9.7, 10.4, 10.9, 11.4]:
		_free()
		await _make(h)                                    # as a load: the village and the morning made anew
		await _frames(200)
		assert_true(_burial.active, "%.1f" % h)
		assert_almost(_burial.depth, BurialRules.pit_depth(0, h), 0.001, "%.1f depth" % h)
		assert_true(_burial.fill >= BurialRules.pit_fill(h) - 0.02 and _burial.fill <= BurialRules.pit_fill(Clock.now_hours()) + 0.02, "%.1f fill %.2f" % [h, _burial.fill])
		assert_eq(_burial.own_down, h >= t.lowered_hour, "%.1f lowered" % h)
		assert_eq(_burial.common_in, BurialRules.common_dead(_burial.facts, h), "%.1f common" % h)
		assert_eq(_burial.crew.diggers.size(), 2, "%.1f two diggers" % h)
		for d: BurialCrew.Digger in _burial.crew.diggers:     # at the grave, or walking up where the stand-in can see them
			assert_true(d.held or _village.is_summoned(d.id), "%.1f %s sent for" % [h, d.id])
		assert_eq(_burial.mourners.size() > 0, h >= 9.5 and h < t.mourners_leave_hour, "%.1f mourners" % h)
	_free()
	await _make(11.7)
	await _frames(20)
	_done(1, 2, "11.7")


func test_the_clock_jumps_by_the_console_or_sleep() -> void:
	_killed([2])
	await _make(5.2)
	await _to(10.0)
	assert_almost(_burial.depth, 1.0, 0.001, "jumped: dug")
	assert_true(_burial.own_down, "jumped: lowered")
	await _to(12.5)
	_done(1, 1, "slept through")
	var out: Array[String] = DebugCommands.new().run("burial now 7.5 5 9")
	assert_eq(out.size(), 1, str(out))
	assert_eq(BurialRules.forced_plot, 8, str(out))
	_burial.refresh(false)
	await _frames(30)
	assert_true(_burial.active, "forced: on")
	assert_almost(_burial.hour(), 7.5)
	assert_eq(_burial.facts.count, 5)
	assert_eq(_burial.grave_index(), 8)
	assert_true(_burial.depth > 0.0 and _burial.depth < 1.0, "%.2f" % _burial.depth)
	DebugCommands.new().run("burial auto")


func test_a_digger_killed_is_replaced_once() -> void:
	_killed([1])
	await _make(7.5)
	await _until_held(2)
	var first: Array[StringName] = _digger_ids()
	_kill_digger(0)
	await _frames(40)
	assert_eq(_burial.crew.diggers.size(), 2, "one more is sent for")
	assert_false(_digger_ids().has(first[0]))
	assert_true(_burial.crew.replaced)
	await _until_held(2)                            # the new one walks up
	_kill_digger(0)
	await _frames(40)
	assert_eq(_burial.crew.diggers.size(), 1, "only once")
	await _to(12.0)
	_done(1, 0, "with one digger lost twice")


func test_both_diggers_killed_leave_the_rest_to_be_done_unseen() -> void:
	_killed([3])
	await _make(7.5)
	await _frames(40)
	for k: int in range(3):
		if _burial.crew.diggers.is_empty():
			break
		_kill_digger(0)
		await _frames(20)
		await _to(7.6 + 0.1 * float(k), 40)
	await _to(8.0, 60)
	assert_true(_burial.crew.diggers.size() <= 1, "%s" % [_digger_ids()])
	while not _burial.crew.diggers.is_empty():
		_kill_digger(0)
		await _frames(20)
	await _to(12.0)
	_done(1, 2, "no diggers left")


func test_struck_at_the_grave_they_all_run_and_one_is_replaced() -> void:
	_killed([1])
	await _make(9.7)
	await _frames(60)
	assert_true(_burial.mourners.size() > 2, "%d" % _burial.mourners.size())
	var mourners: Array[CombatActor] = _burial.mourners.duplicate()
	var first: Array[StringName] = _digger_ids()
	Bus.actor_damaged.emit(mourners[0].actor_id, HitResult.new())
	assert_true(_burial.fled)
	for a: CombatActor in mourners:
		assert_false(a.staged, "let go and running")
	await _frames(30)
	for id: StringName in _digger_ids():
		assert_false(first.has(id), "those who ran do not come back")
	assert_true(_burial.crew.diggers.size() <= 1)
	await _to(12.0)
	_done(1, 0, "fled")


func test_a_mourner_dies_at_the_burial() -> void:
	_killed([1])
	await _make(9.7)
	await _frames(60)
	assert_true(_burial.mourners.size() > 0)
	_burial.mourners[0].die(null)
	await _frames(60)
	assert_true(_burial.fled, "the others run")
	await _to(12.0)
	_done(1, 0, "a death at the grave")


func test_no_men_left_the_women_dig_and_nobody_left_nobody() -> void:
	_killed([1])
	for id: StringName in _everybody():
		if VillageLooks.load_default().sex_of(id) == "m":
			Game.kill_npc(id, &"test", 0)
	await _make(7.5)
	await _frames(60)
	assert_eq(_burial.crew.diggers.size(), 2)
	for id: StringName in _digger_ids():
		assert_eq(_village.looks.sex_of(id), "f", "%s" % id)
		assert_true(_village.is_grown(id), "no child digs")
	_burial.get_parent().free()
	for id: StringName in _village.people():
		Game.kill_npc(id, &"test", 0)
	Clock.set_hour(7.5)
	_begin()
	await _frames(60)
	assert_eq(_burial.crew.diggers.size(), 0)
	await _to(9.8)
	assert_eq(_burial.mourners.size(), 0, "nobody stands there")
	await _to(12.0)
	_done(1, 0, "nobody left")


func _everybody() -> Array[StringName]:
	var out: Array[StringName] = []
	var village: VillageDirector = VillageDirector.new()
	_tree.root.add_child(village)
	out = village.people()
	village.free()
	return out


func test_an_ambush_in_the_middle_of_the_morning() -> void:
	_killed([1])
	await _make(7.5)
	await _frames(40)
	var wave: WaveDirector = WaveDirector.new()
	wave.process_mode = Node.PROCESS_MODE_DISABLED
	_stage.add_child(wave)
	wave.add_to_group(WaveDirector.GROUP)
	wave.phase = WaveDirector.Phase.FIGHT
	await _frames(40)
	assert_eq(_burial.crew.held_count(), 0, "nothing runs during an ambush")
	wave.phase = WaveDirector.Phase.IDLE
	await _until_held(2)                            # back at work
	assert_true(BurialRules.tuning().end_hour < 12.0, "all over before the Regola's day has its noon")


func test_a_burial_on_two_days_in_a_row() -> void:
	_killed([1])
	await _make(9.7)
	await _frames(30)
	assert_eq(_burial.grave_index(), 0)
	BurialRules.count_death(Game.state.valley.burial_days, Game.state.valley.burial_counts, Clock.day(), BurialRules.Kind.VILLAGER)
	BurialRules.record(Game.state.valley.burial_days, Clock.day(), BurialRules.Kind.VILLAGER)
	await _to(12.0)
	_done(1, 0, "the first")
	Game.state.time.day += 1
	await _to(7.5)
	assert_true(_burial.active)
	assert_eq(_burial.grave_index(), 1)
	await _until_held(2)
	await _to(12.0)
	_done(2, 0, "the second")


func test_eight_dead_in_one_day() -> void:
	_killed([8])
	await _make(10.9)
	await _frames(30)
	assert_eq(_burial.facts.extras, 7)
	var bodies: int = 0
	for c: Node in _burial.get_node("Dead").get_children():
		bodies += 1 if c is WrappedDead else 0
	assert_true(bodies <= 1 + BurialRules.tuning().watched_common, "%d wrapped" % bodies)
	await _to(12.0)
	_done(1, 7, "eight")


func test_all_sixteen_graves_full() -> void:
	var sixteen: Array[int] = []
	for i: int in range(16):
		sixteen.append(1)
	_killed(sixteen)
	_killed([2])
	await _make(7.5)
	await _frames(60)
	assert_eq(_burial.grave_index(), -1)
	assert_eq(_burial.facts.extras, 2)
	assert_eq(_burial.crew.held_count(), 2)
	assert_null(_burial.pit, "no grave of its own")
	await _to(12.0)
	_done(16, 2, "full")


func test_the_player_away_all_morning() -> void:
	_killed([2])
	await _make(5.2)
	var away: Node3D = Node3D.new()
	away.add_to_group(GroupNames.PLAYER)
	_stage.add_child(away)
	away.global_position = Vector3(0.0, 0.0, 600.0)
	for h: float in [6.6, 8.7, 9.7, 10.4, 10.9]:
		await _to(h, 30)
		assert_eq(_burial.crew.held_count(), 0, "nobody is held far off")
		assert_eq(_burial.mourners.size(), 0)
	await _to(12.0)
	_done(1, 1, "away")


func test_the_ground_is_not_opened_under_the_player_and_beside_them_the_work_goes_on() -> void:
	_killed([1])
	var v: ValleyState = Game.state.valley
	Game.state.time.day -= 1
	for i: int in range(3):                             # a grave that is dug today, not an old one
		BurialRules.record(v.burial_days, Clock.day() - 5 + i, BurialRules.Kind.OTHER)
	Game.state.time.day += 1
	await _make(5.0)
	assert_eq(_burial.grave_index(), 3)
	var site: BurialRules.Site = BurialRules.site(3)
	var at: Vector3 = CHURCH + Vector3(site.at.x, 0.0, site.at.y)
	var player: Node3D = Node3D.new()
	player.add_to_group(GroupNames.PLAYER)
	_stage.add_child(player)
	player.global_position = at
	_camera = Camera3D.new()
	_stage.add_child(_camera)
	_camera.global_position = at + Vector3(4.0, 2.5, 4.0)
	_camera.look_at(at)
	_camera.make_current()
	_burial.get_parent().free()
	Clock.set_hour(5.0)
	var church: Node3D = Node3D.new()
	church.position = CHURCH
	_stage.add_child(church)
	_burial = BurialDirector.new()
	_burial.ground_from_field = false
	church.add_child(_burial)
	Engine.time_scale = 4.0
	while Clock.now_hours() < 8.0:
		await _tree.physics_frame
	assert_eq(_burial.depth, 0.0, "somebody stands where the pit is to be")
	player.global_position = at + Vector3(4.0, 0.0, 4.0)
	var depth: float = _burial.depth
	var fill: float = 0.0
	var jumps: Array[String] = []
	while Clock.now_hours() < 11.7:
		await _tree.physics_frame
		if _burial.depth - depth > BurialDirector.THROW_DEPTH + 0.001:
			jumps.append("depth %.2f>%.2f at %.2f" % [depth, _burial.depth, Clock.now_hours()])
		if _burial.fill - fill > BurialDirector.THROW_FILL + 0.001:
			jumps.append("fill %.2f>%.2f at %.2f" % [fill, _burial.fill, Clock.now_hours()])
		depth = _burial.depth
		fill = _burial.fill
	Engine.time_scale = 1.0
	assert_true(jumps.is_empty(), "nothing jumps while it is looked at: %s" % str(jumps))
	assert_almost(depth, 1.0, 0.001, "dug out")
	assert_almost(fill, 1.0, 0.001, "and filled")
	assert_eq(_burial.crosses_shown, 4, "its cross")


func test_the_open_ground_closes_as_before() -> void:
	var material: ShaderMaterial = GroundMaterials.all()[0]
	var before: Shader = material.shader
	var cut: PitCuts.Cut = PitCuts.Cut.new()
	cut.rect = Rect2(-0.55, -1.15, 1.1, 2.3)
	PitCuts.set_open([cut] as Array[PitCuts.Cut])
	assert_ne(material.shader, before, "cut while open")
	assert_eq(PitCuts.open_rects.size(), 1)
	PitCuts.set_open([] as Array[PitCuts.Cut])
	assert_eq(material.shader, before, "as before")
	assert_eq(PitCuts.open_rects.size(), 0)


func test_no_way_of_the_village_leads_over_a_grave() -> void:
	var routes: VillageRoutes = load(VillageRoutes.PATH) as VillageRoutes
	var church: Vector2 = Vector2(CHURCH.x, CHURCH.z)
	var rects: Array[Rect2] = []
	var sites: Array[BurialRules.Site] = [BurialRules.common_site()]
	for i: int in range(BurialRules.tuning().plots):
		sites.append(BurialRules.site(i))
	for i: int in range(sites.size()):
		var s: BurialRules.Site = sites[i]
		var own: Rect2 = Rect2(-2.29, -1.14, 4.58, 2.28) if i == 0 else Rect2(-0.55, -1.15, 1.1, 2.3)
		rects.append(PitCuts.world_rect(Transform3D(Basis(Vector3.UP, s.yaw), Vector3(church.x + s.at.x, 0.0, church.y + s.at.y)), own))
	var over: Array[String] = []
	for key: String in routes.paths:
		var path: PackedVector3Array = routes.paths[key]
		for k: int in range(1, path.size()):
			for r: Rect2 in rects:
				if BurialRules.crosses_rect(Vector2(path[k - 1].x, path[k - 1].z), Vector2(path[k].x, path[k].z), r):
					over.append("%s %s" % [key, r.position])
	assert_true(over.is_empty(), str(over.slice(0, 6)))


func test_two_with_a_bier_can_walk_to_every_grave() -> void:
	var slice: VillageSlice = VillageSlice.build(_tree.root, 12.0, Vector2(0.0, -20.0))
	await slice.settle()
	await _frames(30)
	var map: RID = slice.world.get_world_3d().navigation_map
	var church: Vector3 = Vector3(CHURCH.x, HeightField.shared().height_at(CHURCH.x, CHURCH.z), CHURCH.z)
	var t: BurialTuning = BurialRules.tuning()
	var goals: Dictionary[String, Vector2] = {}
	var c: BurialRules.Site = BurialRules.common_site()
	goals["the bier"] = c.to_yard(BurialDirector.BIER_LOCAL)
	goals["the swing"] = c.to_yard(Vector2(0.0, 1.65))
	for i: int in range(t.plots):
		var s: BurialRules.Site = BurialRules.site(i)
		goals["grave %d" % (i + 1)] = s.to_yard(BurialCrew.REST_A)
	var from: Vector3 = Vector3(0.0, 0.0, -28.0)                       # the church door
	from.y = HeightField.shared().height_at(from.x, from.z)
	var lost: Array[String] = []
	for what: String in goals:
		var to: Vector3 = Vector3(church.x + goals[what].x, 0.0, church.z + goals[what].y)
		to.y = HeightField.shared().height_at(to.x, to.z)
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, from, to, true)
		var short_m: float = INF if path.is_empty() else Vector2(path[-1].x - to.x, path[-1].z - to.z).length()
		if short_m > 0.6:
			lost.append("%s %.2f m" % [what, short_m])
	assert_true(lost.is_empty(), str(lost))
	slice.queue_free()
	await _frames(5)
