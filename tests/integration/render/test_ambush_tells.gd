extends AiTestBase
## The visual twins of the ambush tells (studio/night/plan.md, part D): they are the game's own things, they stand on the ground,
## a straw man is never set where the player can see it happen, and nothing of a tell outlives its wave.


func _start(type_id: StringName, tell_scale: float) -> WaveDirector:
	player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	AmbushReveal.mark_all_seen()
	return WaveDirector.start(arena, player, tell_scale, type_id)


func _off_ground(d: WaveDirector, at: Vector3) -> float:
	var g: Vector3 = TellGround.ground_at(d, arena.get_world_3d().direct_space_state, at)
	return 0.0 if g == Vector3.INF else absf(at.y - g.y)


func _left_of_a_tell(d: WaveDirector) -> int:
	var n: int = 0
	for node: Node in d.find_children("*", "Node3D", true, false):
		if node is TellFigure or node is CritterBird:
			n += 1
	for node: Node in d.get_children():
		if node is TellLeaver:
			n += 1
	return n


## In the view the player has: the flat angle from where he looks, and nothing between but the mist.
func _in_view(d: WaveDirector, at: Vector3) -> bool:
	var eye: Vector3 = player.camera.global_position
	var to: Vector2 = Vector2(at.x - eye.x, at.z - eye.z)
	var basis: Basis = player.camera.global_transform.basis
	if absf(Vector2(-basis.z.x, -basis.z.z).angle_to(to)) > deg_to_rad(player.camera.fov) * 0.5:
		return false
	if d.mist.strength > 0.01 and to.length() > d.mist.visibility_m():
		return false
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at + Vector3.UP, Layers.WORLD | Layers.SIGHT)).is_empty()


func test_torches_are_carried_by_at_most_four_men_on_the_ground() -> void:
	for type_id: StringName in [WaveDirector.TYPE_BRIGANDS, WaveDirector.TYPE_MOB]:
		await make_world(31)
		var d: WaveDirector = _start(type_id, 1.0)
		var tell: TellTorches = d.tell as TellTorches
		assert_true(d.warmup.paths().has(PlayerLantern.TORCH_SCENE), "the torch is read ahead")
		# the bodies are read on a thread while the frames here run as fast as they can: wait for them, not for a moment of the tell
		await wait_for(func() -> bool: return tell.torches.all(func(t: TellTorches.Torch) -> bool: return t.light != null and t.light.light_energy > 0.2 or t.light != null and t.light.base_energy == 0.0), 3000)
		var men: int = 0
		var lamps: int = 0
		for t: TellTorches.Torch in tell.torches:
			assert_true(_off_ground(d, t.node.global_position) < 0.3, "%s: on the ground (%s)" % [type_id, str(t.node.global_position)])
			assert_not_null(t.light, "%s: a flame each" % type_id)
			if t.light != null and t.light.base_energy > 0.0:
				lamps += 1
				assert_false(t.light.shadow_enabled, "no shadow")
			if t.figure != null:
				men += 1
				assert_false(t.figure.is_in_group(&"combat_actor"))
				assert_true(t.light.light_energy > 0.2, "%s: lit" % type_id)
		assert_eq(men, mini(tell.torches.size(), TellKit.MAX_FIGURES), "%s: the men" % type_id)
		assert_true(lamps <= TellKit.MAX_FIGURES, "%s: %d lamps" % [type_id, lamps])
		d.dismiss()
		await frames(3)


func test_straw_men_are_never_set_in_view_and_all_stand_in_the_end() -> void:
	await make_world(32)
	var d: WaveDirector = _start(WaveDirector.TYPE_STRAW, 0.5)
	var tell: TellCrows = d.tell as TellCrows
	var posts: Array[Node3D] = tell.posts.duplicate()
	for p: Node3D in posts:
		assert_true(_off_ground(d, p.global_position) < 0.1, "a mark on the ground")
		assert_false(p.visible, "none at first")
	var stood: Dictionary[int, bool] = {}
	var seen_set: int = 0
	var ravens: int = 0
	var i: int = 0
	while d.phase == WaveDirector.Phase.TELL:
		player.set_look(float(i) * 0.02, 0.0)          # he looks round all the while
		i += 1
		await frames(1)
		ravens = maxi(ravens, tell.crows.filter(func(c: TellCrows.Crow) -> bool: return is_instance_valid(c.node) and c.bird != null).size())
		for k: int in range(posts.size()):
			if is_instance_valid(posts[k]) and posts[k].visible and not stood.has(k):
				stood[k] = true
				if _in_view(d, posts[k].global_position):
					seen_set += 1
	assert_true(ravens > 0, "ravens sat in the field")
	assert_eq(seen_set, 0, "none set before his eyes")
	assert_eq(stood.size(), posts.size(), "all of them stood by the end")
	d.dismiss()
	await frames(3)


func test_mounds_lie_on_the_ground_and_sink_after() -> void:
	await make_world(33)
	var d: WaveDirector = _start(WaveDirector.TYPE_REVIVED, 0.3)
	var mounds: Array[Node3D] = (d.tell as TellBell).mounds.duplicate()
	assert_true(mounds.size() > 0)
	for m: Node3D in mounds:
		assert_true(_off_ground(d, m.global_position) < 0.1, "on the ground")
	await wait_for(func() -> bool: return d.phase != WaveDirector.Phase.TELL, 1200)
	await frames(8 * 60)
	for m: Node3D in mounds:
		assert_false(is_instance_valid(m), "gone under after the tell")
	d.dismiss()
	await frames(3)


func test_nothing_of_a_tell_outlives_its_wave() -> void:
	for type_id: StringName in [WaveDirector.TYPE_BRIGANDS, WaveDirector.TYPE_STRAW, WaveDirector.TYPE_REVIVED, WaveDirector.TYPE_PENITENTS, WaveDirector.TYPE_SISTERS]:
		await make_world(34)
		var d: WaveDirector = _start(type_id, 0.2)
		await wait_for(func() -> bool: return d.pre_runner.progress() > 0.8, 1200)
		var before: int = d.get_child_count()
		assert_true(before > 0)
		d.tell.cleanup()
		await frames(3)
		assert_eq(_left_of_a_tell(d), 0, "%s: figures and birds are freed" % type_id)
		assert_eq(d.tell.visible_marks(), 0, "%s: nothing shows" % type_id)
		d.dismiss()
		await frames(3)
