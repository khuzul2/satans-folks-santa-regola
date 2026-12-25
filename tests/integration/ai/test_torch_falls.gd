extends AiTestBase
## P3-46: a torch carrier who loses the left hand lets the torch fall: it burns on the ground for a while and does not hang where the hand was.

const WHERE: Vector3 = Vector3(0.0, 0.05, -9.0)
const LOW_M: float = 0.45           # a torch lying on the ground has its flame below this


func _carrier(id: StringName = &"en_brigand") -> CombatActor:
	var a: CombatActor = spawn(id, WHERE)
	a.staged = true                                     # it stands still: only the body is looked at
	await frames(20)
	return a


func _cutter(a: CombatActor) -> Dismemberment:
	return a.get_node("Dismemberment") as Dismemberment


func _fallen() -> Array[DroppedLight]:
	var out: Array[DroppedLight] = []
	for n: Node in arena.get_children():
		var d: DroppedLight = n as DroppedLight
		if d != null and not d.is_queued_for_deletion():
			out.append(d)
	return out


func _lies_burning(flame: OmniLight3D, tag: String) -> void:
	assert_true(is_instance_valid(flame), tag + "the light is still there")
	if not is_instance_valid(flame):
		return
	assert_true(flame.is_visible_in_tree() and flame.light_energy > 0.5, tag + "it burns")
	assert_true(flame.global_position.y < LOW_M, tag + "the flame lies on the ground, %.2f m up" % flame.global_position.y)


func test_the_torch_of_a_cut_arm_reaches_the_ground() -> void:
	for segment: int in [DismemberRules.ARM_UP_L, DismemberRules.ARM_LO_L, DismemberRules.HAND_L]:
		await make_world(51)
		var a: CombatActor = await _carrier()
		var flame: OmniLight3D = a.torch_light
		var drawn: Vector3 = (a.skeleton.get_node("TorchMount").get_child(0) as Node3D).global_position
		var reach: float = flame.omni_range
		var cut: bool = _cutter(a).sever(segment)
		if not cut:
			assert_eq(segment, DismemberRules.HAND_L, "only a mesh without a hand segment refuses")
			continue
		assert_null(a.torch_light, "segment %d: he has none now" % segment)
		assert_eq(_fallen().size(), 1, "segment %d: one torch falls" % segment)
		if _fallen().is_empty():
			return
		var torch: DroppedLight = _fallen()[0]
		assert_true(torch.global_position.distance_to(drawn) < 0.01, "segment %d: it starts where it was drawn, %.3f off" % [segment, torch.global_position.distance_to(drawn)])
		assert_null(torch.interactable, "not to be picked up")
		assert_false(flame.is_in_group(GroupNames.LAMP), "no lamp: the shades do not mind it, as before")
		assert_false(flame.shadow_enabled)
		assert_almost(flame.omni_range, reach, 0.001, "the same light as in the hand")
		await frames(150)
		_lies_burning(flame, "segment %d: " % segment)


## The exact cuts of another branch set the mask and emit `severed` at the blow, with no `sever` and no `cutting`.
func test_the_signal_alone_drops_it_and_a_second_call_does_nothing() -> void:
	await make_world(52)
	var a: CombatActor = await _carrier(&"en_zealot")
	var flame: OmniLight3D = a.torch_light
	var cutter: Dismemberment = _cutter(a)
	cutter.severed_mask |= DismemberRules.chain_mask(DismemberRules.ARM_UP_L)
	cutter.severed.emit(DismemberRules.ARM_UP_L)
	assert_eq(_fallen().size(), 1, "one torch")
	assert_null(a.drop_torch(), "a second call does nothing")
	cutter.severed.emit(DismemberRules.ARM_UP_L)
	await frames(150)
	assert_eq(_fallen().size(), 1, "still one")
	_lies_burning(flame, "")


func test_called_from_outside_on_a_whole_arm_the_hand_lets_the_arm_down() -> void:
	await make_world(53)
	var a: CombatActor = await _carrier()
	assert_not_null(a.drop_torch())
	assert_null(a.drop_torch())
	await frames(60)
	assert_false(a.torch_grip.holding, "nothing holds the arm up")
	assert_eq(_fallen().size(), 1)


func test_bodies_with_no_torch_and_freed_parts_are_safe() -> void:
	await make_world(54)
	var man: CombatActor = spawn(&"en_villager", WHERE)
	await frames(5)
	assert_null(man.drop_torch(), "no torch")
	assert_true(_cutter(man).sever(DismemberRules.ARM_LO_L))
	var a: CombatActor = await _carrier()
	a.torch_grip.mount.free()                             # gone already, whoever took it
	assert_null(a.drop_torch())
	assert_null(a.torch_light)
	assert_null(a.drop_torch())
	assert_true(_cutter(a).sever(DismemberRules.ARM_LO_L))
	await frames(5)
	assert_eq(_fallen().size(), 0)


func test_a_cut_on_a_dead_body_drops_it() -> void:
	await make_world(55)
	var a: CombatActor = await _carrier()
	var flame: OmniLight3D = a.torch_light
	a.die(null)
	await frames(90)
	assert_eq(_fallen().size(), 0, "a death alone leaves it in the hand")
	assert_true(a.torch_light == flame and flame.get_parent() == a.torch_grip.mount)
	assert_true(_cutter(a).sever(DismemberRules.ARM_LO_L))
	assert_eq(_fallen().size(), 1)
	await frames(150)
	_lies_burning(flame, "dead: ")


func test_a_cut_that_kills_drops_it() -> void:
	await make_world(56)
	var a: CombatActor = await _carrier()
	var flame: OmniLight3D = a.torch_light
	blow(a, hit_info(500.0, 0.0, Enums.BodyPart.ARM_L, Enums.MoveKind.HEAVY, Enums.TAG_SLASH, true))
	assert_true(a.is_dead(), "killed")
	assert_true(_cutter(a).severed_mask != 0, "and cut")
	assert_eq(_fallen().size(), 1)
	await frames(150)
	_lies_burning(flame, "killed: ")


func test_the_other_arm_keeps_the_torch() -> void:
	for segment: int in [DismemberRules.ARM_UP_R, DismemberRules.ARM_LO_R]:
		await make_world(57)
		var a: CombatActor = await _carrier()
		var flame: OmniLight3D = a.torch_light
		assert_true(_cutter(a).sever(segment))
		await frames(30)
		assert_true(a.torch_light == flame and flame.get_parent() == a.torch_grip.mount, "segment %d: still in the hand" % segment)
		assert_true(a.torch_grip.holding)
		assert_eq(_fallen().size(), 0)


func test_the_fallen_torch_burns_out_and_lights_nothing() -> void:
	await make_world(58)
	var a: CombatActor = await _carrier()
	var arch: ArchetypeDef = a.archetype.duplicate() as ArchetypeDef
	arch.torch_fallen_burn_s = 2.0
	a.archetype = arch
	var straw: Node3D = Node3D.new()
	straw.add_to_group(FireArea.GROUP_FLAMMABLE)
	arena.add_child(straw)
	straw.global_position = WHERE
	var torch: DroppedLight = a.drop_torch()
	await frames(90)
	assert_true(torch.lit, "burning")
	assert_eq(tree.get_nodes_in_group(FireArea.GROUP_FIRE).size(), 0, "no fire from a foe's torch")
	await frames(60)
	assert_false(torch.lit, "burnt out")
	assert_eq(torch.out_reason, DroppedLight.REASON_BURNT_OUT)
	assert_false(torch.flame.is_visible_in_tree(), "no light left")


func test_no_light_outlives_the_body_or_a_cleared_yard() -> void:
	await make_world(59)
	var a: CombatActor = await _carrier()
	var b: CombatActor = await _carrier(&"en_zealot")
	var first: DroppedLight = a.drop_torch()
	var second: DroppedLight = b.drop_torch()
	a.queue_free()
	await frames(2)
	assert_false(is_instance_valid(first), "gone with its man")
	assert_true(is_instance_valid(second))
	YardFights.clear(arena)
	await frames(2)
	assert_false(is_instance_valid(second), "gone with the yard's clearing")


## The reveal puts the zealot's torch out and lights it again when he is let go: it must not touch one that has fallen or is gone.
func test_the_reveal_leaves_a_fallen_or_freed_torch_alone() -> void:
	for freed: bool in [false, true]:
		await make_world(97)
		player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
		player.set_look(0.0, 0.0)
		await frames(2)
		var d: WaveDirector = WaveDirector.start(arena, player, 0.1, &"mob")
		await wait_for(func() -> bool: return d.reveal != null, 60 * 40)
		assert_not_null(d.reveal, "a reveal")
		if d.reveal == null:
			return
		var zealot: CombatActor = d.reveal.figure
		var flame: OmniLight3D = zealot.torch_light
		assert_false(flame.visible, "out in the moonlight")
		if freed:
			zealot.torch_grip.mount.free()
		else:
			assert_true(_cutter(zealot).sever(DismemberRules.ARM_LO_L))
			assert_true(flame.visible, "it burns where it falls")
		await wait_for(func() -> bool: return d.reveal == null, 60 * 10)
		assert_null(d.reveal, "let go")
		assert_true(zealot.drop_torch() == null)
		if not freed:
			assert_true(flame.get_parent() is DroppedLight, "not back in the hand")
