extends AiTestBase
## The five repairs after the review of the children and the film bodies: what a grown death costs, no folded arms on a light
## body either, the detailed-body limit with a turning camera, a little one's steady gait, and the turn of a mourner's head.

const SPOT: Vector2 = Vector2(5.0, 9.0)
const DEATH_REBUILDS_MOST: int = 6         # the most children one house (and who it takes in) holds
const DEATH_MOST_USEC: int = 25000         # a slow machine's margin; a rebuild of all took over 50 000
const HOODED_MAX: float = 25.0
const BARE_MAX: float = 35.0
const SET_OUT_S: float = 10.0              # the clock is set this long before a child's way begins

var _slice: VillageSlice


func before_each() -> void:
	tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)


func after_each() -> void:
	if _slice != null:
		_slice.queue_free()
		_slice = null
		await frames(5)
		Game.new_game(1)
	super.after_each()


func _village(hour: float) -> VillageDirector:
	_slice = VillageSlice.build(tree.root, hour, SPOT)
	await _slice.settle()
	await frames(100)
	return _slice.director


func _days(d: VillageDirector) -> Dictionary[StringName, String]:
	var out: Dictionary[StringName, String] = {}
	for p: VillageDirector.Person in d.children.kids:
		if p.dead:
			continue
		var text: String = "%s %s %.3f %s" % [d.parent_of(p.id), p.home, p.speed, p.runs]
		for leg: ScheduleRules.Leg in p.day:
			text += " %s>%s %.2f %.2f" % [leg.from_place, leg.to_place, leg.depart_s, leg.travel_s]
		out[p.id] = text
	return out


func test_a_grown_death_rebuilds_only_who_lost_somebody_and_as_a_full_rebuild_would() -> void:
	var d: VillageDirector = VillageDirector.new()
	tree.root.add_child(d)
	var took: Array[int] = []
	var most_built: int = 0
	var all_built: int = 0
	var victims: Array[StringName] = []
	for p: VillageDirector.Person in d._people:
		if not p.child and victims.size() < 16:
			victims.append(p.id)
	for child: VillageDirector.Person in d.children.kids:            # and every parent of the first moment
		var parent: StringName = d.parent_of(child.id)
		if parent != &"" and not victims.has(parent):
			victims.append(parent)
	for id: StringName in victims:
		var built: int = d.children.days_built
		var t: int = Time.get_ticks_usec()
		Game.kill_npc(id, &"player", 0)
		took.append(Time.get_ticks_usec() - t)
		most_built = maxi(most_built, d.children.days_built - built)
		all_built += d.children.days_built - built
	took.sort()
	var kept: Dictionary[StringName, String] = _days(d)
	d.children._built_for.clear()
	d.children._scores.clear()
	d.children._grown_from.clear()
	d.children.refresh()
	var anew: Dictionary[StringName, String] = _days(d)
	for id: StringName in anew:
		assert_eq(kept[id], anew[id], "%s: as a rebuild of all" % id)
	print("[REPAIR] %d grown deaths: median %d us, worst %d us, %d days built, at most %d at one" % [victims.size(),
			took[took.size() / 2], took[took.size() - 1], all_built, most_built])
	assert_true(all_built > 0, "some days are built anew")
	assert_true(most_built <= DEATH_REBUILDS_MOST, "%d days at one death" % most_built)
	assert_true(took[took.size() / 2] < DEATH_MOST_USEC, "median %d us" % took[took.size() / 2])
	d.free()


func test_no_folded_arms_on_light_or_full_bodies() -> void:
	var d: VillageDirector = await _village(9.5)
	var asked_light: int = 0
	var seen: Dictionary[bool, int] = {false: 0, true: 0}
	var folded: Array[String] = []
	for hour: float in [9.5, 10.5, 18.5]:
		Clock.set_hour(hour)
		for i: int in range(900):
			await tree.physics_frame
			if i % 10 != 0:
				continue
			for p: VillageDirector.Person in d._people:
				if d.body_of(p.id) == null or p.body.animator == null or not VillageDirector.NO_FOLDED_ARMS.has(p.wear.body):
					continue
				seen[p.light] += 1
				asked_light += 1 if p.light else 0
				if p.brain.acts.has(&"act_arms") or p.body.animator.current == &"Idle_FoldArms":
					folded.append("%s light=%s h%.1f" % [p.id, p.light, hour])
	print("[REPAIR] folded arms: %d of %d light and %d full looks" % [folded.size(), seen[true], seen[false]])
	assert_true(seen[true] > 0 and seen[false] > 0, "both kinds were looked at")
	assert_eq(folded.size(), 0, ", ".join(folded.slice(0, 5)))


func test_a_turning_camera_never_shows_more_than_the_limit_and_nothing_flickers() -> void:
	var limit: int = BodyDistanceTuning.load_default().max_detailed
	var check_frames: int = ceili(BodyDistanceTuning.load_default().check_s * 60.0)
	var stage: Node3D = Node3D.new()
	tree.root.add_child(stage)
	var cam: Camera3D = Camera3D.new()
	stage.add_child(cam)
	cam.make_current()
	cam.global_position = Vector3(0.0, 100.0, 0.0)
	var meshes: Array[MeshInstance3D] = []
	var detailed: Mesh = null
	for i: int in range(40):
		var host: Node3D = Node3D.new()
		stage.add_child(host)
		var a: float = TAU * float(i) / 40.0
		host.global_position = cam.global_position + Vector3(sin(a), 0.0, cos(a)) * (2.5 + 0.05 * i)
		host.add_child((load("res://assets/forged/characters/en_villager_film/en_villager_film.glb") as PackedScene).instantiate())
		var mesh: MeshInstance3D = host.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		meshes.append(mesh)
		if detailed == null:
			detailed = mesh.mesh
		BodyDistance.mount(host, host)
	var most: int = 0
	var late_swaps: int = 0
	var was: Array[bool] = []
	was.resize(meshes.size())
	for turn: int in range(8):
		cam.rotation.y = PI * turn
		for i: int in range(60):
			await tree.process_frame
			var n: int = 0
			for k: int in range(meshes.size()):
				var now: bool = meshes[k].mesh == detailed
				n += 1 if now else 0
				if i > check_frames * 3 and now != was[k]:
					late_swaps += 1
				was[k] = now
			most = maxi(most, n)
		var shown: int = 0
		for m: MeshInstance3D in meshes:
			shown += 1 if m.mesh == detailed else 0
		assert_eq(shown, limit, "turn %d: the places are filled" % turn)
	print("[REPAIR] turning camera: most detailed %d, swaps once settled %d" % [most, late_swaps])
	assert_true(most <= limit, "%d detailed at once" % most)
	assert_eq(late_swaps, 0, "nothing goes back and forth")
	stage.queue_free()
	await frames(2)


func test_a_little_one_beside_a_parent_keeps_one_gait_and_slides_no_foot() -> void:
	var d: VillageDirector = await _village(6.8)
	var ids: Array[StringName] = [&"amb_69", &"amb_61"]
	var was: Dictionary[StringName, StringName] = {}
	var swaps: Dictionary[StringName, int] = {}
	var walked: Dictionary[StringName, int] = {}
	var over: Dictionary[StringName, int] = {}
	for led: StringName in ids:                                      # each on their own ways, the player near by
		var starts: Array[float] = []
		for leg: ScheduleRules.Leg in d._person(led).day:
			if leg.travel_s > 10.0:
				starts.append(fposmod(Clock.tuning.day_phase_start_hour + leg.depart_s / Clock.tuning.cycle_real_s * 24.0, 24.0))
		for hour: float in starts:
			Clock.set_hour(fposmod(hour - SET_OUT_S / Clock.tuning.cycle_real_s * 24.0, 24.0))      # where they belong before they set out
			for i: int in range(1800):
				if i % 60 == 0 and i < 1200:
					d.player.global_position = d.position_of(led) + Vector3(6.0, 0.5, 0.0)
				await tree.physics_frame
				var p: VillageDirector.Person = d._person(led)
				if d.body_of(led) == null or p.body.animator == null or p.light:
					was[led] = &""
					continue
				var now: StringName = p.body.animator.current
				if now != &"Villager_Walk_Rec" and now != &"Villager_Run_Rec":
					was[led] = &""
					continue
				walked[led] = walked.get(led, 0) + 1
				if was.get(led, &"") != &"" and was[led] != now:
					swaps[led] = swaps.get(led, 0) + 1
				was[led] = now
				var s: float = p.body.horizontal_speed()       # feet slide where the clip is 10 % off the ground (walk: at its fastest; run: as it is played)
				if (now == &"Villager_Walk_Rec" and s > p.arch.walk_speed * VillageChildren.WALK_RATE_MAX * 1.1) \
						or (now == &"Villager_Run_Rec" and s > 0.3 and s < p.arch.run_speed * p.body.stride * p.body.legs * p.body.animator.speed * 0.9):
					over[led] = over.get(led, 0) + 1
	for id: StringName in ids:
		print("[REPAIR] %s: %d ticks moving, %d walk/run swaps, %d over the clip's rate" % [id, walked.get(id, 0), swaps.get(id, 0), over.get(id, 0)])
		var moving: int = walked.get(id, 0)
		var changed: int = swaps.get(id, 0)
		var slid: int = over.get(id, 0)
		assert_true(moving > 100, "%s was seen on the way" % id)
		assert_true(changed * 200 <= moving, "%s: %d swaps in %d ticks" % [id, changed, moving])
		assert_true(slid * 50 <= moving, "%s slides for %d of %d ticks" % [id, slid, moving])


func test_a_mourner_turns_the_head_by_the_body_worn() -> void:
	for body: int in range(BurialRules.BODY_COUNT):
		assert_almost(BurialRules.head_yaw_deg(90.0, body, &"en_folk_keeper"), HOODED_MAX)
		assert_almost(BurialRules.head_yaw_deg(90.0, body, &"en_villager_film"), BARE_MAX)
	assert_almost(BurialRules.spine_yaw_deg(40.0, 0, &"en_folk_keeper"), 15.0)
	var d: VillageDirector = await _village(9.6)        # after Mass: they walk up to the grave
	var burial: BurialDirector = tree.get_first_node_in_group(BurialDirector.GROUP) as BurialDirector
	assert_not_null(burial, "the village has its burial")
	if burial == null:
		return
	BurialRules.forced = 1
	Engine.time_scale = 4.0
	for i: int in range(900):
		if burial.mourners.size() >= 3:
			break
		await frames(1)
	Engine.time_scale = 1.0
	var checked: int = 0
	for i: int in range(burial.mourners.size()):
		var model: String = burial.mourners[i].model_root.scene_file_path.get_file()
		if burial._plan[i].worn != &"":
			checked += 1
			assert_eq(model, "%s.glb" % burial._plan[i].worn, "the body the rule reads is the one worn")
	BurialRules.forced = -1
	print("[REPAIR] %d mourners in village bodies of %d, director %s" % [checked, burial.mourners.size(), d != null])
	assert_true(checked > 0, "mourners in village bodies")
