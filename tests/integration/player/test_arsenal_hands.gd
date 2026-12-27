extends AiTestBase
## CHAR-1 on the arena floor: the yard's keys as before; the valley's fixed keys, bare hands and wheel; weapons taken from the
## ground and from the dead; theft only when seen; what a save gives back.


func _key(number: int) -> void:
	var cmd: PlayerCommand = PlayerCommand.new()
	cmd.slot = number
	player.feed(cmd)
	await frames(3)


func _wheel(way: int) -> void:
	var cmd: PlayerCommand = PlayerCommand.new()
	cmd.cycle = way
	player.feed(cmd)
	await frames(3)


func _drawn() -> StringName:
	return player.combat.weapon.id if player.combat.weapon != null else &""


## The player as the valley builds him: bare, with what is owned.
func _valley_hands(ids: Array[StringName]) -> void:
	await make_world()
	player.combat.set_loadout([] as Array[WeaponDef])
	for id: StringName in ids:
		Arsenal.take(id)
	Arsenal.arm(player)


func test_the_yard_keys_go_by_position_and_the_same_key_keeps_the_weapon() -> void:
	await make_world()
	assert_true(player.combat.key_ids.is_empty())
	await _key(2)
	assert_eq(_drawn(), &"wpn_pitchfork")
	await _key(2)
	assert_eq(_drawn(), &"wpn_pitchfork")


func test_fixed_keys_draw_and_put_away() -> void:
	await _valley_hands([&"wpn_knife", &"wpn_sword"])
	assert_eq(_drawn(), &"", "nothing drawn")
	assert_false(player.combat.has_weapon())
	await _key(3)
	assert_eq(_drawn(), &"", "the key of a weapon not owned does nothing")
	await _key(5)
	assert_eq(_drawn(), &"wpn_sword", "key 5 is the sword, however many are owned")
	await _key(2)
	assert_eq(_drawn(), &"wpn_sword")
	await _key(5)
	assert_eq(_drawn(), &"", "the same key puts it away")
	assert_eq(player.combat.weapons.size(), 2, "and it stays owned")
	await _key(1)
	assert_eq(_drawn(), &"wpn_knife")


func test_the_wheel_from_bare_hands_and_through_the_owned() -> void:
	await _valley_hands([&"wpn_knife", &"wpn_club", &"wpn_sword"])
	await _wheel(1)
	assert_eq(_drawn(), &"wpn_knife")
	await _wheel(1)
	assert_eq(_drawn(), &"wpn_club")
	player.combat.put_away()
	await _wheel(-1)
	assert_eq(_drawn(), &"wpn_sword")


func test_no_putting_away_in_the_middle_of_a_swing() -> void:
	await _valley_hands([&"wpn_sword"])
	await _key(5)
	await frames(30)
	player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
	await frames(2)
	assert_true(player.combat.is_busy())
	assert_false(player.combat.put_away())
	assert_eq(_drawn(), &"wpn_sword")


func test_the_buckler_goes_on_the_off_hand() -> void:
	await _valley_hands([Arsenal.BUCKLER])
	assert_true(player.off_hand.owned.has(OffHand.Kind.SHIELD))
	assert_eq(player.combat.weapons.size(), 0)


func test_a_dropped_weapon_is_taken_in_the_valley_and_never_in_the_yard() -> void:
	await make_world()
	var w: DroppedWeapon = DroppedWeapon.spawn(arena, Content.weapon(&"wpn_club"), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, -1.0)), Vector3.ZERO)
	var use: Interactable = w.get_node("Take") as Interactable
	assert_false(use.is_available(player), "the yard's player has them all")
	player.combat.set_loadout([] as Array[WeaponDef])
	Arsenal.arm(player)
	assert_true(use.is_available(player))
	assert_eq(use.prompt_key, &"PROMPT_TAKE_WPN_CLUB")
	use.trigger(player)
	assert_true(Arsenal.is_owned(&"wpn_club"))
	await frames(2)
	assert_false(is_instance_valid(w))


func test_the_weapon_of_the_dead_is_taken_from_the_hand() -> void:
	await _valley_hands([])
	WeaponSpots.make(arena, player)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.0, -3.0))
	await frames(10)
	assert_false(a.weapon_node.has_node(^"Take"), "not from the living")
	a.die(hit_info(500.0, 0.0, Enums.BodyPart.TORSO))
	await frames(90)
	var use: Interactable = a.weapon_node.get_node("Take") as Interactable
	assert_true(use.is_available(player))
	use.trigger(player)
	assert_true(Arsenal.is_owned(&"wpn_sword"))
	assert_eq(player.combat.weapons.size(), 1, "on its key at once")
	assert_eq(_drawn(), &"", "not drawn")
	assert_null(a.weapon_node)


func test_theft_is_booked_only_when_somebody_sees_it() -> void:
	await make_world()
	Clock.set_hour(11.0)
	var watch: VillageWatch = VillageWatch.make(arena)
	var a: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.0, -4.0))
	a.actor_id = &"amb_01"
	a.civil = true
	await frames(30)
	var at: Vector3 = Vector3(0.0, 0.2, -1.5)
	a.rotation.y = 0.0                  # facing -Z: away
	a.global_position = Vector3(0.0, 0.0, -5.5)
	Theft.book(at, &"poi_smith", &"npc_blacksmith")
	assert_eq(Game.state.run.deed_counts.get(&"deed_theft:poi_smith", 0), 0, "unseen")
	a.rotation.y = PI
	assert_true(watch.witness.count(at, Enums.WitnessKind.SIGHT) > 0, "seen")
	Theft.book(at, &"poi_smith", &"npc_blacksmith")
	assert_eq(Game.state.run.deed_counts.get("deed_theft:poi_smith", 0), 1)


func test_a_saved_weapon_that_is_not_in_the_items_counts_as_owned() -> void:
	await _valley_hands([])
	Game.state.player.equipped[SaveSession.WEAPON_SLOT] = &"wpn_handaxe"
	SaveSession.restore_hands(player)
	assert_true(Arsenal.is_owned(&"wpn_handaxe"))
	assert_eq(_drawn(), &"wpn_handaxe")
	assert_eq(player.combat.key_ids, Arsenal.ORDER)


## The character page and a key draw through `toggle`, the yard's keys through `equip_slot`.
func test_no_drawing_another_while_the_hands_are_taken() -> void:
	await _valley_hands([&"wpn_knife", &"wpn_sword"])
	await _key(5)
	await frames(30)
	player.combat.scripted_pose_on = true
	player.combat.toggle(&"wpn_knife")
	assert_eq(_drawn(), &"wpn_sword", "the execution holds it")
	player.combat.scripted_pose_on = false
	player.ranged.kind = PlayerRanged.Kind.CROSSBOW
	player.ranged.phase = PlayerRanged.Phase.CRANK
	assert_true(player.ranged.locks_switch())
	player.combat.toggle(&"wpn_knife")
	assert_eq(_drawn(), &"wpn_sword", "the crossbow winds")


func test_a_weapon_drawn_while_loading_stays_drawn() -> void:
	await _valley_hands([&"wpn_sword"])
	Game.state.player.equipped[SaveSession.WEAPON_SLOT] = &"wpn_sword"
	await _key(5)
	await frames(30)
	SaveSession.restore_hands(player)
	assert_eq(_drawn(), &"wpn_sword")
