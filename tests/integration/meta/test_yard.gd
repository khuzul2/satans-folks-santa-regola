extends TestCase
## M2-P: the combat yard from the game. The chooser's fights spawn the right enemies 8 to 15 m out, the controls card lists
## keys that exist, the pause menu goes in and out of the yard twice and leaves nothing behind.

const MAIN: String = "res://scenes/main.tscn"
const ARENA: String = "res://scenes/arenas/combat_arena.tscn"

var _tree: SceneTree
var _port: SubViewport      # an own World3D: the game's navigation map and physics space die with it
var _main: GameMain
var _arena: CombatArena
var _yard: YardController


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)


func after_each() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		_arena = null
		_yard = null
	var coord: Node = _tree.get_first_node_in_group(AttackCoordinator.GROUP)
	if coord != null:
		coord.queue_free()
	await _frames(3)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _make_yard() -> void:
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_port.add_child(_arena)
	_yard = YardController.new()
	_yard.setup(_arena)
	_arena.add_child(_yard)
	await _frames(5)


func _ids(actors: Array[CombatActor]) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for a: CombatActor in actors:
		out[a.actor_def.id] = (out[a.actor_def.id] if out.has(a.actor_def.id) else 0) + 1
	return out


func _count(ids: Dictionary[StringName, int], id: StringName) -> int:
	return ids[id] if ids.has(id) else 0


func test_controls_card_lists_keys_that_exist() -> void:
	FightPanel.ensure_actions()
	assert_false(ControlsCard.ROWS.is_empty())
	for row: Dictionary in ControlsCard.ROWS:
		var actions: Array = row["actions"]
		assert_false(actions.is_empty(), "row %s has actions" % row["label"])
		for a: StringName in actions:
			assert_true(InputMap.has_action(a), "InputMap has %s" % a)
			assert_false(ControlsCard.key_text(a).is_empty(), "%s has a key name" % a)
		assert_false(ControlsCard.row_keys(row).is_empty(), "row %s shows keys" % row["label"])
	var wanted: Array[StringName] = [InputActions.ATTACK, InputActions.BLOCK, InputActions.SHOVE, InputActions.DODGE,
			InputActions.QUICK_1, OffHand.ACTION_CYCLE, InputActions.DROP_LIGHT, InputActions.BANDAGE, InputActions.CEDE,
			PlayerExecution.ACTION]
	for w: StringName in wanted:
		var found: bool = false
		for row: Dictionary in ControlsCard.ROWS:
			var acts: Array = row["actions"]
			found = found or acts.has(w)
		assert_true(found, "the card lists %s" % w)


func test_rosters_have_the_right_counts_and_types() -> void:
	assert_eq(YardFights.roster(YardFights.FIGHT_DUMMY).size(), 1)
	assert_eq(YardFights.roster(YardFights.FIGHT_VILLAGER).size(), 1)
	assert_eq(YardFights.roster(YardFights.FIGHT_VILLAGERS_3).size(), 3)
	assert_eq(YardFights.roster(YardFights.FIGHT_WATCHMAN)[0], YardFights.WATCHMAN)
	assert_eq(YardFights.roster(YardFights.FIGHT_WATCHMEN_2).size(), 2)
	for i: int in range(10):
		var wolves: int = YardFights.roster(YardFights.FIGHT_WOLVES).size()
		assert_true(wolves >= 3 and wolves <= 4, "wolf pack of %d" % wolves)
	assert_eq(YardFights.roster(YardFights.FIGHT_BRAWL).size(), 5)


func test_each_fight_spawns_the_right_enemies_around_the_player() -> void:
	await _make_yard()
	var player: Player = _arena.player
	for fight: StringName in YardFights.FIGHTS:
		var made: Array[CombatActor] = _yard.start_fight(fight)
		await _frames(2)
		var ids: Dictionary[StringName, int] = _ids(made)
		match fight:
			YardFights.FIGHT_DUMMY:
				assert_eq(_count(ids, &"en_dummy"), 1, "dummy")
			YardFights.FIGHT_VILLAGER:
				assert_eq(_count(ids, &"en_villager"), 1)
			YardFights.FIGHT_VILLAGERS_3:
				assert_eq(_count(ids, &"en_villager"), 3)
			YardFights.FIGHT_WATCHMAN:
				assert_eq(_count(ids, &"en_watchman"), 1)
			YardFights.FIGHT_WATCHMEN_2:
				assert_eq(_count(ids, &"en_watchman"), 2)
			YardFights.FIGHT_WOLVES:
				assert_true(made.size() >= 3 and made.size() <= 4, "wolf pack of %d" % made.size())
				assert_eq(_count(ids, &"en_wolf_timber"), made.size())
			YardFights.FIGHT_BRAWL:
				assert_eq(_count(ids, &"en_villager"), 2)
				assert_eq(_count(ids, &"en_watchman"), 1)
				assert_eq(_count(ids, &"en_wolf_timber"), 2)
		# a fight replaces the last one
		assert_eq(_tree.get_nodes_in_group(&"combat_actor").size(), made.size(), "%s: only this fight's enemies" % fight)
		for a: CombatActor in made:
			var d: float = Vector2(a.global_position.x - player.global_position.x, a.global_position.z - player.global_position.z).length()
			assert_true(d >= YardFights.MIN_DISTANCE_M - 0.5 and d <= YardFights.MAX_DISTANCE_M + 0.5, "%s %s at %.1f m" % [fight, a.actor_id, d])
	_yard.clear()
	await _frames(3)
	assert_eq(_tree.get_nodes_in_group(&"combat_actor").size(), 0, "Clear the yard")


func test_nobody_spawns_in_the_sealed_strip_behind_the_walls() -> void:
	await _make_yard()
	var player: Player = _arena.player
	var inside: Rect2 = YardFights.walls_inside(_arena)
	assert_true(inside.has_area(), "the yard knows its walls")
	var outside: int = 0
	var total: int = 0
	for spot: Vector3 in [Vector3(0.0, 0.0, -11.5), Vector3(-17.0, 0.0, 0.0), Vector3(17.0, 0.0, 5.0), Vector3(0.0, 0.0, 16.5)]:
		player.global_position = Vector3(spot.x, player.global_position.y, spot.z)
		for k: int in range(6):
			var made: Array[CombatActor] = _yard.start_fight(YardFights.FIGHT_BRAWL)
			for a: CombatActor in made:
				total += 1
				if not inside.has_point(Vector2(a.global_position.x, a.global_position.z)):
					outside += 1
	assert_true(total > 0, "enemies were made")
	assert_eq(outside, 0, "no enemy outside the walls (%d of %d)" % [outside, total])


func test_villagers_wear_different_bodies() -> void:
	await _make_yard()
	var made: Array[CombatActor] = _yard.start_fight(YardFights.FIGHT_VILLAGERS_3)
	await _frames(2)
	var bodies: Dictionary[String, bool] = {}
	for a: CombatActor in made:
		bodies[(a.get_node("Model") as Node).scene_file_path] = true
	assert_eq(bodies.size(), 3, "three villagers, three bodies: %s" % str(bodies.keys()))
	assert_eq(YardFights.villager_archetype().model_candidates.size(), 5, "all five bodies listed")
	var seen: Dictionary[String, bool] = {}
	for round_index: int in range(5):
		for a: CombatActor in _yard.start_fight(YardFights.FIGHT_VILLAGERS_3):
			seen[(a.get_node("Model") as Node).scene_file_path] = true
		await _frames(1)
	assert_eq(seen.size(), 5, "every body shows up: %s" % str(seen.keys()))


func test_arm_yourself_and_rest() -> void:
	await _make_yard()
	var player: Player = _arena.player
	var ids: Array[StringName] = YardFights.weapon_ids()
	assert_eq(ids.size(), 8)
	assert_true(YardFights.arm_weapon(player, 0))
	assert_eq(player.combat.weapon.id, ids[0])
	assert_true(YardFights.arm_off_hand(player, OffHand.Kind.SHIELD))
	assert_eq(player.off_hand.kind, OffHand.Kind.SHIELD)
	assert_true(YardFights.arm_off_hand(player, OffHand.Kind.TORCH))
	assert_true(YardFights.arm_off_hand(player, OffHand.Kind.WARD))
	assert_true(YardFights.arm_off_hand(player, OffHand.Kind.LANTERN))
	for i: int in range(ids.size()):
		assert_true(YardFights.arm_weapon(player, i), "weapon %d" % i)
		await _frames(2)
	Game.set_wounds(4, 0.0)
	Game.state.player.items[&"itm_arrow"] = 0
	YardFights.rest(player)
	assert_eq(Game.state.player.wound_points, 0, "wounds closed")
	assert_eq(Game.state.player.items[&"itm_arrow"], CombatArena.AMMO[&"itm_arrow"], "quiver filled")


func test_panel_lists_every_fight_and_item() -> void:
	await _make_yard()
	var panel: FightPanel = _yard.panel
	assert_eq(panel.fight_buttons.size(), YardFights.FIGHTS.size())
	assert_eq(panel.weapon_buttons.size(), 8)
	assert_eq(panel.off_hand_buttons.size(), 4)
	assert_not_null(panel.clear_button)
	assert_not_null(panel.rest_button)
	panel.open()
	assert_true(_tree.paused)
	panel.fight_buttons[YardFights.FIGHT_WATCHMAN].pressed.emit()
	assert_false(panel.is_open())
	assert_false(_tree.paused)
	await _frames(2)
	assert_eq(_yard.fight.size(), 1)


func _boot_main() -> void:
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_port.add_child(_main)
	for i: int in range(2400):
		if _main.is_ready_to_play:
			break
		await _tree.physics_frame


func _wait_until(cond: Callable, max_frames: int) -> bool:
	for i: int in range(max_frames):
		if cond.call():
			return true
		await _tree.physics_frame
	return false


func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


## Every node under `root` that runs `script`.
func _running(root: Node, script: Script) -> Array[Node]:
	var out: Array[Node] = []
	if root.get_script() == script:
		out.append(root)
	for child: Node in root.get_children():
		out.append_array(_running(child, script))
	return out


## GameMain's one-line parts of the valley: each there once and tied to the player of this visit.
func _check_valley_parts(when: String) -> void:
	var lines: Array[Node] = _running(_main, SnowLine)
	assert_eq(lines.size(), 1, "one snow line " + when)
	if lines.size() == 1:
		assert_true((lines[0] as SnowLine).host == _main, "it watches this game " + when)
	var stones: Array[Node] = _running(_main, NamedStones)
	assert_eq(stones.size(), 1, "one set of named stones " + when)
	if stones.size() == 1:
		assert_true((stones[0] as NamedStones).player == _main.player, "the stones watch the player " + when)
		assert_true(stones[0].is_physics_processing(), "and look " + when)
	var candles: Array[Node] = _running(_main, AllSoulsCandles)
	assert_eq(candles.size(), 1, "one AllSoulsCandles " + when)
	if candles.size() == 1:
		assert_true((candles[0] as AllSoulsCandles).candle_count > 0, "candles stand on the graves " + when)
	var hunts: Array[Node] = _running(_main, SkyHunt)
	assert_eq(hunts.size(), 1, "one sky hunt " + when)
	if hunts.size() == 1:
		assert_true((hunts[0] as SkyHunt).player == _main.player, "it hunts over the player " + when)
		assert_true((hunts[0] as SkyHunt).opening == _main.opening, "and knows the opening " + when)


## The snow line steps as the player's camera looks, and the candles burn on an All Souls night.
func _check_valley_parts_work() -> void:
	var lines: Array[Node] = _running(_main, SnowLine)
	var candles: Array[Node] = _running(_main, AllSoulsCandles)
	if lines.size() != 1 or candles.size() != 1:
		return                              # already failed above
	var tuning: SnowLineTuning = load(SnowLine.TUNING_PATH) as SnowLineTuning
	var low: float = SnowLineRules.height_of(3, tuning.heights)
	# from the village looking north there is ground behind; from the arrival point every wedge is near enough to count as seen
	_main.player.global_position = Vector3(0.0, _main.ground_y(0.0, 0.0) + 0.1, 0.0)
	Soul.debug_set_shadow(3)
	Game.state.time.day = 28                 # 31 October, and more than two nights after the rise
	Clock.set_hour(22.0)
	Game.state.time.weather = Enums.Weather.CLEAR
	var stepped: Callable = func() -> bool:
		for y: float in SnowLine.shown():
			if absf(y - low) < 0.01:
				return true
		return false
	assert_true(await _wait_until(stepped, 180), "a wedge behind the player takes the new height")
	await _frames(2)
	assert_true((candles[0] as AllSoulsCandles).burning, "the graves' candles burn")


func test_entering_and_leaving_the_yard_twice_leaves_nothing_behind() -> void:
	await _boot_main()
	assert_true(_main.is_ready_to_play)
	var start: Vector3 = _main.player.global_position
	var hour: float = Clock.now_hours()
	var after_first: int = -1
	_check_valley_parts("at the start")
	for round_index: int in range(2):
		_main.pause_menu.yard_requested.emit()
		assert_true(await _wait_until(func() -> bool: return _main.in_yard and _main.yard_controller != null and not _main.pause_menu.blocked, 900), "entered the yard (round %d)" % round_index)
		await _frames(5)
		assert_null(_main.world, "the valley is put away")
		assert_true(_main.pause_menu.valley_button.visible and _main.pause_menu.fights_button.visible and not _main.pause_menu.yard_button.visible)
		assert_true(Clock.is_held(), "the clock is frozen in the yard")
		assert_almost(Clock.now_hours(), 23.0, 0.1, "night in the yard")
		assert_eq(_tree.get_nodes_in_group(GroupNames.PLAYER).size(), 1, "one player")
		_main.yard_controller.start_fight(YardFights.FIGHT_BRAWL)
		await _frames(30)
		assert_eq(_tree.get_nodes_in_group(&"combat_actor").size(), 5, "the brawl")
		assert_not_null(BloodFx.instance(), "blood lives in the yard")
		_main.pause_menu.valley_requested.emit()
		assert_true(await _wait_until(func() -> bool: return not _main.in_yard and _main.is_ready_to_play and _main.world != null and not _main.pause_menu.blocked, 2400), "back in the valley (round %d)" % round_index)
		await _frames(10)
		assert_eq(_tree.get_nodes_in_group(&"combat_actor").size(), 0, "no actors left")
		assert_null(BloodFx.instance(), "no BloodFx left")
		assert_null(ProjectilePool.find_pool(null), "no projectile pool left")
		assert_eq(_tree.get_nodes_in_group(GroupNames.PLAYER).size(), 1, "one player again")
		assert_true(_main.player.global_position.distance_to(start) < 3.0, "back where they left, %s vs %s" % [_main.player.global_position, start])
		assert_almost(Clock.now_hours(), hour, 0.2, "the hour comes back")
		assert_false(Clock.is_held(), "the clock runs again")
		assert_true(_main.yard == null and not _main.pause_menu.valley_button.visible and _main.pause_menu.yard_button.visible)
		_check_valley_parts("after visit %d" % (round_index + 1))
		if round_index == 0:
			after_first = _orphans()
	assert_true(_orphans() <= after_first, "no orphan nodes grew in the second visit: %d -> %d" % [after_first, _orphans()])
	await _check_valley_parts_work()
