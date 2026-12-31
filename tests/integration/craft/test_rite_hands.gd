extends TestCase
## The hands at the first rite (RiteWork, HandsAside): weapon and light are aside while they dig, pull, scratch, lay and chant, and in the hands again
## as they were, whatever ended it; the stick writes where the ring appears, the hand is at the flame that is cupped, and nothing jumps.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const PLANT: String = "res://scenes/props/forged/mandrake.tscn"
const AT: Vector3 = Vector3(0.0, 0.0, 6.0)
const DT: float = 1.0 / 60.0

var _tree: SceneTree
var _root: Node
var _p: Player
var _site: RiteSite


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)


func after_each() -> void:
	ProjectilePool.reset()
	if _root != null:
		_tree.root.remove_child(_root)
		_root.free()
		_root = null
	Game.new_game(1)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


## The arena at night with a mandrake and the middle of a crossing in it, `weapon` in the hand and a burning lantern where the weapon leaves a hand for it.
func _setup(weapon: StringName = &"wpn_sword") -> void:
	_root = Node.new()
	_tree.root.add_child(_root)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	_p = arena.spawn()
	Clock.set_hour(23.0)
	Rites.learn(Rites.SMALL_HOURS)
	Game.add_item(&"ing_candle", 1)
	var plant: Node3D = (load(PLANT) as PackedScene).instantiate() as Node3D
	arena.add_child(plant)
	plant.global_position = AT + Vector3(3.0, 0.0, 0.0)
	_site = RiteSite.new()
	_site.player = _p
	_site.plant = plant
	_site.at = AT
	arena.add_child(_site)
	_p.set_lantern_lit(true)
	_p.combat.set_loadout([Content.weapon(weapon)] as Array[WeaponDef])
	_p.combat.equip_slot(0)
	_p.feed(PlayerCommand.new())
	await _frames(45)


func _look_at(thing: Node3D, back: float) -> void:
	var at: Vector3 = (thing.get_child(0) as Node3D).global_position
	_p.velocity = Vector3.ZERO
	_p.global_position = Vector3(at.x, 0.02, at.z + back)
	await _frames(25)
	var to: Vector3 = at - _p.camera.global_position
	_p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	await _frames(3)


func _press(held: bool, first: bool = false) -> void:
	var use: Array[StringName] = [InputActions.INTERACT]
	var none: Array[StringName] = []
	_p.feed(PlayerCommand.make(Vector2.ZERO, use if held else none, use if first else none))


func _hold(seconds: float) -> void:
	_press(true, true)
	await _frames(roundi(seconds / DT) + 3)
	_press(false)


func _blow() -> void:
	var info: HitInfo = HitInfo.new()
	info.damage = 6.0
	info.severity = 1
	_p.apply_hit(info, CombatRules.resolve(info, _p.defender_state(), _p.wounds.rules))


func _assert_aside(why: String) -> void:
	assert_eq(_p.state_id, PlayerFsm.Id.RITUAL, why)
	assert_true(_p.combat.book_in_hands and _p.combat.rig.weapon == null, "%s: no weapon in the hand" % why)


## `weapon` and what the other hand held are there again and the body stands.
func _assert_back(weapon: StringName, off: OffHand.Kind, why: String) -> void:
	assert_eq(_p.state_id, PlayerFsm.Id.FREE, why)
	assert_false(_p.combat.book_in_hands, "%s: the hands are free" % why)
	assert_true(_p.combat.weapon != null and _p.combat.weapon.id == weapon, "%s: the weapon is his" % why)
	assert_true(_p.combat.rig.weapon != null and _p.combat.rig.weapon.id == weapon, "%s: and in his hand" % why)
	assert_eq(_p.off_hand.kind, off, "%s: the other hand" % why)
	assert_false(_p.off_hand.put_by, "%s: nothing is put by" % why)
	if off == OffHand.Kind.LANTERN:
		assert_true(_p.lantern.held and _p.lantern.lit, "%s: the lantern burns in it" % why)
	assert_eq(_p.view_drop, 0.0, "%s: he stands" % why)
	assert_eq(_root.find_children("LaidLight*", "", true, false).size(), 0, "%s: no light is left on the ground" % why)
	assert_null(RiteWork.current(), why)


func _dig() -> void:
	await _look_at(_site.mandrake.interactable, 1.1)
	assert_eq((_p.get_node(^"PlayerInteractor") as PlayerInteractor).focused(), _site.mandrake.interactable, "the plant is in reach")


func test_dug_and_pulled_and_all_back_in_the_hands() -> void:
	for weapon: StringName in [&"wpn_sword", &"wpn_bow", &"wpn_crossbow"] as Array[StringName]:
		await _setup(weapon)
		var off: OffHand.Kind = _p.off_hand.kind
		await _dig()
		_press(true, true)
		await _frames(60)
		_assert_aside("digging, %s" % weapon)
		assert_false(_p.lantern.held, "both hands dig")
		assert_true(_p.view_drop < -0.5, "he kneels")
		await _frames(roundi(Rites.tuning().dig_s / DT) - 50)
		assert_true(_site.mandrake.dug)
		_press(false)
		await _frames(12)
		_assert_aside("between the digging and the pull")
		await _hold(Rites.tuning().pull_s)
		await _frames(6)
		assert_true(Game.has_item(&"ing_mandrake"))
		assert_eq(RiteWork.current().kind, RiteWork.Kind.HOLD_UP, "it hangs before his eyes")
		assert_false(_site.mandrake.plant.visible)
		assert_true((_site.mandrake.get_node(^"Hole") as Node3D).visible, "the hole stays")
		await _frames(150)
		_assert_back(weapon, off, "after the pull, %s" % weapon)
		after_each()
		before_each()


func test_let_go_struck_and_walked_off() -> void:
	await _setup()
	await _dig()
	_press(true, true)
	await _frames(70)
	_assert_aside("digging")
	_press(false)
	await _frames(30)
	_assert_back(&"wpn_sword", OffHand.Kind.LANTERN, "let go")
	assert_false(_site.mandrake.dug)
	assert_true(_site.mandrake.shows(&"Whole"), "the plant stands as before")
	await _dig()
	_press(true, true)
	await _frames(70)
	_blow()
	await _frames(3)
	_press(false)
	assert_eq(_p.state_id, PlayerFsm.Id.FREE, "a blow ends it")
	await _frames(40)
	_assert_back(&"wpn_sword", OffHand.Kind.LANTERN, "struck")
	await _dig()
	await _hold(Rites.tuning().dig_s)
	await _frames(5)
	_assert_aside("dug")
	_p.feed(PlayerCommand.make(Vector2(0.0, -1.0), [] as Array[StringName], [] as Array[StringName]))
	await _frames(2)
	_press(false)
	await _frames(30)
	_assert_back(&"wpn_sword", OffHand.Kind.LANTERN, "walked off")
	assert_true(_site.mandrake.dug, "and it is dug still")


func test_the_stick_writes_the_ring() -> void:
	await _setup()
	Game.add_item(&"ing_mandrake", 1)
	var circle: RiteCircle = _site.circle
	await _look_at(circle.heart, 1.3)
	_press(true, true)
	var worst: float = 0.0
	var where: String = ""
	var seen: int = 0
	var bent: float = 0.0
	var t: RiteTuning = Rites.tuning()
	for i: int in range(roundi(t.scratch_s / DT) - 10):
		await _tree.physics_frame
		var work: RiteWork = RiteWork.current()
		if i < 10 or work == null:
			continue
		if i == 60:
			_assert_aside("scratching")
			assert_true(_p.lantern.held, "the light stays in the other hand")
		if work.drawn > 0.03 and work.drawn < 0.69:
			var stick: Node3D = work.get_node(^"RingStick") as Node3D
			var want: Vector2 = RingPath.tip(work.drawn, work.seat_x)
			var is_at: Vector3 = circle.global_transform.affine_inverse() * stick.global_position
			var off: float = Vector2(is_at.x, is_at.z).distance_to(want)
			if off > worst:
				worst = off
				where = "%.2f drawn" % work.drawn
			seen += 1
			bent = maxf(bent, FpWrist.excess(work.hands.bend_of(&"r")))
	assert_true(seen > 200, "the ring was drawn: %d" % seen)
	assert_true(bent < 25.0, "and no wrist is broken: %.0f degrees past its range" % bent)
	assert_true(worst < 0.06, "its point is where the furrow grows: %.3f m off at %s" % [worst, where])
	await _frames(16)
	_press(false)
	assert_true(circle.is_drawn())
	await _frames(35)
	_assert_back(&"wpn_sword", OffHand.Kind.LANTERN, "scratched")


func test_laid_by_hand_and_the_candle_is_lit_by_it() -> void:
	await _setup()
	Game.add_item(&"ing_mandrake", 1)
	var circle: RiteCircle = _site.circle
	circle.draw_ring()
	var full: float = _p.lantern.flame.base_energy
	await _look_at(circle.seats[0], 0.9)
	await _hold(0.05)
	await _frames(20)
	_assert_aside("laying the root")
	assert_eq(circle.laid, [&"ing_mandrake"] as Array[StringName], "laid is laid")
	await _frames(30)
	assert_true(_p.lantern.flame.base_energy < 0.6 * full, "the lantern in the hand does not burn the ground out")
	await _frames(100)
	assert_almost(_p.lantern.flame.base_energy, full, 0.0001, "and is as bright as before")
	_assert_back(&"wpn_sword", OffHand.Kind.LANTERN, "the root is laid")
	await _look_at(circle.seats[1], 0.9)
	await _hold(0.05)
	await _frames(40)
	var candle: CorpseCandle = circle.find_children("*", "CorpseCandle", true, false)[0] as CorpseCandle
	assert_false(candle.burning, "it stands there first")
	await _frames(180)
	assert_true(candle.burning, "and is lit")
	assert_true(candle.global_position.distance_to(circle.candle_position()) < 0.002)
	_assert_back(&"wpn_sword", OffHand.Kind.LANTERN, "the candle stands")
	for lamp: Node in circle.find_children("*", "OmniLight3D", true, false):
		assert_true(candle.is_ancestor_of(lamp), "the candle's flame is the only light of the circle: %s" % lamp.get_path())
	await _look_at(circle.seats[1], 0.9)
	await _hold(0.05)
	await _frames(170)
	assert_eq(circle.laid, [&"ing_mandrake"] as Array[StringName], "taken up again")
	assert_eq(circle.find_children("*", "CorpseCandle", true, false).size(), 0)
	_assert_back(&"wpn_sword", OffHand.Kind.LANTERN, "taken up")


func _chanting(weapon: StringName) -> RiteCircle:
	await _setup(weapon)
	Game.add_item(&"ing_mandrake", 1)
	var circle: RiteCircle = _site.circle
	circle.draw_ring()
	assert_true(circle.lay(&"ing_mandrake") and circle.lay(&"ing_candle"))
	circle.house = &"plc_home_house_1"
	await _look_at(circle.heart, 1.0)
	assert_true(circle.begin_chant())
	return circle


func test_the_chant_ends_well_with_every_weapon() -> void:
	for weapon: StringName in [&"wpn_sword", &"wpn_bow", &"wpn_crossbow"] as Array[StringName]:
		var circle: RiteCircle = await _chanting(weapon)
		var off: OffHand.Kind = _p.off_hand.kind
		var use: Array[StringName] = [InputActions.INTERACT]
		var block: Array[StringName] = [InputActions.BLOCK]
		var none: Array[StringName] = []
		var cupped: int = 0
		var wait: int = -1
		for i: int in range(2400):
			if not circle.chanting:
				break
			var gust: bool = circle.run.gust_left_s > 0.0 and circle.run.gust_left_s < 1.0
			_p.feed(PlayerCommand.make(Vector2.ZERO, use, block if gust else none))
			if gust:
				wait = 30
			await _tree.physics_frame
			wait -= 1
			if i == 100:
				_assert_aside("chanting, %s" % weapon)
				assert_false(_p.lantern.held, "only the candle burns")
			if wait == 0:
				var candle: CorpseCandle = circle.find_children("*", "CorpseCandle", true, false)[0] as CorpseCandle
				var wick: Vector3 = (candle.get_node(^"Wick") as Node3D).global_position
				var hand: Vector3 = RiteWork.current().hands.grip_of(&"l").origin
				assert_true(hand.distance_to(wick) < 0.06, "the hand is round the flame: %.3f m" % hand.distance_to(wick))
				cupped += 1
		assert_eq(cupped, 2, "both gusts")
		assert_eq(circle.flame, RiteRun.Flame.BLUE)
		_press(false)
		await _frames(40)
		_assert_back(weapon, off, "the rite is done, %s" % weapon)
		after_each()
		before_each()


func test_the_chant_broken_by_a_blow_and_by_silence() -> void:
	var circle: RiteCircle = await _chanting(&"wpn_bow")
	var off: OffHand.Kind = _p.off_hand.kind
	_press(true)
	await _frames(90)
	_blow()
	await _frames(3)
	assert_false(circle.chanting)
	assert_eq(_p.state_id, PlayerFsm.Id.FREE)
	await _frames(50)
	_assert_back(&"wpn_bow", off, "struck at the chant")
	circle.house = &"plc_home_house_1"
	await _look_at(circle.heart, 1.0)
	assert_true(circle.begin_chant())
	_press(false)
	await _frames(roundi(Rites.tuning().pause_max_s / DT) + 6)
	assert_false(circle.chanting)
	await _frames(50)
	_assert_back(&"wpn_bow", off, "fallen silent")


func test_thrown_down_the_hands_have_their_things_at_once() -> void:
	var circle: RiteCircle = await _chanting(&"wpn_sword")
	_press(true)
	await _frames(60)
	assert_true(_p.request_state(PlayerFsm.Id.DOWN))
	assert_false(circle.chanting)
	assert_false(_p.combat.book_in_hands, "at once")
	assert_false(_p.off_hand.put_by)
	assert_true(_p.combat.rig.weapon != null)


## A light key at the work is still the light's: what stands beside the hole is the same light.
func test_the_light_dropped_while_digging_is_dropped_once() -> void:
	await _setup()
	await _dig()
	_press(true, true)
	await _frames(40)
	assert_eq(_root.find_children("LaidLight*", "", true, false).size(), 1, "it stands beside the hole")
	_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.INTERACT] as Array[StringName], [InputActions.DROP_LIGHT] as Array[StringName]))
	await _frames(3)
	assert_eq(_root.find_children("LaidLight*", "", true, false).size(), 0)
	assert_eq(_p.off_hand.dropped.size(), 1)
	_press(false)
	await _frames(30)
	_assert_back(&"wpn_sword", OffHand.Kind.NONE, "dropped")


## The two seconds of a potion (UseGesture): the hands have what they had, used or stopped.
func test_a_potion_gives_the_hands_back() -> void:
	for weapon: StringName in [&"wpn_sword", &"wpn_pitchfork", &"wpn_bow", &"wpn_crossbow"] as Array[StringName]:
		for item: StringName in [&"alc_silver_wax", &"alc_hemlock", &"alc_poultice", &"alc_tincture"] as Array[StringName]:
			await _setup(weapon)
			var off: OffHand.Kind = _p.off_hand.kind
			Game.state.player.wound_points = 2
			Game.add_item(item, 1)
			assert_true(_p.begin_use(item), "%s with %s" % [item, weapon])
			await _frames(40)
			assert_true(_p.combat.book_in_hands and _p.combat.rig.weapon == null)
			assert_eq(_p.off_hand.put_by, item != &"alc_tincture", "the tincture needs one hand")
			var stopped: bool = item == &"alc_hemlock"
			if stopped:
				_blow()
			await _frames(roundi(Craft.tuning().use_s / DT) - 40 + 20)
			assert_eq(Craft.held(item), 1 if stopped else 0)
			_assert_back(weapon, off, "%s with %s" % [item, weapon])
			assert_eq(_root.find_children("UseGesture*", "", true, false).size(), 0)
			after_each()
			before_each()


## From one frame to the next no hand goes further than a fast hand can.
func test_nothing_jumps() -> void:
	await _setup()
	await _dig()
	_press(true, true)
	var last: Dictionary[StringName, Vector3] = {}
	var worst: float = 0.0
	var where: String = ""
	var turned: float = 0.0
	var look: Vector2 = Vector2(_p.rotation.y, _p.head.rotation.x)
	var drop: float = _p.view_drop
	var sank: float = 0.0
	for i: int in range(roundi((Rites.tuning().dig_s + 0.6) / DT)):
		await _tree.process_frame
		var work: RiteWork = RiteWork.current()
		if work == null or work.hands == null:
			continue
		for side: StringName in FpArms.SIDES:
			var at: Vector3 = work.hands.grip_of(side).origin
			if last.has(side) and at.distance_to(last[side]) > worst:
				worst = at.distance_to(last[side])
				where = "%s %s at frame %d, %s" % [side, work.hands.key_of(side), i, at - last[side]]
			last[side] = at
		var now: Vector2 = Vector2(_p.rotation.y, _p.head.rotation.x)
		turned = maxf(turned, (now - look).length())
		look = now
		sank = maxf(sank, absf(_p.view_drop - drop))
		drop = _p.view_drop
	assert_true(worst > 0.0 and worst < 0.07, "a hand in one frame: %.3f m (%s)" % [worst, where])
	assert_true(turned < 0.09, "the look in one frame: %.3f rad" % turned)
	assert_true(sank < 0.05, "the eyes in one frame: %.3f m" % sank)
