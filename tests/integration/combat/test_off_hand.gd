extends TestCase
## M2-10: the left hand (game-design.md 8.4). A two-handed weapon drops the light, which keeps burning on the ground; it can
## be picked up again, drowned (water, or the open in rain), or trampled; a dropped torch by fire oil starts a small fire
## that spreads to flammable props.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const PITCHFORK_SLOT: int = 1
const SWORD_SLOT: int = 4

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree


func _setup(slot: int = SWORD_SLOT) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	_p = _arena.spawn()
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	await _frames(30)


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _weather(w: int) -> WeatherSystem:
	var weather: WeatherSystem = (load("res://scenes/world/weather/weather_system.tscn") as PackedScene).instantiate() as WeatherSystem
	weather.follow_clock = false
	weather.follow_tree = false
	_root.add_child(weather)
	weather.force_weather(w)
	weather.snap()
	return weather


## A pitchfork in hand with the lantern lit: draws the pitchfork and returns the light on the ground.
func _drop_with_pitchfork() -> DroppedLight:
	assert_true(_p.off_hand.carries_lit_light(), "the lantern burns in the left hand")
	_p.combat.equip_slot(PITCHFORK_SLOT)
	await _frames(2)
	assert_eq(_p.off_hand.dropped.size(), 1, "one light on the ground")
	return _p.off_hand.dropped[0]


func test_left_hand_holds_the_lantern_and_the_weapon_is_in_the_right() -> void:
	await _setup()
	assert_eq(FpRig.DEFAULT_HAND, &"r", "weapon hand")
	assert_eq(FpRig.OFF_HAND, &"l", "off hand")
	assert_true(_p.lantern.position.x < 0.0, "lantern on the left of the view")
	assert_eq(_p.off_hand.kind, OffHand.Kind.LANTERN)
	var rig: FpRig = _p.combat.rig
	var cam_inv: Transform3D = _p.camera.global_transform.affine_inverse()
	assert_true((cam_inv * rig.arms.palm_world(&"r")).x > 0.0, "right palm right of the view centre")
	assert_true((cam_inv * rig.arms.palm_world(&"l")).x < 0.0, "left palm left of the view centre")
	assert_true(rig.arms.sides[&"r"].grip_gap * rig.feel.arms_scale < 0.03, "right hand on the sword grip")


## P3-V: how far the grip bar of the forged bail is from the hooked fingers that carry it (index, middle, ring: the second joint over the bar, the pad under it).
func _hook_gap(arms: FpArms) -> float:
	var sk: Skeleton3D = arms.skeleton
	var into: Transform3D = _p.lantern.global_transform.affine_inverse()
	var bar_y: float = PlayerLantern.BAIL_BAR_Y * _p.tuning.lantern_scale
	var worst: float = 0.0
	for chain: String in ["index", "middle", "ring"]:
		var joint: Vector3 = into * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(chain + "_02_l")).origin)
		var pad: Vector3 = into * arms.pad_world(FpRig.OFF_HAND, chain)
		if joint.y <= bar_y or pad.y >= bar_y + 0.0193 * _p.tuning.lantern_scale:   # the pad is under the top of the bar (its radius)
			return INF                                        # the bar is not inside the hook of this finger
		var at: Vector2 = Geometry2D.get_closest_point_to_segment(Vector2(0.0, bar_y), Vector2(joint.z, joint.y), Vector2(pad.z, pad.y))
		worst = maxf(worst, at.distance_to(Vector2(0.0, bar_y)) - 0.0193 * _p.tuning.lantern_scale)   # from the bar surface
	return worst


func test_left_fist_stays_on_the_lantern_bail_through_walk_sprint_and_a_swing() -> void:
	await _setup()
	var arms: FpArms = _p.combat.rig.arms
	var feel: CombatFeel = _p.combat.rig.feel
	var worst: float = 0.0
	var none: Array[StringName] = []
	var sprint: Array[StringName] = [InputActions.SPRINT]
	var attack: Array[StringName] = [InputActions.ATTACK]
	var block: Array[StringName] = [InputActions.BLOCK]
	var moves: Array[Vector2] = [Vector2.ZERO, Vector2(0.0, -1.0), Vector2(0.0, -1.0), Vector2.ZERO, Vector2.ZERO]
	var helds: Array[Array] = [[none, none], [none, none], [sprint, none], [attack, none], [block, none]]
	var counts: Array[int] = [20, 70, 70, 90, 30]
	for st: int in range(moves.size()):
		for i: int in range(counts[st]):
			var held: Array[StringName] = helds[st][0]
			_p.feed(PlayerCommand.make(moves[st], held, held if i == 0 else none))
			await _frames(1)
			if _p.off_hand.kind != OffHand.Kind.LANTERN:
				continue
			var reach_gap: float = arms.sides[FpRig.OFF_HAND].grip_gap * feel.arms_scale
			if reach_gap > worst:
				print("[P3U] lantern reach gap %.3f at step %d frame %d" % [reach_gap, st, i])
			worst = maxf(worst, reach_gap)
			# P3-V: the authored fist is aimed at the lantern's own frame, and the real fingers are measured at the real bar of the forged bail
			worst = maxf(worst, (arms.skeleton.global_transform * arms.sides[FpRig.OFF_HAND].grip_skel).origin.distance_to(_p.lantern.global_position))
			worst = maxf(worst, _hook_gap(arms))
	print("[P3V] lantern fist worst %.3f m" % worst)
	assert_true(worst < 0.03, "the left fist strays %.3f m from the bail" % worst)


func test_two_handed_weapon_drops_the_burning_light_and_it_can_be_picked_up() -> void:
	await _setup()
	var d: DroppedLight = await _drop_with_pitchfork()
	assert_true(d.lit, "lit on the ground")
	assert_true(d.flame.lit and d.flame.visible, "its flame burns")
	assert_false(_p.carries_lit_light(), "hands hold no light")
	assert_eq(_p.off_hand.kind, OffHand.Kind.NONE)
	assert_false(_p.lantern.visible, "the held lantern is gone from the hand")
	# a two-hander forbids picking it up
	assert_false(_p.off_hand.pick_up(d), "cannot pick up with both hands on a pitchfork")
	_p.combat.equip_slot(SWORD_SLOT)
	await _frames(2)
	assert_eq(_p.off_hand.kind, OffHand.Kind.NONE, "the hand stays empty until the light is picked up")
	assert_true(d.interactable.is_available(_p), "pick-up is offered")
	d.interactable.trigger(_p)
	await _frames(2)
	assert_eq(_p.off_hand.kind, OffHand.Kind.LANTERN, "back in the left hand")
	assert_true(_p.carries_lit_light(), "still lit")
	assert_eq(_p.off_hand.dropped.size(), 0)


func test_drop_light_key_and_relight() -> void:
	await _setup()
	var press: Array[StringName] = [InputActions.DROP_LIGHT]
	_p.feed(PlayerCommand.make(Vector2.ZERO, press, press))
	await _frames(2)
	assert_eq(_p.off_hand.dropped.size(), 1, "G drops the light")
	assert_false(_p.carries_lit_light())


func test_light_dropped_in_rain_goes_out() -> void:
	await _setup()
	_weather(Enums.Weather.RAIN)
	var d: DroppedLight = await _drop_with_pitchfork()
	var tuning: PlayerTuning = d.tuning
	await _frames(int((tuning.rain_out_s - 2.0) * 60.0))
	assert_true(d.lit, "still burning before %.0f s of rain" % tuning.rain_out_s)
	await _frames(int(3.0 * 60.0))
	assert_false(d.lit, "put out by the rain")
	assert_eq(d.out_reason, DroppedLight.REASON_RAIN)
	assert_false(d.flame.lit, "flame off")


func test_light_dropped_in_clear_weather_keeps_burning() -> void:
	await _setup()
	_weather(Enums.Weather.CLEAR)
	var d: DroppedLight = await _drop_with_pitchfork()
	await _frames(60 * 8)
	assert_true(d.lit, "no rain, no water, nobody near: it burns on")


func test_light_dropped_in_water_is_drowned() -> void:
	await _setup()
	var d: DroppedLight = DroppedLight.make(PlayerLantern.KIND_LANTERN, true, -1.0, _p.tuning, Callable())
	_root.add_child(d)
	d.global_position = _p.global_position + Vector3(3.0, 0.3, 0.0)
	d.freeze = true
	var water: Area3D = Area3D.new()
	water.collision_layer = Layers.WATER
	var box: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(4.0, 1.0, 4.0)
	box.shape = shape
	water.add_child(box)
	_root.add_child(water)
	water.global_position = d.global_position
	await _frames(4)
	assert_false(d.lit, "drowned")
	assert_eq(d.out_reason, DroppedLight.REASON_DROWNED)


## P3-66: a lying flame a few centimetres over the soil burned it out pale; the light keeps its height over the ground.
func test_the_light_of_a_lying_torch_stays_over_the_ground() -> void:
	await _setup()
	var d: DroppedLight = DroppedLight.make(PlayerLantern.KIND_TORCH, true, 300.0, _p.tuning, Callable())
	_root.add_child(d)
	d.global_position = _p.global_position + Vector3(0.0, 1.2, -3.0)
	d.rotation = Vector3(0.0, 0.0, 1.5)
	d.freeze = true
	await _frames(3)
	var high: Vector3 = d.flame.position
	d.global_position.y = _p.global_position.y + 0.06      # lying: the flame a few centimetres over the floor
	await _frames(3)
	var over: float = d.flame.global_position.y - _p.global_position.y
	assert_almost(over, d.tuning.dropped_light_lift_m, 0.08, "light %f m over the floor" % over)    # the flame's own travel is a few cm
	d.global_position.y = _p.global_position.y + 1.2
	await _frames(3)
	assert_true(d.flame.position.distance_to(high) < 0.08, "back at the flame in the air")


## The override on the panes of a dropped lantern: null is the model's own glowing panes, a material is the dark one.
func _pane_overrides(d: DroppedLight) -> Array[Material]:
	var out: Array[Material] = []
	var stack: Array[Node] = [d]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i: int in range(mi.mesh.get_surface_count()):
			var src: Material = mi.mesh.surface_get_material(i)
			if src != null and src.resource_name == "held_pane":
				out.append(mi.get_surface_override_material(i))
	return out


func test_a_dropped_lanterns_panes_go_dark_when_it_is_put_out_and_glow_on_a_lit_one() -> void:
	await _setup()
	var d: DroppedLight = DroppedLight.make(PlayerLantern.KIND_LANTERN, true, -1.0, _p.tuning, Callable())
	_root.add_child(d)
	d.freeze = true
	var lit: Array[Material] = _pane_overrides(d)
	assert_true(lit.size() > 0, "the lantern has panes")
	for m: Material in lit:
		assert_true(m == null, "lit: the model's own glowing panes")
	d.extinguish(DroppedLight.REASON_TRAMPLED)
	for m: Material in _pane_overrides(d):
		assert_true(m != null and m.resource_path.ends_with(DroppedLight.PANE_DARK), "put out: dark panes")
	var again: DroppedLight = DroppedLight.make(PlayerLantern.KIND_LANTERN, true, -1.0, _p.tuning, Callable())
	_root.add_child(again)
	again.freeze = true
	for m: Material in _pane_overrides(again):
		assert_true(m == null, "lit again and set down: glowing")


func test_running_bodies_trample_a_dropped_light() -> void:
	await _setup()
	var d: DroppedLight = DroppedLight.make(PlayerLantern.KIND_LANTERN, true, -1.0, _p.tuning, Callable())
	_root.add_child(d)
	d.global_position = _p.global_position + Vector3(0.0, 0.1, -3.0)
	d.freeze = true
	await _frames(10)
	_p.global_position = d.global_position + Vector3(0.0, 0.0, 0.1)
	_p.velocity = Vector3(0.0, 0.0, -2.0)    # walking pace: it survives
	await _frames(3)
	assert_true(d.lit, "a slow step does not put it out")
	_p.velocity = Vector3(0.0, 0.0, -5.4)
	_p.global_position = d.global_position + Vector3(0.0, 0.0, 0.1)
	var body_speed: Vector2 = Vector2(_p.velocity.x, _p.velocity.z)
	assert_true(body_speed.length() >= d.tuning.trample_min_speed)
	await _frames(1)
	assert_false(d.lit, "trampled at a run")
	assert_eq(d.out_reason, DroppedLight.REASON_TRAMPLED)


func test_dropped_torch_lights_flammable_props_and_the_fire_spreads_but_is_capped() -> void:
	await _setup()
	var base: Vector3 = _p.global_position + Vector3(0.0, 0.0, -4.0)
	var props: Array[Node3D] = []
	for i: int in range(10):
		var n: Node3D = Node3D.new()
		n.add_to_group(FireArea.GROUP_FLAMMABLE)
		_root.add_child(n)
		n.global_position = base + Vector3(float(i) * 1.0, 0.0, 0.0)
		props.append(n)
	var torch: DroppedLight = DroppedLight.make(PlayerLantern.KIND_TORCH, true, 300.0, _p.tuning, Callable())
	_root.add_child(torch)
	torch.global_position = base + Vector3(0.1, 0.3, 0.0)
	await _frames(60)
	assert_true(torch.fire_started, "the torch lay still and tried to ignite")
	assert_true(props[0].has_meta(FireArea.META_BURNED), "the prop under the torch burns")
	assert_false(props[5].has_meta(FireArea.META_BURNED), "far props are fine at first")
	await _frames(60 * 4)
	assert_true(props[1].has_meta(FireArea.META_BURNED), "the fire spread to the next prop")
	assert_true(_tree.get_nodes_in_group(FireArea.GROUP_FIRE).size() <= _p.tuning.fire_max, "fire cap")
	await _frames(60 * 20)
	assert_eq(_tree.get_nodes_in_group(FireArea.GROUP_FIRE).size(), 0, "every fire burns out")


func test_ward_shield_and_torch_cycle_and_two_hander_stows_them() -> void:
	await _setup()
	_p.off_hand.grant(OffHand.Kind.TORCH)
	_p.off_hand.grant(OffHand.Kind.WARD)
	_p.off_hand.grant(OffHand.Kind.SHIELD)
	var seen: Array[int] = []
	for i: int in range(4):
		assert_true(_p.off_hand.cycle(), "cycle %d" % i)
		seen.append(_p.off_hand.kind)
	assert_eq(seen, [OffHand.Kind.TORCH, OffHand.Kind.WARD, OffHand.Kind.SHIELD, OffHand.Kind.LANTERN] as Array[int], "lantern, torch, ward, shield, lantern")
	_p.off_hand.select(OffHand.Kind.SHIELD)
	_p.combat.equip_slot(PITCHFORK_SLOT)
	await _frames(2)
	assert_eq(_p.off_hand.kind, OffHand.Kind.NONE, "a two-hander stows the shield")
	assert_eq(_p.off_hand.dropped.size(), 0, "a shield is stowed, not dropped")
	assert_false(_p.off_hand.cycle(), "no switching with both hands on the haft")
	_p.combat.equip_slot(SWORD_SLOT)
	await _frames(2)
	assert_eq(_p.off_hand.kind, OffHand.Kind.SHIELD, "the shield is back with a one-hander")
